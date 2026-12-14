"""Версионирование и доставка Android-беты из GitHub Actions."""

import argparse
from collections import Counter
from contextlib import contextmanager
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import signal
import socket
import subprocess
import sys
import tempfile
import time
from urllib.parse import urlencode


PENDING = "telegram-beta/pending"
PUBLISHED = "telegram-beta/published/"
MAX_VERSION_CODE = 2_100_000_000
MAX_APK_BYTES = 2_000 * 1024 * 1024
CAPTION_LIMIT = 1024
VERSION = re.compile(r"[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?\+[1-9][0-9]*")
APP_PATHS = ("lib/", "assets/", "design/assets/", "shaders/", "android/", "pubspec.")
CHANGE_AREAS = (
    ("Тренировки и программы", ("lib/screens/workout", "lib/screens/plan", "lib/domain/journal")),
    ("Статистика и рейтинг", ("lib/screens/statistics", "lib/domain/progress", "assets/rating")),
    ("Профиль и настройки", ("lib/screens/profile", "lib/screens/athlete", "lib/screens/glass_settings")),
    ("Хранение данных и резервные копии", ("lib/store.dart", "lib/domain/backup")),
    ("Графика и оформление", ("design/assets/", "shaders/", "lib/widgets/", "lib/ui.dart")),
    ("Код приложения", ("lib/", "assets/")),
    ("Android и зависимости", ("android/", "pubspec.")),
    ("Тесты и сборка", ("test/", "integration_test/", ".github/", "tool/")),
    ("Документация", ("docs/", "codex_md/", "README.md", "CHANGELOG.md")),
)


class ReleaseError(Exception):
    pass


class TelegramRejected(ReleaseError):
    """Явный отказ API до подтверждения отправки."""


def git(*args, **kwargs):
    return subprocess.check_output(("git", *args), encoding="utf-8", **kwargs).strip("\n")


def version_at(sha):
    line = re.search(r"^version:[ \t]*([^\n#]+)", git("show", f"{sha}:pubspec.yaml"), re.M)
    version = line[1].strip().strip("\"'") if line else ""
    if not VERSION.fullmatch(version):
        raise ReleaseError("Укажите версию с номером сборки в pubspec.yaml, например 0.1.0-beta+26.")
    name, number = version.split("+")
    return name, int(number)


def published_builds():
    rows = git("for-each-ref", "--sort=-version:refname",
               "--format=%(refname:strip=4) %(*objectname) %(objectname)",
               f"refs/tags/{PUBLISHED}")
    builds = []
    for row in rows.splitlines():
        number, sha, *_ = row.split()
        builds.append((int(number), sha))
    return builds


def previous_build(builds):
    if builds:
        return builds[0]
    baseline = os.environ.get("TELEGRAM_BETA_PREVIOUS_REF", "").strip()
    if not baseline:
        return 0, None
    sha = git("rev-parse", "--verify", "--end-of-options", f"{baseline}^{{commit}}")
    return version_at(sha)[1], sha


def output(**values):
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as file:
        for key, value in values.items():
            print(f"{key}={value}", file=file)


def prepare():
    sha = git("rev-parse", "HEAD")
    builds = published_builds()
    if any(commit == sha for _, commit in builds):
        print("Этот коммит уже опубликован в Telegram.")
        output(skip="true")
        return
    previous_number, _ = previous_build(builds)
    name, declared_number = version_at(sha)
    # 26 — последний номер ручной сборки на момент подключения автоматизации.
    offset = int(os.environ.get("TELEGRAM_BETA_BUILD_OFFSET") or "26")
    number = max(declared_number, previous_number + 1, offset + int(os.environ["GITHUB_RUN_NUMBER"]))
    if offset < 0 or not 1 <= number <= MAX_VERSION_CODE:
        raise ReleaseError("Проверьте TELEGRAM_BETA_BUILD_OFFSET и номер версии в pubspec.yaml.")
    public_name = re.sub(r"^([0-9]+\.[0-9]+)\.0-beta$", r"\1-beta", name)
    output(skip="false", version=name, public_name=public_name, number=number,
           apk=f"PEAK-IT-{public_name}-{number}-{sha[:8]}.apk")


def check_publication(sha, number):
    builds = published_builds()
    if any(commit == sha for _, commit in builds):
        print("Этот коммит уже опубликован в Telegram.")
        return None
    if git("tag", "--list", PENDING):
        raise ReleaseError(f"Осталась попытка {PENDING}. Сверьте её с группой по инструкции в docs/TELEGRAM_BETA.md.")
    previous_number, previous_sha = previous_build(builds)
    if not previous_number < number <= MAX_VERSION_CODE:
        raise ReleaseError("Номер APK уже устарел. Запустите Re-run all jobs для пересборки.")
    return previous_sha, not builds


def make_caption(sha, previous, public_name, number):
    header = f"PEAK-IT {public_name} · сборка {number}"
    if previous is None:
        origin = "Первая автоматическая публикация беты PEAK-IT."
        snapshot = git("ls-tree", "-r", "--name-only", "-z", sha)
        paths = [path for path in snapshot.split("\0") if path.startswith(APP_PATHS)]
    else:
        origin = f"Изменения после {previous[:8]}"
        diff_names = git("diff", "--name-only", "--no-renames", "-z", previous, sha)
        paths = [path for path in diff_names.split("\0") if path]

    areas = Counter(next((name for name, prefixes in CHANGE_AREAS if path.startswith(prefixes)),
                         "Другие файлы") for path in paths)
    notes = []
    if previous and "CHANGELOG.md" in paths and any(path.startswith(APP_PATHS) for path in paths):
        # При откате или смене истории сводка отражает только разницу деревьев.
        ancestor = subprocess.run(("git", "merge-base", "--is-ancestor", previous, sha), check=False)
        if ancestor.returncode == 0:
            diff = git("diff", "--no-ext-diff", "--no-textconv", "--unified=0", previous, sha, "--", "CHANGELOG.md")
            for line in diff.splitlines():
                if not line.startswith("+") or line.startswith(("+++", "+#")):
                    continue
                note = re.sub(r"\[([^\]]+)\]\([^)]*\)", r"\1", line[1:])
                note = re.sub(r"\s+", " ", note.replace("**", "").replace("`", "")).lstrip(" -").strip()
                if re.search(r"[А-Яа-яЁё]", note) and note not in notes:
                    notes.append(note)

    lines = [header, "", origin]
    for note in notes[:3]:
        lines.append(f"• {shorten(note, 225)}")
    if areas:
        areas_text = ", ".join(name.lower() for name, _ in areas.most_common(5))
        label = "Разделы в сборке" if previous is None else "Затронутые разделы"
        lines.append(f"{label} — {areas_text}.")
    else:
        lines.append("В файлах репозитория изменений нет.")
    return shorten("\n".join(lines), CAPTION_LIMIT)


def shorten(text, limit):
    encoded = text.encode("utf-16-le")
    if len(encoded) <= limit * 2:
        return text
    prefix = encoded[: (limit - 1) * 2].decode("utf-16-le", errors="ignore")
    if prefix and prefix[-1].isalnum() and text[len(prefix)].isalnum() and " " in prefix:
        prefix = prefix.rsplit(" ", 1)[0]
    return prefix.rstrip() + "…"


def telegram_call(connection, token, method, fields=None):
    try:
        connection.request("POST", f"/bot{token}/{method}", urlencode(fields or {}).encode("ascii"),
                           {"Content-Type": "application/x-www-form-urlencoded"})
        response = connection.getresponse()
        payload = json.loads(response.read(1024 * 1024))
        if isinstance(payload, dict):
            if response.status == 200 and payload.get("ok") is True:
                return payload.get("result")
            if (400 <= response.status < 500 and payload.get("ok") is False
                    and payload.get("error_code") == response.status):
                raise TelegramRejected(f"Telegram отклонил {method} (HTTP {response.status}).")
    except (OSError, http.client.HTTPException, ValueError):
        pass
    finally:
        connection.close()
    # Исключения сетевой библиотеки и ответы Telegram могут содержать токен или адрес группы.
    raise ReleaseError(f"Telegram не вернул подтверждённый результат {method}.")


@contextmanager
def local_server(binary, api_id, api_hash, token):
    with tempfile.TemporaryDirectory(prefix="telegram-bot-api-", dir=os.environ.get("RUNNER_TEMP")) as directory:
        process_env = {key: os.environ[key] for key in ("PATH", "RUNNER_TRACKING_ID") if key in os.environ}
        process_env.update(TELEGRAM_API_ID=api_id, TELEGRAM_API_HASH=api_hash)
        command = (str(binary), "--local", "--http-ip-address=127.0.0.1", "--http-port=8081", f"--dir={directory}")
        process = subprocess.Popen(command, env=process_env, stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
        authorized = False

        def call(method, fields=None, timeout=60):
            return telegram_call(http.client.HTTPConnection("127.0.0.1", 8081, timeout=timeout), token, method, fields)

        try:
            for _ in range(60):
                if process.poll() is not None:
                    raise ReleaseError("Local Telegram Bot API Server завершился при запуске.")
                try:
                    with socket.create_connection(("127.0.0.1", 8081), timeout=0.25):
                        break
                except OSError:
                    time.sleep(0.5)
            else:
                raise ReleaseError("Local Telegram Bot API Server не начал принимать соединения.")
            bot = call("getMe")
            if not isinstance(bot, dict) or bot.get("is_bot") is not True:
                raise ReleaseError("Local Telegram Bot API Server не подтвердил авторизацию бота.")
            authorized = True
            yield call
        finally:
            try:
                if authorized and process.poll() is None:
                    if call("logOut", timeout=10) is not True:
                        print("Telegram не подтвердил завершение сессии бота.", file=sys.stderr)
            except ReleaseError as error:
                print(error, file=sys.stderr)
            finally:
                if process.poll() is None:
                    process.terminate()
                    try:
                        process.wait(timeout=10)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.wait()


def verify_delivery(result, chat_id, thread, apk, size, caption):
    if isinstance(result, dict):
        message_id = result.get("message_id")
        chat = result.get("chat", {})
        document = result.get("document", {})
        if (type(message_id) is int and message_id > 0 and isinstance(chat, dict) and chat.get("id") == int(chat_id)
                and (not thread or result.get("message_thread_id") == int(thread))
                and isinstance(document, dict)
                and str(document.get("file_id") or "").strip() and document.get("file_name") == apk
                and document.get("file_size") == size and result.get("caption") == caption):
            return message_id
    raise ReleaseError("Ответ Telegram не подтверждает доставку ожидаемого APK и подписи в заданную группу или тему.")


def tag(name, sha, details):
    git("-c", "user.name=github-actions[bot]",
        "-c", "user.email=41898282+github-actions[bot]@users.noreply.github.com",
        "tag", "--no-sign", "-a", name, sha, "-m", details)
    return f"refs/tags/{name}"


def telegram_credentials():
    patterns = {
        "TELEGRAM_BOT_TOKEN": r"[1-9][0-9]*:[A-Za-z0-9_-]+",
        "TELEGRAM_API_ID": r"[1-9][0-9]*",
        "TELEGRAM_API_HASH": r"[0-9a-fA-F]{32}",
        "TELEGRAM_CHAT_ID": r"-[1-9][0-9]*",
        "TELEGRAM_MESSAGE_THREAD_ID": r"(?:[1-9][0-9]*)?",
    }
    secrets = {name: os.environ.pop(name, "") for name in patterns}
    for name, pattern in patterns.items():
        if not re.fullmatch(pattern, secrets[name]):
            raise ReleaseError(f"Проверьте GitHub Secret {name}.")
    return secrets


def publish(args):
    secrets = telegram_credentials()
    sha = git("rev-parse", "HEAD")
    if sha != os.environ["GITHUB_SHA"]:
        raise ReleaseError("Для публикации нужен коммит, на котором собран APK.")
    git("fetch", "--no-tags", "--prune", "origin", "+refs/tags/telegram-beta/*:refs/tags/telegram-beta/*")
    state = check_publication(sha, args.number)
    if state is None:
        return
    previous, first_publication = state
    apk = args.apk.resolve(strict=True)
    size = apk.stat().st_size
    if not 0 < size <= MAX_APK_BYTES:
        raise ReleaseError("Размер APK выходит за лимит Local Telegram Bot API.")
    with apk.open("rb") as file:
        digest = hashlib.file_digest(file, "sha256").hexdigest()
    if digest != args.sha256:
        raise ReleaseError("SHA-256 скачанного APK отличается от SHA-256 подписанной сборки.")

    caption = make_caption(sha, previous, args.public_name, args.number)
    token = secrets["TELEGRAM_BOT_TOKEN"]
    chat_id = secrets["TELEGRAM_CHAT_ID"]
    thread = secrets["TELEGRAM_MESSAGE_THREAD_ID"]
    if first_publication:
        cloud = http.client.HTTPSConnection("api.telegram.org", timeout=30)
        if telegram_call(cloud, token, "logOut") is not True:
            raise ReleaseError("Облачный Bot API не подтвердил переход бота на локальный сервер.")

    with local_server(args.server.resolve(strict=True), secrets["TELEGRAM_API_ID"], secrets["TELEGRAM_API_HASH"], token) as call:
        chat = call("getChat", {"chat_id": chat_id})
        if (not isinstance(chat, dict) or chat.get("id") != int(chat_id)
                or chat.get("type") not in ("group", "supergroup")):
            raise ReleaseError("Telegram не подтвердил целевую группу.")
        if thread and not chat.get("is_forum"):
            raise ReleaseError("В целевой группе должны быть включены темы.")

        run = f"{os.environ['GITHUB_RUN_ID']}/{os.environ['GITHUB_RUN_ATTEMPT']}"
        details = f"build={args.number}\napk={apk.name}\nsha256={digest}\nrun={run}"
        pending = tag(PENDING, sha, details)
        git("push", f"--force-with-lease={pending}:", "origin", f"{pending}:{pending}")
        lease = f"--force-with-lease={pending}:{git('rev-parse', pending)}"
        fields = {"chat_id": chat_id, "document": apk.as_uri(), "caption": caption}
        if thread:
            fields["message_thread_id"] = thread
        try:
            result = call("sendDocument", fields, timeout=1800)
            message_id = verify_delivery(result, chat_id, thread, apk.name, size, caption)
        except TelegramRejected:
            git("push", lease, "origin", f":{pending}")
            raise
        except ReleaseError as error:
            raise ReleaseError(f"{error} Тег {PENDING} сохранён для сверки с группой.") from None

        print(f"Telegram подтвердил APK {apk.name}, сообщение {message_id}.", flush=True)
        published = tag(f"{PUBLISHED}{args.number}", sha, f"{details}\nmessage_id={message_id}")
        git("push", "--atomic", lease, "origin", f"{published}:{published}", f":{pending}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("prepare")
    check = commands.add_parser("check")
    check.add_argument("--number", type=int, required=True)
    send = commands.add_parser("publish")
    send.add_argument("--number", type=int, required=True)
    send.add_argument("--public-name", required=True)
    send.add_argument("--apk", type=Path, required=True)
    send.add_argument("--sha256", required=True)
    send.add_argument("--server", type=Path, required=True)
    args = parser.parse_args()
    if args.command == "prepare":
        prepare()
    elif args.command == "check":
        state = check_publication(git("rev-parse", "HEAD"), args.number)
        if state is not None:
            telegram_credentials()
        output(skip="true" if state is None else "false")
    else:
        signal.signal(signal.SIGTERM, signal.default_int_handler)
        publish(args)


if __name__ == "__main__":
    try:
        main()
    except (ReleaseError, subprocess.CalledProcessError, ValueError, OSError) as exc:
        sys.exit(str(exc))

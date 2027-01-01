"""Версионирование и доставка Android-беты из GitHub Actions."""

import argparse
from datetime import datetime, timezone
from contextlib import contextmanager, nullcontext
from functools import partial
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
from uuid import uuid4


PENDING = "telegram-beta/pending"
PUBLISHED = "telegram-beta/published/"
MAX_VERSION_CODE = 2_100_000_000
MAX_APK_BYTES = 2_000 * 1024 * 1024
MAX_CLOUD_APK_BYTES = 50_000_000
CAPTION_LIMIT = 1024
VERSION = re.compile(r"[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?\+[1-9][0-9]*")
APP_PATHS = ("lib/", "assets/", "design/assets/", "shaders/", "android/", "pubspec.")
CAPTION_SECTIONS = {
    "Добавлено": "🆕", "Улучшено": "🔧", "Исправлено": "🐛", "Удалено": "🗑",
    "Технические изменения": "⚙️", "Проверить": "🧪", "Известные проблемы": "⚠️",
    "Важные действия": "❗",
}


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


def delivery_transport():
    transport = os.environ.get("TELEGRAM_BETA_TRANSPORT", "local")
    if transport not in ("local", "cloud"):
        raise ReleaseError("Укажите local или cloud в переменной TELEGRAM_BETA_TRANSPORT.")
    return transport


RESERVED = "android-version/"


def latest_reservation():
    names = git("tag", "--list", RESERVED + "*").splitlines()
    return max((int(name.removeprefix(RESERVED)) for name in names), default=0)


def verify_reservation(number, channel):
    name = f"{RESERVED}{number}"
    if (number != latest_reservation() or
            git("rev-parse", f"refs/tags/{name}^{{commit}}") != git("rev-parse", "HEAD")):
        raise ReleaseError("Устаревший резерв versionCode. Повторите весь запуск.")
    details = git("tag", "--list", "--format=%(contents)", name).splitlines()
    # Failed jobs can be retried within the same Actions run.
    if (f"channel={channel}" not in details or
            not any(line.startswith(f"run={os.environ['GITHUB_RUN_ID']}/") for line in details)):
        raise ReleaseError("Резерв принадлежит другому каналу или запуску.")


def prepare(channel="telegram"):
    if channel not in ("telegram", "rustore"):
        raise ReleaseError("Неизвестный канал.")
    sha = git("rev-parse", "HEAD")
    builds = published_builds()
    if channel == "telegram" and any(commit == sha for _, commit in builds):
        print("Этот коммит уже опубликован в Telegram.")
        output(skip="true")
        return
    previous_number, _ = previous_build(builds)
    name, declared_number = version_at(sha)
    if git("tag", "--list", PENDING):
        raise ReleaseError("Сначала сверьте telegram-beta/pending с группой.")
    floor = int(os.environ.get("ANDROID_LAST_VERSION_CODE") or "26")
    number = max(declared_number, max(previous_number, latest_reservation(), floor) + 1)
    if floor < 0 or not 1 <= number <= MAX_VERSION_CODE:
        raise ReleaseError("Проверьте ANDROID_LAST_VERSION_CODE и pubspec.yaml.")
    transport = delivery_transport() if channel == "telegram" else ""
    ref = tag(f"{RESERVED}{number}", sha,
              f"channel={channel}\nrun={os.environ['GITHUB_RUN_ID']}/{os.environ['GITHUB_RUN_ATTEMPT']}")
    # Creation only. A concurrent writer must never replace a reservation.
    git("push", f"--force-with-lease={ref}:", "origin", f"{ref}:{ref}")
    if channel == "rustore":
        output(number=number, public_name=name.removesuffix("-beta"))
        return
    public_name = re.sub(r"^([0-9]+\.[0-9]+)\.0-beta$", r"\1-beta", name)
    output(skip="false", version=name, public_name=public_name, number=number, transport=transport,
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
    return previous_sha, previous_number if builds else None


def make_caption(sha, previous, public_name, number):
    # Один блок на весь интервал, включая неопубликованные коммиты и откаты.
    log = git("show", f"{sha}:CHANGELOG.md")
    blocks = re.split(r"^## ", log, maxsplit=2, flags=re.M)
    lines = [line.strip() for line in blocks[1].splitlines() if line.strip()] if len(blocks) > 1 else []
    if len(lines) < 4 or " · " not in lines[0]:
        raise ReleaseError("Нужен новый патчноут в CHANGELOG.md с целью обновления.")
    goal = lines[0].split(" · ", 1)[1]
    if lines[1] != f"От: {previous or 'первая сборка'}":
        raise ReleaseError("Сверьте патчноут с последней публикацией Android Release.")
    if not lines[2].startswith("QA: ") or not all(re.search("[А-Яа-яЁё]", t) for t in (goal, lines[2])):
        raise ReleaseError("Укажите цель и фактический результат QA на русском языке.")
    notes = {}
    seen = set()
    section = None
    for line in lines[3:]:
        if line.startswith("### ") and line[4:] in CAPTION_SECTIONS:
            section = line[4:]
            continue
        if not section or not line.startswith("- ") or not re.search("[А-Яа-яЁё]", line):
            raise ReleaseError(f"Проверьте раздел и русский текст пункта: {line}")
        key = line[2:].casefold().rstrip(".")
        if key in seen:
            raise ReleaseError(f"Повтор пункта патчноута: {line}")
        seen.add(key)
        notes.setdefault(section, []).append("• " + line[2:])
    if not {"Проверить", "Известные проблемы"} <= notes.keys():
        raise ReleaseError("Обязательны разделы «Проверить» и «Известные проблемы».")
    if previous:
        paths = git("diff", "--name-only", "--no-renames", "-z", previous, sha).split("\0")
        if "CHANGELOG.md" not in paths:
            raise ReleaseError("Патчноут не обновлён.")
        changed = any(path.startswith(APP_PATHS) for path in paths)
        if changed != bool(notes.keys() - {"Проверить", "Известные проблемы", "Важные действия"}):
            raise ReleaseError("Сверьте разделы изменений с Git diff приложения.")

    date = datetime.now(timezone.utc).strftime("%d.%m.%Y")
    header = f"🚀 PEAK-IT v{public_name} ({number})"
    parts = [f"{header}\n{date} · Android · Release", goal]
    titles = [header]
    for name, emoji in CAPTION_SECTIONS.items():
        if name in notes:
            title = f"{emoji} {name}"
            titles.append(title)
            parts.append("\n".join([title, *notes[name]]))
    # publish выполняется только после успешных проверок задания build.
    parts.append(f"Статус: APK собран, подпись и версия проверены. Анализ и автотесты пройдены. {lines[2]}")
    caption = "\n\n".join(parts)
    if utf16_length(caption) > CAPTION_LIMIT:
        raise ReleaseError("Сократите патчноут до 1024 символов без потери важных сведений.")
    entities = []
    offset = 0
    for part, title in zip(parts, [header, "", *titles[1:], "Статус:"], strict=True):
        if title:
            entities.append({"type": "bold", "offset": offset, "length": utf16_length(title)})
        offset += utf16_length(part) + 2
    return caption, json.dumps(entities)


def utf16_length(text):
    return len(text.encode("utf-16-le")) // 2


def multipart_document(fields, apk):
    boundary = f"peakit-{uuid4().hex}"
    parts = []
    for name, value in fields.items():
        parts.append(f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode())
    parts.extend((
        (f'--{boundary}\r\nContent-Disposition: form-data; name="document"; filename="{apk.name}"\r\n'
         "Content-Type: application/vnd.android.package-archive\r\n\r\n").encode(),
        apk.read_bytes(),
        f"\r\n--{boundary}--\r\n".encode(),
    ))
    return b"".join(parts), f"multipart/form-data; boundary={boundary}"


def telegram_call(connection, token, method, fields=None, *, apk=None):
    try:
        if apk is None:
            body = urlencode(fields or {}).encode("ascii")
            content_type = "application/x-www-form-urlencoded"
        else:
            body, content_type = multipart_document(fields, apk)
        connection.request("POST", f"/bot{token}/{method}", body, {"Content-Type": content_type})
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


def cloud_call(token, method, fields=None, timeout=60, *, apk=None):
    connection = http.client.HTTPSConnection("api.telegram.org", timeout=timeout)
    return telegram_call(connection, token, method, fields, apk=apk)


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


def telegram_credentials(transport):
    patterns = {
        "TELEGRAM_BOT_TOKEN": r"[1-9][0-9]*:[A-Za-z0-9_-]+",
        "TELEGRAM_API_ID": r"[1-9][0-9]*",
        "TELEGRAM_API_HASH": r"[0-9a-fA-F]{32}",
        "TELEGRAM_CHAT_ID": r"-[1-9][0-9]*",
        "TELEGRAM_MESSAGE_THREAD_ID": r"(?:[1-9][0-9]*)?",
    }
    secrets = {name: os.environ.pop(name, "") for name in patterns}
    if transport == "cloud":
        del patterns["TELEGRAM_API_ID"], patterns["TELEGRAM_API_HASH"]
    for name, pattern in patterns.items():
        if not re.fullmatch(pattern, secrets[name]):
            raise ReleaseError(f"Проверьте GitHub Secret {name}.")
    return secrets


def publish(args):
    transport = delivery_transport()
    secrets = telegram_credentials(transport)
    sha = git("rev-parse", "HEAD")
    if sha != os.environ["GITHUB_SHA"]:
        raise ReleaseError("Для публикации нужен коммит, на котором собран APK.")
    git("fetch", "--no-tags", "--prune", "origin", "+refs/tags/telegram-beta/*:refs/tags/telegram-beta/*")
    state = check_publication(sha, args.number)
    if state is None:
        return
    previous, last_published_number = state
    apk = args.apk.resolve(strict=True)
    if not re.fullmatch(r"[A-Za-z0-9_.-]+\.apk", apk.name):
        raise ReleaseError("Проверьте имя APK из GitHub Actions Artifacts.")
    size = apk.stat().st_size
    limit = MAX_APK_BYTES if transport == "local" else MAX_CLOUD_APK_BYTES
    if not 0 < size <= limit:
        raise ReleaseError(f"Размер APK выходит за лимит Telegram Bot API для режима {transport}.")
    with apk.open("rb") as file:
        digest = hashlib.file_digest(file, "sha256").hexdigest()
    if digest != args.sha256:
        raise ReleaseError("SHA-256 скачанного APK отличается от SHA-256 подписанной сборки.")

    caption, entities = make_caption(sha, previous, args.public_name, args.number)
    token = secrets["TELEGRAM_BOT_TOKEN"]
    chat_id = secrets["TELEGRAM_CHAT_ID"]
    thread = secrets["TELEGRAM_MESSAGE_THREAD_ID"]
    fields = {"chat_id": chat_id, "caption": caption, "caption_entities": entities}
    if thread:
        fields["message_thread_id"] = thread
    if transport == "local":
        last_receipt = (
            git("tag", "--list", "--format=%(contents)", f"{PUBLISHED}{last_published_number}")
            if last_published_number is not None else ""
        )
        if not last_receipt or "transport=cloud" in last_receipt.splitlines():
            if cloud_call(token, "logOut", timeout=30) is not True:
                raise ReleaseError("Облачный Bot API не подтвердил переход бота на локальный сервер.")
        session = local_server(args.server.resolve(strict=True), secrets["TELEGRAM_API_ID"], secrets["TELEGRAM_API_HASH"], token)
        fields["document"] = apk.as_uri()
        attachment = {}
    else:
        session = nullcontext(partial(cloud_call, token))
        attachment = {"apk": apk}

    with session as call:
        chat = call("getChat", {"chat_id": chat_id})
        if (not isinstance(chat, dict) or chat.get("id") != int(chat_id)
                or chat.get("type") not in ("group", "supergroup")):
            raise ReleaseError("Telegram не подтвердил целевую группу.")
        if thread and not chat.get("is_forum"):
            raise ReleaseError("В целевой группе должны быть включены темы.")

        run = f"{os.environ['GITHUB_RUN_ID']}/{os.environ['GITHUB_RUN_ATTEMPT']}"
        details = f"build={args.number}\napk={apk.name}\nsha256={digest}\nrun={run}\ntransport={transport}"
        pending = tag(PENDING, sha, details)
        git("push", f"--force-with-lease={pending}:", "origin", f"{pending}:{pending}")
        lease = f"--force-with-lease={pending}:{git('rev-parse', pending)}"
        try:
            result = call("sendDocument", fields, timeout=1800, **attachment)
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
    reserve = commands.add_parser("reserve")
    reserve.add_argument("channel", choices=["telegram", "rustore"])
    commands.add_parser("verify-reservation").add_argument("channel", choices=["telegram", "rustore"])
    check = commands.add_parser("check")
    check.add_argument("--number", type=int, required=True)
    send = commands.add_parser("publish")
    send.add_argument("--number", type=int, required=True)
    send.add_argument("--public-name", required=True)
    send.add_argument("--apk", type=Path, required=True)
    send.add_argument("--sha256", required=True)
    send.add_argument("--server", type=Path, required=True)
    args = parser.parse_args()
    if args.command == "reserve":
        prepare(args.channel)
    elif args.command == "verify-reservation":
        verify_reservation(int(os.environ["BUILD_NUMBER"]), args.channel)
    elif args.command == "check":
        state = check_publication(git("rev-parse", "HEAD"), args.number)
        if state is not None:
            telegram_credentials(delivery_transport())
        output(skip="true" if state is None else "false")
    else:
        signal.signal(signal.SIGTERM, signal.default_int_handler)
        publish(args)


if __name__ == "__main__":
    try:
        main()
    except (ReleaseError, subprocess.CalledProcessError, ValueError, OSError) as exc:
        sys.exit(str(exc))

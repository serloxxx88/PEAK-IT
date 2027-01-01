"""Проверки доставки с локальным Git и тестовыми ответами Telegram."""

import argparse
from contextlib import contextmanager, redirect_stdout
from email import message_from_bytes, policy
import hashlib
import io
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import beta_telegram as beta


class BetaPublicationTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        original_dir = Path.cwd()
        self.addCleanup(os.chdir, original_dir)
        os.chdir(root)
        self.git("init", "-q", "--bare", "remote.git")
        self.git("init", "-q", "-b", "beta", "repo")
        os.chdir(root / "repo")
        self.git("config", "user.name", "CI test")
        self.git("config", "user.email", "test@example.org")
        self.git("config", "commit.gpgsign", "false")
        self.git("remote", "add", "origin", str(root / "remote.git"))

        Path("lib").mkdir()
        Path("lib/ui.dart").write_text("app 26\n", encoding="utf-8")
        Path("pubspec.yaml").write_text("version: 0.1.0-beta+26\n", encoding="utf-8")
        Path("CHANGELOG.md").write_text("# История\n\n## Сборка 26\n\nПрежняя запись.\n", encoding="utf-8")
        self.baseline = self.commit()
        self.git("tag", "manual-beta-26")
        self.current = self.change_app("Добавлена настройка фона.")
        self.output_file = root / "github-output"
        self.apk = root / "artifact staging" / "PEAK-IT.apk"
        self.apk.parent.mkdir()
        self.apk.write_bytes(b"mock APK")
        self.calls = []

        release_env = {
            "GITHUB_OUTPUT": str(self.output_file), "GITHUB_RUN_NUMBER": "1",
            "TELEGRAM_BETA_PREVIOUS_REF": "manual-beta-26", "ANDROID_LAST_VERSION_CODE": "26",
            "GITHUB_RUN_ID": "100", "GITHUB_RUN_ATTEMPT": "1",
        }
        self.enterContext(patch.object(os, "environ", dict(os.environ, **release_env)))
        self.enterContext(redirect_stdout(io.StringIO()))

    def git(self, *args):
        return subprocess.check_output(("git", *args), encoding="utf-8").strip()

    def commit(self):
        self.git("add", ".")
        self.git("commit", "-qm", "Beta fixture")
        self.git("push", "-q", "origin", "beta")
        return self.git("rev-parse", "HEAD")

    def change_app(self, note):
        with Path("lib/ui.dart").open("a", encoding="utf-8") as file:
            file.write(note + "\n")
        changelog = Path("CHANGELOG.md")
        section = "Исправлено" if note.startswith("Исправлено") else "Добавлено"
        entry = (
            f"## 0.1-beta · Обновляем дневник.\nОт: {self.git('rev-parse', 'HEAD')}\n"
            f"QA: не проводился.\n### {section}\n- {note}\n"
            "### Проверить\n- Открыть дневник.\n### Известные проблемы\n- Нет данных.\n\n"
        )
        old = changelog.read_text(encoding="utf-8")
        changelog.write_text(old.replace("## ", entry + "## ", 1), encoding="utf-8")
        return self.commit()

    def tags(self):
        rows = self.git("ls-remote", "--refs", "--tags", "origin").splitlines()
        return {row.split()[1] for row in rows}

    def publish(self, *, number=27, reason=None, topic="42", transport="local"):
        def fake_send(method, fields, **_kwargs):
            if method == "getChat":
                return {"id": -100123, "type": "supergroup", "is_forum": True}
            self.assertEqual(method, "sendDocument")
            self.calls.append(fields)
            if reason == "rejected":
                raise beta.TelegramRejected("HTTP 400")
            if reason == "timeout":
                raise beta.ReleaseError("Нет ответа")
            return {
                "chat": {"id": -100123}, "message_id": 84, "message_thread_id": 42,
                "caption": fields["caption"], "document": {
                    "file_id": "telegram-test", "file_name": self.apk.name,
                    "file_size": self.apk.stat().st_size + (reason == "wrong size"),
                },
            }

        @contextmanager
        def fake_server(*_args):
            self.assertEqual(transport, "local")
            yield fake_send

        def fake_cloud(_connection, _token, method, fields=None, *, apk=None):
            if method == "logOut":
                self.assertEqual(transport, "local")
                return True
            self.assertEqual(transport, "cloud")
            if method == "sendDocument":
                self.assertEqual(apk, self.apk)
            return fake_send(method, fields)

        secrets = {
            "GITHUB_SHA": self.git("rev-parse", "HEAD"), "TELEGRAM_BOT_TOKEN": "1:fake",
            "TELEGRAM_CHAT_ID": "-100123", "TELEGRAM_MESSAGE_THREAD_ID": topic,
            "TELEGRAM_BETA_TRANSPORT": transport,
            "TELEGRAM_API_ID": "1" if transport == "local" else "",
            "TELEGRAM_API_HASH": "a" * 32 if transport == "local" else "",
        }
        args = argparse.Namespace(number=number, public_name="0.1-beta", apk=self.apk, server=self.apk,
                                  sha256=hashlib.sha256(self.apk.read_bytes()).hexdigest())
        with patch.dict(os.environ, secrets), patch.object(beta, "local_server", fake_server), \
                patch.object(beta, "telegram_call", side_effect=fake_cloud) as cloud:
            beta.publish(args)
        return sum(call.args[2] == "logOut" for call in cloud.call_args_list)

    def test_channels_share_reservations_including_failed_builds(self):
        os.environ["ANDROID_LAST_VERSION_CODE"] = "80"
        for code, channel in enumerate(["rustore", "telegram", "rustore"], 81):
            beta.prepare(channel)
            beta.verify_reservation(code, channel)
            with self.assertRaises(beta.ReleaseError):
                beta.verify_reservation(code, "telegram" if channel == "rustore" else "rustore")
            with patch.dict(os.environ, GITHUB_RUN_ID="other"), self.assertRaises(beta.ReleaseError):
                beta.verify_reservation(code, channel)
            self.assertIn(f"refs/tags/android-version/{code}", self.tags())
            with self.assertRaises(beta.ReleaseError):
                beta.verify_reservation(code - 1, channel)
        self.assertEqual(beta.published_builds(), [])

    def test_same_commit_cannot_overwrite_another_channels_reservation(self):
        beta.prepare("rustore")
        self.git("tag", "-d", "android-version/27")
        with self.assertRaises(subprocess.CalledProcessError):
            beta.prepare("telegram")
        self.git("tag", "-d", "android-version/27")
        self.git("fetch", "--tags", "origin")
        beta.verify_reservation(27, "rustore")

    def test_floor_limit_and_pending_stop_both_channels(self):
        for channel in ["telegram", "rustore"]:
            with patch.dict(os.environ, ANDROID_LAST_VERSION_CODE=str(beta.MAX_VERSION_CODE)):
                with self.assertRaises(beta.ReleaseError):
                    beta.prepare(channel)
        self.git("tag", beta.PENDING)
        for channel in ["telegram", "rustore"]:
            with self.assertRaises(beta.ReleaseError):
                beta.prepare(channel)
        self.assertFalse(self.tags())

    def test_real_git_records_delivery_once_and_uses_last_published_commit(self):
        beta.prepare()
        self.assertIn("number=27", self.output_file.read_text())
        self.assertEqual(self.publish(), 1)
        self.assertEqual(self.tags(), {"refs/tags/telegram-beta/published/27", "refs/tags/android-version/27"})
        self.assertIn("message_id=84", self.git("cat-file", "-p", "refs/tags/telegram-beta/published/27"))
        self.assertEqual(self.calls[0]["document"], self.apk.as_uri())
        self.assertEqual(self.calls[0]["message_thread_id"], "42")
        self.assertIn("🆕 Добавлено\n• Добавлена настройка фона.", self.calls[0]["caption"])
        self.assertNotIn("Прежняя запись.", self.calls[0]["caption"])

        beta.prepare()
        self.assertTrue(self.output_file.read_text().endswith("skip=true\n"))
        self.assertEqual(self.publish(), 0)
        self.assertEqual(len(self.calls), 1)

        self.change_app("Исправлено отображение таймера.")
        beta.prepare()
        self.assertIn("number=28", self.output_file.read_text())
        self.assertEqual(self.publish(number=28, topic=""), 0)
        self.assertNotIn("message_thread_id", self.calls[-1])
        self.assertIn("🐛 Исправлено\n• Исправлено отображение таймера.", self.calls[-1]["caption"])
        self.assertNotIn("Добавлена настройка фона.", self.calls[-1]["caption"])

    def test_an_explicit_rejection_releases_pending_for_retry(self):
        with self.assertRaises(beta.TelegramRejected):
            self.publish(reason="rejected")
        self.assertEqual(self.tags(), set())
        self.publish()
        self.assertEqual(len(self.calls), 2)

    def test_cloud_upload_then_move_back_to_local(self):
        self.assertEqual(self.publish(transport="cloud", topic=""), 0)
        self.assertNotIn("document", self.calls[0])
        self.assertNotIn("message_thread_id", self.calls[0])
        self.assertIn("transport=cloud", self.git("cat-file", "-p", "refs/tags/telegram-beta/published/27"))
        self.publish(transport="cloud")
        self.assertEqual(len(self.calls), 1)

        self.change_app("Обновлён экран тренировки.")
        self.assertEqual(self.publish(number=28), 1)
        self.assertIn("transport=local", self.git("cat-file", "-p", "refs/tags/telegram-beta/published/28"))

    def test_oversize_cloud_upload_has_no_side_effects(self):
        with patch.object(beta, "MAX_CLOUD_APK_BYTES", 3):
            with self.assertRaisesRegex(beta.ReleaseError, "лимит Telegram"):
                self.publish(transport="cloud")
        self.assertEqual(self.tags(), set())
        self.assertEqual(self.calls, [])

    def test_a_timeout_blocks_automatic_retry(self):
        with self.assertRaisesRegex(beta.ReleaseError, "Нет ответа"):
            self.publish(reason="timeout")
        self.assertEqual(self.tags(), {"refs/tags/telegram-beta/pending"})
        with self.assertRaisesRegex(beta.ReleaseError, "pending"):
            self.publish()
        self.assertEqual(len(self.calls), 1)

    def test_unverified_document_keeps_pending(self):
        with self.assertRaisesRegex(beta.ReleaseError, "не подтверждает"):
            self.publish(reason="wrong size")
        self.assertEqual(self.tags(), {"refs/tags/telegram-beta/pending"})

    def test_stale_artifact_cannot_publish_after_newer_build(self):
        self.publish(number=32)
        self.change_app("Уточнено оформление.")
        with self.assertRaisesRegex(beta.ReleaseError, "Re-run all jobs"):
            self.publish(number=31)
        self.assertEqual(len(self.calls), 1)

    def test_caption_uses_changelog_sections_and_release_metadata(self):
        new = self.change_app("История тренировок. #42\n- Таймер.\n- Пауза.\n### Удалено\n- Старое меню.")
        caption, entities = beta.make_caption(new, self.current, "0.1-beta", 29)
        self.assertRegex(caption, r"^🚀 PEAK-IT v0\.1-beta \(29\)\n\d\d\.\d\d\.\d{4} · Android · Release")
        self.assertIn("• История тренировок. #42\n• Таймер.\n• Пауза.\n\n🗑 Удалено", caption)
        self.assertNotIn("настройка фона", caption)
        self.assertTrue(caption.endswith("QA: не проводился."))
        raw = caption.encode("utf-16-le")
        bold = [raw[2*e["offset"]:2*(e["offset"]+e["length"])].decode("utf-16-le")
                for e in json.loads(entities)]
        self.assertEqual(bold[1:], ["🆕 Добавлено", "🗑 Удалено", "🧪 Проверить", "⚠️ Известные проблемы", "Статус:"])

    def test_caption_rejects_stale_incomplete_or_oversized_notes(self):
        with self.assertRaisesRegex(beta.ReleaseError, "последней"):
            beta.make_caption(self.current, self.current, "0.1-beta", 29)
        path = Path("CHANGELOG.md")
        path.write_text(path.read_text(encoding="utf-8").replace("- Нет данных.", ""), encoding="utf-8")
        incomplete = self.commit()
        with self.assertRaisesRegex(beta.ReleaseError, "Известные проблемы"):
            beta.make_caption(incomplete, self.baseline, "0.1-beta", 29)
        long_note = self.change_app("Велотренировка " + "🚴" * 500)
        with self.assertRaisesRegex(beta.ReleaseError, "1024"):
            beta.make_caption(long_note, incomplete, "0.1-beta", 30)


class TelegramResponseTest(unittest.TestCase):
    def test_cloud_form_contains_the_original_apk_bytes(self):
        with tempfile.TemporaryDirectory() as directory, patch.object(beta.http.client, "HTTPSConnection") as https:
            apk = Path(directory) / "PEAK-IT.apk"
            apk.write_bytes(b"PK\x00\xff\r\n")
            response = https.return_value.getresponse.return_value
            response.status = 200
            response.read.return_value = b'{"ok":true,"result":{"message_id":84}}'
            result = beta.cloud_call("test-token", "sendDocument", {"chat_id": "-100123", "caption": "Изменения"}, apk=apk)
            self.assertEqual(result, {"message_id": 84})
            method, uri, body, headers = https.return_value.request.call_args.args
            self.assertEqual((method, uri), ("POST", "/bottest-token/sendDocument"))
            encoded = f'Content-Type: {headers["Content-Type"]}\r\nMIME-Version: 1.0\r\n\r\n'.encode() + body
            parts = {part.get_param("name", header="Content-Disposition"): part
                     for part in message_from_bytes(encoded, policy=policy.default).iter_parts()}
            self.assertEqual(parts["chat_id"].get_payload(decode=True), b"-100123")
            self.assertEqual(parts["caption"].get_payload(decode=True).decode(), "Изменения")
            self.assertEqual(parts["document"].get_filename(), apk.name)
            self.assertEqual(parts["document"].get_payload(decode=True), apk.read_bytes())

    def test_local_server_terminates_after_delivery_error(self):
        with patch.object(beta.subprocess, "Popen") as launch, \
                patch.object(beta.socket, "create_connection"), \
                patch.object(beta, "telegram_call", side_effect=[{"is_bot": True}, True]) as api:
            process = launch.return_value
            process.poll.return_value = None
            with self.assertRaisesRegex(beta.ReleaseError, "Ошибка доставки"):
                with beta.local_server(Path("telegram-bot-api"), "1", "a" * 32, "1:fake"):
                    raise beta.ReleaseError("Ошибка доставки")
            self.assertIn("--local", launch.call_args.args[0])
            self.assertIn("--http-ip-address=127.0.0.1", launch.call_args.args[0])
            self.assertEqual(api.call_args.args[2], "logOut")
            process.terminate.assert_called_once()
            process.wait.assert_called_once_with(timeout=10)

    def test_network_and_server_errors_are_ambiguous(self):
        with patch.object(beta.http.client, "HTTPConnection") as connection_type:
            connection = connection_type.return_value
            response = connection.getresponse.return_value
            response.status = 502
            response.read.return_value = b'{"ok":false,"error_code":502}'
            with self.assertRaises(beta.ReleaseError) as error:
                beta.telegram_call(connection, "hidden-token", "sendDocument")
            self.assertNotIsInstance(error.exception, beta.TelegramRejected)
            self.assertNotIn("hidden-token", str(error.exception))

            response.status = 429
            response.read.return_value = b'{"ok":false,"error_code":429}'
            with self.assertRaises(beta.TelegramRejected):
                beta.telegram_call(connection, "hidden-token", "sendDocument")


if __name__ == "__main__":
    unittest.main()

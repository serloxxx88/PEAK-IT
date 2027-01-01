# Публикация Android-беты в Telegram

[Проверка сертификата и резервная копия ключа](RELEASE_SIGNING.md)

[Workflow](../.github/workflows/beta-telegram.yml) запускается при каждом push в `beta`. Для ручной сборки откройте **Actions → Бета PEAK-IT в Telegram → Run workflow** и выберите ветку `beta`. GitHub показывает ручной запуск после появления файла workflow в ветке по умолчанию. Файл также должен быть в `beta`. [Документация GitHub](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow)

## Настройка

1. Создайте отдельного бота публикаций через `@BotFather`. Добавьте его в группу и разрешите ему отправлять документы. Если нужна отдельная тема, включите темы в супергруппе и выберите открытую тему. До первого запуска можно отправить в этой теме команду `/start@имя_бота` и посмотреть `message.chat.id` и `message.message_thread_id` в ответе метода `getUpdates`. Для общей ленты или темы «Общее» оставьте ID темы пустым. Для режима `local` получите `api_id` и `api_hash` приложения в [my.telegram.org](https://my.telegram.org/). [Telegram Bot API](https://core.telegram.org/bots/api#getupdates)
2. Откройте **Settings → Environments** и создайте `beta-signing` и `beta-telegram`. Добавьте секреты ниже в **Environment secrets**. Для автоматической работы разрешите развёртывание из `beta` без обязательного подтверждения каждого запуска. Защитите `beta` от непроверенных изменений. [Настройка окружений GitHub](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)
3. Проверьте, что `GITHUB_TOKEN` задания `publish` может создавать и удалять теги `telegram-beta/*`. Workflow запрашивает `contents: write` только для этого задания. Если действуют правила для тегов, разрешите эти операции для служебных тегов.

| Окружение | GitHub Secret | Значение |
| --- | --- | --- |
| `beta-signing` | `ANDROID_KEYSTORE_BASE64` | Хранилище релизного ключа JKS или PKCS12 целиком в Base64 |
| `beta-signing` | `ANDROID_KEYSTORE_PASSWORD` | Пароль хранилища |
| `beta-signing` | `ANDROID_KEY_ALIAS` | Псевдоним ключа подписи |
| `beta-signing` | `ANDROID_KEY_PASSWORD` | Пароль ключа. Для PKCS12 обычно совпадает с паролем хранилища |
| `beta-telegram` | `TELEGRAM_BOT_TOKEN` | Токен бота от `@BotFather` |
| `beta-telegram` | `TELEGRAM_API_ID` | Числовой ID приложения Telegram для режима `local` |
| `beta-telegram` | `TELEGRAM_API_HASH` | Хеш приложения Telegram для режима `local` |
| `beta-telegram` | `TELEGRAM_CHAT_ID` | Числовой ID группы со знаком минус |
| `beta-telegram` | `TELEGRAM_MESSAGE_THREAD_ID` | Числовой ID отдельной темы. Секрет необязателен |

Если у проекта ещё нет релизного ключа, создайте его вне репозитория. Например, `keytool -genkeypair -storetype PKCS12 -keystore <путь-к-хранилищу> -alias peakit-beta -keyalg RSA -keysize 2048 -validity 10000` запросит пароль интерактивно. В PowerShell можно передать содержимое хранилища в GitHub Secrets через `gh`, без вывода Base64 в терминал.

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes('C:\secure\peakit-beta.p12')) |
    gh secret set ANDROID_KEYSTORE_BASE64 --env beta-signing
```

Для обновлений нужен тот же сертификат. Участникам, установившим старую бету с отладочной подписью, при переходе на релизный ключ нужно сначала экспортировать ZIP-копию дневника, затем установить подписанную бету после удаления старой и восстановить данные из копии. [Подпись Android-приложений](https://developer.android.com/studio/publish/app-signing)

### Необязательные переменные Actions

Переменные задаются в **Settings → Secrets and variables → Actions → Variables**.

- `TELEGRAM_BETA_TRANSPORT` выбирает способ доставки. По умолчанию `local` запускает официальный Local Telegram Bot API Server. Значение `cloud` включает сжатие нативных библиотек в универсальном APK и прямую отправку через облачный Bot API с лимитом 50 МБ. После изменения режима запустите workflow заново, чтобы собрать соответствующий APK. [Telegram Bot API](https://core.telegram.org/bots/api#senddocument)
- `TELEGRAM_BETA_PUBLISH_ENV` задаёт окружение с секретами Telegram. По умолчанию используется `beta-telegram`. Если токен уже сохранён в `beta-signing`, можно выбрать `beta-signing` и добавить туда остальные секреты Telegram. Для выбранного окружения разрешите развёртывание из `beta`.
- `TELEGRAM_BETA_PREVIOUS_REF` — тег или полный SHA последней реально опубликованной ручной сборки. Он нужен для сравнения при первой автоматической публикации. Если это первая публикация проекта, укажите в патчноуте «От: первая сборка». Дальше сравнение идёт с коммитом последнего подтверждённого выпуска.
- `ANDROID_LAST_VERSION_CODE` — максимальный уже занятый номер вне счётчика, переменная уровня репозитория. До первого запуска сверьте выданные вручную APK и историю RuStore. Если их номера выше учтённых тегами, укажите максимум. Базовое значение — 26. Прежняя прибавка к номеру запуска больше не применяется.

## Общий versionCode для Telegram и RuStore

Оба workflow используют очередь `peakit-android-release`. Отдельное задание `reserve` с правом записи тегов вычисляет максимум из номера в `pubspec.yaml` и наибольшего занятого номера плюс один. Оно учитывает `android-version/*`, `telegram-beta/published/*` и заданный минимум. Например, после Telegram №61 сборка RuStore занимает №62, следующий Telegram получит как минимум №63. QA в этой очереди не участвует.

Тег `android-version/<номер>` создаётся до сборки и остаётся при сбое. Никогда не перемещайте эти теги. Резерв не подтверждает доставку. Если остался `telegram-beta/pending`, сначала сверьте его с группой. Если уже выдан больший номер, повторите весь workflow с новым резервом. Для ручной публикации в RuStore проверьте, что артефакт актуален и номер выше последнего выпущенного в обоих каналах. Автоматизация в магазин ничего не отправляет.

`versionName` берётся из `pubspec.yaml`. Например, `0.2.0-beta` отображается как `0.2-beta` в Telegram и `0.2.0` в RuStore. Оба канала используют один пакет и один сертификат из `beta-signing`. При смене пакета нужен [перенос дневников](ANDROID_MIGRATION.md).

## Как проходит публикация

Actions проверяет формат Dart, запускает анализатор, тесты Flutter и тесты публикации. Затем собирает универсальный release APK, сверяет версию манифеста и сертификат подписи и сохраняет файл в **Artifacts**. Артефакт доступен и в случае сбоя этапа Telegram. Уже опубликованный SHA пропускается даже после истечения срока хранения артефакта. Активный выпуск держит общую очередь, в которой могут ждать до 100 запусков. [Лимит очереди GitHub Actions](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#example-queueing-multiple-pending-runs)

В режиме `local` runner собирает [официальный сервер `tdlib/telegram-bot-api`](https://github.com/tdlib/telegram-bot-api) из закреплённого коммита с его версией TDLib. Перед первым локальным выпуском или возвратом с `cloud` скрипт вызывает `logOut` на облачном Bot API. При коде `429` повторите задание после десятиминутного интервала. Используйте бота только для этого workflow. [Переход на локальный Bot API](https://core.telegram.org/bots/api#logout)

Локальный сервер слушает `127.0.0.1` с флагом `--local` и принимает путь к APK размером до 2000 МБ. Скрипт завершает сессию бота и останавливает процесс сервера после отправки. В режиме `cloud` скрипт передаёт байты APK как документ по HTTPS. [Локальный Bot API и лимиты файлов](https://core.telegram.org/bots/api#using-a-local-bot-api-server) · [sendDocument](https://core.telegram.org/bots/api#senddocument)

Перед выпуском добавьте верхний блок CHANGELOG.md по [правилам внутреннего патчноута](../codex_md/CODEX_INSTRUCTIONS_PEAK_IT.md#внутренний-патчноут-apk). Скрипт проверяет базу сравнения, разделы и лимит подписи Telegram в 1024 единицы UTF-16. При ошибке исправьте запись до отправки. Дату, версию, номер, режим и результаты обязательных проверок Actions скрипт добавляет автоматически. Для подтверждения скрипт сверяет сообщение, группу, тему, имя и размер APK и текст подписи.

### Сбой доставки и повторный запуск

Перед `sendDocument` создаётся тег `telegram-beta/pending`. При подтверждённой доставке Actions в одной операции создаёт `telegram-beta/published/<versionCode>` и удаляет `pending`. При явном отказе Bot API тег попытки снимается. После устранения причины можно повторить упавшее задание. Если за это время вышла более новая сборка, выберите **Re-run all jobs**, чтобы пересобрать APK с увеличенным номером.

Если после сетевого сбоя или отмены остался `pending`, дождитесь окончания исходного запуска и сверьте указанный APK с сообщениями в целевой группе или теме. Telegram может принять файл и потерять ответ, поэтому дальнейшая отправка ждёт этой сверки. Команды для Git Bash:

```bash
ref=refs/tags/telegram-beta/pending
git fetch origin "+$ref:$ref"
oid=$(git rev-parse "$ref")
git cat-file -p "$oid"
```

Если файла нет и попытка завершена, снимите тег с проверкой его текущего состояния и повторите задание.

```bash
git push "--force-with-lease=$ref:$oid" origin ":$ref"
```

Если файл уже есть, возьмите номер сообщения из его ссылки и подставьте его в `message_id`. Запишите подтверждение доставки и снимите тег попытки одной операцией.

```bash
message_id=1234
details=$(git tag --list --format='%(contents)' telegram-beta/pending)
build=$(printf '%s\n' "$details" | sed -n 's/^build=//p')
commit=$(git rev-parse "${ref}^{commit}")
published="telegram-beta/published/$build"
git tag -a "$published" "$commit" -m "$details" -m "message_id=$message_id"
git push --atomic "--force-with-lease=$ref:$oid" origin "refs/tags/$published" ":$ref"
```

## Размер APK

Локальный универсальный release APK с `versionCode=27` занял **63,46 МБ**. Ниже размеры записей ZIP в десятичных МБ.

| Состав APK | МБ |
| --- | ---: |
| Нативные библиотеки `arm64-v8a` | 19,84 |
| Нативные библиотеки `armeabi-v7a` | 17,65 |
| Нативные библиотеки `x86_64` | 21,31 |
| Ресурсы Flutter | 4,31 |
| DEX | 0,24 |
| Остальное, включая подпись и ZIP-метаданные | 0,12 |

- **Сжатие нативных библиотек.** Универсальный APK в режиме `cloud` при локальной проверке занял **30,65 МБ**. Сборка содержит все три ABI, распакованные файлы библиотек имеют те же SHA-256. Android распаковывает их при установке, поэтому приложению нужно больше места на устройстве. [Упаковка нативных библиотек](https://developer.android.com/guide/topics/manifest/application-element#extractNativeLibs)
- **APK по архитектурам.** Локальная сборка `flutter build apk --release --split-per-abi` дала **24,47 МБ** для Galaxy S23 (`arm64-v8a`), **22,28 МБ** для `armeabi-v7a` и **25,95 МБ** для `x86_64`. Если раздавать все три файла и выбирать подходящий устройству, совместимость сохраняется. При переходе проверьте обновление с универсального APK. Команда с `--build-number 27` записала в манифесты коды `2027`, `1027` и `4027` соответственно. Текущий workflow отправляет один файл для всех трёх архитектур. [Сборка APK во Flutter](https://docs.flutter.dev/deployment/android#build-an-apk)
- **Сжатие графики без потерь.** Фон `alpenglow.png` и заставка `tog.png` занимают около **3,4 МБ**. Можно попробовать оптимизацию PNG или кодирование в WebP lossless. Сравните итоговый APK и RGBA-пиксели, включая прозрачность. Оставляйте замену только при выигрыше в размере.
- **Символы Dart.** Сравните отдельную сборку с `--analyze-size --target-platform=android-arm64` и сборку с `--split-debug-info=<каталог>`. При уменьшении `libapp.so` храните символьные файлы по номеру сборки, чтобы разбирать стеки ошибок. [Инструмент анализа размера Flutter](https://docs.flutter.dev/tools/devtools/app-size)

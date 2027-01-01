# Лицензии компонентов PEAK-IT

Проверка от 1 января 2027 г. для Android QA Release (58), Flutter 3.44.8 и Dart 3.12.2. Уведомления доступны без сети в разделе «Профиль → Настройки → О приложении → Лицензии компонентов». Экран использует [стандартный реестр Flutter](https://api.flutter.dev/flutter/foundation/LicenseRegistry-class.html). Файлы из [licenses](../licenses/) подключены через `flutter.licenses` в [pubspec.yaml](../pubspec.yaml).

## Material Icons

В [версии Flutter 3.44.8](https://github.com/flutter/flutter/blob/3.44.8/bin/internal/material_fonts.version) закреплён [архив шрифтов](https://storage.googleapis.com/flutter_infra_release/flutter/fonts/3012db47f3130e62f7cc0beabff968a33cbec8d8/fonts.zip). Обе локальные копии сверены с ним побайтово.

| Файл | SHA-256 |
|---|---|
| MaterialIcons-Regular.otf | `d9865b671a09d683d13a863089d8825e0f61a37696ce5d7d448bc8023aa62453` |
| MaterialIcons_LICENSE.txt | `be698262aecd042c0de6f886cc0af622f8def446462026992cc530275d8a9e74` |

Уведомление в исходном шрифте и в шрифте из APK совпадает с формулировкой «Copyright 2019 Google LLC. All Rights Reserved.». Встроенные поля названия лицензии и её URL отсутствуют. Упаковщик Flutter сокращает шрифт при сборке Release. Для проверенной QA из 112 кодовых точек инструмент `font-subset` повторно создал тот же файл, байт в байт. При изменении используемых значков размер и хеш подмножества могут измениться.

Файл в архиве Flutter содержит [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode.en). [Руководство Google](https://developers.google.com/fonts/docs/material_icons) и [лицензия репозитория Google](https://github.com/google/material-design-icons/blob/master/LICENSE) указывают [Apache 2.0](https://www.apache.org/licenses/LICENSE-2.0). Указание Google о добровольном упоминании на экране приложения не отменяет условий распространения.

В [уведомлении для шрифта](../licenses/material_icons.txt) указаны Google LLC, исходный файл, его происхождение, изменение при сборке и полный текст CC BY из архива. [Полный текст Apache 2.0](../licenses/apache-2.0.txt) подключён второй записью того же компонента. Это сохранение сведений из обоих источников. Права на выбор лицензии для конкретного OTF или на изменение его условий из этого расхождения не выводятся.

## Остальные зависимости

- В рабочем графе 32 зависимости Flutter и Dart без учёта самого приложения и пакетов только для разработки. Проверены основные тексты 30 пакетов и составной реестр движка `sky_engine`. Для `flutter_localizations` использована [лицензия SDK](https://github.com/flutter/flutter/blob/3.44.8/LICENSE). Она также указана для Android embedding и `sky_engine`. Остальные уведомления движка сохранены.
- [Дополнения для Dart](../licenses/dart.txt) включают `archive` 4.0.9 с текстами из `LICENSE-other.md` для JZlib, bzip2 и PointyCastle и [полным MIT для zlib.js](https://github.com/imaya/zlib.js/blob/master/LICENSE). Добавлены Unicode License v3 из `characters` 1.4.1 для данных Unicode и CLDR, уведомление из `vector_math` и сведения из заголовков `clock`, `cryptography`, `material_color_utilities` и `posix`. Примеры Wikipedia и тестовые векторы Wycheproof в каталогах зависимостей относятся к тестам.
- В конфигурации Gradle `qaReleaseRuntimeClasspath` проверены 45 уникальных артефактов. Из них четыре относятся к Flutter, включая движок для трёх архитектур. В [Android-уведомлениях](../licenses/android.txt) перечислен 41 артефакт с версиями. Это 32 библиотеки AndroidX, Kotlin, kotlinx.coroutines, JetBrains Annotations, ReLinker, Guava ListenableFuture и JSpecify. Проверены сведения пакетов, ресурсы AAR/JAR и заголовки исходников. Для компонентов под Apache 2.0 используется общий текст. Для кода Kotlin на основе [ThreeTenBP](https://github.com/ThreeTen/threetenbp/blob/main/LICENSE.txt) приложено отдельное уведомление BSD.
- В APK один файл шрифта. Roboto задаётся через системное семейство Android. Три файла Roboto и их лицензия в `test/fonts` совпадают со SDK и в поставку приложения не входят.
- В APK проверены 196 JPG, 11 PNG, 27 SVG, семь MP4, два M4A, пять PNG значка Android, JSON и пять шейдеров. Три шейдера находятся в проекте, два поставляет Flutter. Во встроенных SVG внешних подключений шрифтов и изображений не обнаружено. Сведения о происхождении и незакрытых вопросах с материалами перечислены в [аудите медиа](MEDIA_RIGHTS_61.md). Наличие лицензий библиотек не подтверждает права на изображения людей, референсы и звук.

## Как повторить проверку

После сборки из того же рабочего каталога выполните команду для соответствующего APK.

```powershell
python tool/qa.py release --build-only
python tool/check_apk_licenses.py build/app/outputs/flutter-apk/app-qa-release.apk
```

[Проверка](../tool/check_apk_licenses.py) читает `assets/flutter_assets/NOTICES.Z` внутри APK, сравнивает тексты и названия компонентов с исходниками уведомлений и пакетами из `.dart_tool`. Она также проверяет состав шрифтов. Flutter использует разрывы строк LF для разделения записей. Это закреплено в [.gitattributes](../.gitattributes).

Для [беты](../.github/workflows/beta-telegram.yml) и [RuStore](../.github/workflows/rustore.yml) проверка выполняется после сборки и до выгрузки артефакта. При обновлении SDK, Android-библиотек, шрифтов или медиа нужно повторно сверить первичные источники, граф Gradle и тексты уведомлений. Проверка упаковки не определяет лицензию нового компонента автоматически.

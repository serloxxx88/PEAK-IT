import 'package:flutter/services.dart';

import '../legal.dart';
import '../ui.dart';

class PrivacyLink extends StatelessWidget {
  const PrivacyLink({super.key, this.enabled = true});
  final bool enabled;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: enabled
        ? () => push(context, const _DocumentPage(privacyPolicy))
        : null,
    child: Text(
      privacyPolicy.title,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 14,
        color: muted,
        decoration: TextDecoration.underline,
      ),
    ),
  );
}

class AboutApp extends StatelessWidget {
  const AboutApp({super.key});

  @override
  Widget build(BuildContext context) => groupRows([
    item(
      'Версия приложения',
      null,
      sub: ['PEAK-IT', ?store.appVersion].join(' '),
      icon: Icons.info_outline,
      horizontalPadding: Space.page,
    ),
    for (final (doc, icon) in const [
      (privacyPolicy, Icons.shield_outlined),
      (termsOfUse, Icons.description_outlined),
    ])
      item(
        doc.title,
        () => push(context, _DocumentPage(doc)),
        icon: icon,
        horizontalPadding: Space.page,
      ),
    item(
      'Лицензии компонентов',
      () => showLicensePage(
        context: context,
        applicationName: 'PEAK-IT',
        applicationVersion: store.appVersion,
      ),
      icon: Icons.code_rounded,
      horizontalPadding: Space.page,
    ),
    _contactRow(context),
  ], indent: 56);
}

class _DocumentPage extends StatelessWidget {
  const _DocumentPage(this.document);
  final LegalDocument document;

  @override
  Widget build(BuildContext context) => page(document.title, [
    label('PEAK-IT · $revision', size: 13),
    gap(14),
    Text(
      document.summary,
      style: const TextStyle(
        fontSize: 18,
        height: 1.4,
        fontWeight: FontWeight.w600,
      ),
    ),
    for (final (heading, body) in document.sections) ...[
      gap(24),
      Semantics(header: true, child: title(heading)),
      gap(8),
      Text(
        body,
        style: const TextStyle(fontSize: 16, height: 1.5, color: muted),
      ),
    ],
    gap(24),
    groupRows([
      item(
        'Открыть в браузере',
        _openWebsite,
        icon: Icons.open_in_new_rounded,
        horizontalPadding: Space.page,
      ),
      _contactRow(context),
    ], indent: 56),
  ]);

  Future<void> _openWebsite() async {
    try {
      await local.invokeMethod<void>(
        'openDocument',
        '$documentsUrl${document.fileName}',
      );
    } on PlatformException {
      hint(
        'Не удалось открыть браузер. Документ можно прочитать здесь без сети.',
      );
    } on MissingPluginException {
      hint('Браузер недоступен. Документ можно прочитать здесь без сети.');
    }
  }
}

Widget _contactRow(BuildContext context) => item(
  'Связаться с разработчиком',
  () => _contact(context),
  sub: supportEmail,
  icon: Icons.mail_outline_rounded,
  horizontalPadding: Space.page,
);

Future<void> _contact(BuildContext context) async {
  String? feedback;
  await sheet<void>(
    context,
    'Связаться с разработчиком',
    (c, update) => [
      const SelectableText(
        supportEmail,
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
      gap(12),
      label(
        'Откроется почтовое приложение. Записи дневника не прикрепляются. Не отправляйте пароль и резервные копии.',
      ),
      if (feedback != null) ...[
        gap(12),
        Semantics(liveRegion: true, child: label(feedback!, color: orange)),
      ],
      gap(18),
      action(
        'Написать письмо',
        () async {
          try {
            await local.invokeMethod<void>('openContact', supportEmail);
            if (c.mounted) close(c);
          } on PlatformException {
            feedback =
                'Не удалось открыть почту. Скопируйте адрес и напишите с другого устройства.';
            if (c.mounted) update();
          } on MissingPluginException {
            feedback = 'Скопируйте адрес и откройте почту.';
            if (c.mounted) update();
          }
        },
        icon: Icons.mail_outline_rounded,
        accent: true,
      ),
      gap(10),
      action('Скопировать адрес', () async {
        await Clipboard.setData(const ClipboardData(text: supportEmail));
        if (c.mounted) {
          feedback = 'Адрес скопирован';
          update();
        }
      }, icon: Icons.copy_rounded),
    ],
  );
}

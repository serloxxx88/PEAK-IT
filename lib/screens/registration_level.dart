part of 'access.dart';

double _levelTop(_Layout layout, double height) => switch (layout) {
  _Layout.keyboard => height + 16,
  _Layout.narrow => height - 10,
  _ => height - 14,
};

class _LevelFields extends StatelessWidget {
  const _LevelFields({
    required this.layout,
    required this.busy,
    required this.weight,
    required this.group,
    required this.adult,
    required this.onChange,
    required this.submit,
    required this.error,
  });

  final _Layout layout;
  final bool busy, adult;
  final String group;
  final TextEditingController weight;
  final void Function(String, bool) onChange;
  final VoidCallback? submit;
  final Widget? error;

  Widget _choice(BuildContext context, String code, String text) {
    final active = group == code;
    return Expanded(
      child: Semantics(
        selected: active,
        inMutuallyExclusiveGroup: true,
        child: OutlinedButton(
          onPressed: () {
            FocusScope.of(context).unfocus();
            onChange(code, adult);
          },
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 54),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
            foregroundColor: active ? orange : AppColors.text,
            backgroundColor: active ? const Color(0xff3d2418) : AppColors.field,
            side: BorderSide(color: active ? orange : line),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (active) ...[const Icon(Icons.check_rounded), gap(8)],
              Flexible(child: Text(text, style: const TextStyle(fontSize: 16))),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = RegistrationLevel.parseWeight(weight.text);
    final invalid = weight.text.isNotEmpty && g == null;
    final theme = Theme.of(context).inputDecorationTheme;
    final keyboard = layout == _Layout.keyboard;
    final narrow = layout == _Layout.narrow;
    final categoryLabel = g == null ? null : categoryText(category(g));
    if (busy) {
      return Column(
        children: [
          gap(23),
          const _Heading('Создаём аккаунт', form: true),
          gap(25),
          label('Весовая категория $categoryLabel', size: 16),
          gap(80),
          const CircularProgressIndicator(color: orange),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!keyboard) ...[
          const _Heading('Ваш уровень', form: true),
          gap(14),
          label(
            'Масса тела определяет весовую категорию.\nПол нужен для сравнения результатов.',
            size: 16,
          ),
          gap(narrow ? 18 : 35),
        ],
        label('Масса тела', size: 15, color: AppColors.text, bold: true),
        gap(8),
        TextField(
          key: const ValueKey('registration-weight'),
          controller: weight,
          autofillHints: null,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          onTapOutside: (_) => FocusScope.of(context).unfocus(),
          onChanged: (_) => onChange(group, adult),
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
            hintText: 'Введите вес',
            constraints: const BoxConstraints(minHeight: 62),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 15,
            ),
            enabledBorder: invalid
                ? theme.errorBorder
                : weight.text.isEmpty
                ? theme.focusedBorder
                : null,
            focusedBorder: invalid ? theme.errorBorder : null,
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                label('кг', size: 16),
                if (weight.text.isEmpty)
                  gap(16)
                else
                  IconButton(
                    tooltip: 'Очистить массу',
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () {
                      weight.clear();
                      onChange(group, adult);
                    },
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 2, top: 7),
          child: Semantics(
            liveRegion: true,
            child: categoryLabel == null
                ? label(
                    invalid
                        ? 'Проверьте массу тела'
                        : 'По весу определим вашу категорию',
                    size: 13,
                    color: invalid ? red : muted,
                  )
                : Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    children: [
                      label('Весовая категория', size: 14),
                      Text(
                        categoryLabel,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFFF9858),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        gap(narrow ? 18 : 42),
        const Text(
          'Пол',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        gap(10),
        Row(
          children: [
            _choice(context, 'M', 'Мужской'),
            gap(10),
            _choice(context, 'F', 'Женский'),
          ],
        ),
        gap(30),
        MergeSemantics(
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              FocusScope.of(context).unfocus();
              onChange(group, !adult);
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  SizedBox(
                    width: 22,
                    child: Checkbox(
                      value: adult,
                      activeColor: orange,
                      checkColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                      onChanged: (v) {
                        FocusScope.of(context).unfocus();
                        onChange(group, v!);
                      },
                    ),
                  ),
                  gap(10),
                  const Expanded(
                    child: Text(
                      'Мне есть 18 лет',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ?error,
        if (!keyboard) ...[
          gap(narrow ? 32 : 97),
          action('Создать аккаунт', submit, accent: submit != null),
        ],
      ],
    );
  }
}

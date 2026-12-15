part of 'access.dart';

double _levelTop(_Layout layout, double height) => switch (layout) {
  _Layout.keyboard => height + 16,
  _Layout.narrow => height - 10,
  _ => height - 18,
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
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: active ? null : nightColor.withValues(alpha: .25),
            border: active
                ? Border.all(color: const Color(0xFFFF893F), width: .85)
                : null,
          ),
          child: action(
            text,
            () {
              FocusScope.of(context).unfocus();
              onChange(code, adult);
            },
            warm: true,
            primary: active,
            height: 48,
            icon: active ? Icons.check_rounded : null,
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
          gap(9),
          label(
            'Зарабатывайте ELO за тренировки',
            size: 15,
            align: TextAlign.center,
          ),
          gap(narrow ? 14 : 22),
        ],
        TextField(
          key: const ValueKey('registration-weight'),
          controller: weight,
          autofillHints: null,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          onTapOutside: (_) => FocusScope.of(context).unfocus(),
          onChanged: (_) => onChange(group, adult),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500),
          decoration: InputDecoration(
            labelText: 'Масса тела',
            hintText: 'Введите вес',
            floatingLabelStyle: weight.text.isEmpty || invalid
                ? TextStyle(
                    color: invalid ? red : orange,
                    fontWeight: FontWeight.w500,
                  )
                : null,
            floatingLabelBehavior: FloatingLabelBehavior.always,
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
        gap(narrow ? 11 : 18),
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
        gap(16),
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
          gap(narrow ? 24 : 32),
          action('Создать аккаунт', submit, warm: true),
        ],
      ],
    );
  }
}

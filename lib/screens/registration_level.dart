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
    required this.height,
    required this.heightFocus,
    required this.group,
    required this.adult,
    required this.onChange,
    required this.submit,
    required this.error,
  });

  final _Layout layout;
  final bool busy, adult;
  final String group;
  final TextEditingController weight, height;
  final FocusNode heightFocus;
  final void Function(String, bool) onChange;
  final VoidCallback? submit;
  final Widget? error;

  Widget _choice(BuildContext context, String code, String text) {
    final active = group == code;
    return Semantics(
      selected: active,
      inMutuallyExclusiveGroup: true,
      child: OutlinedButton(
        onPressed: () {
          FocusScope.of(context).unfocus();
          onChange(code, adult);
        },
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 52),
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
            if (active) ...[
              const Icon(Icons.check_rounded, size: 24),
              gap(Space.small),
            ],
            Flexible(child: Text(text, style: const TextStyle(fontSize: 16))),
          ],
        ),
      ),
    );
  }

  Widget _choices() => LayoutBuilder(
    builder: (context, bounds) {
      const style = TextStyle(fontSize: 16, fontWeight: FontWeight.w500);
      final width = math.max(
        textWidth(context, 'Мужской', style),
        textWidth(context, 'Женский', style),
      );
      // Measure both labels with a checkmark before the first selection.
      final stack =
          (bounds.maxWidth - Space.small) / 2 < width + 24 + Space.small + 12;
      final choices = [
        _choice(context, 'M', 'Мужской'),
        _choice(context, 'F', 'Женский'),
      ];
      if (stack) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [choices.first, gap(Space.small), choices.last],
        );
      }
      return Row(
        children: [
          Expanded(child: choices.first),
          gap(Space.small),
          Expanded(child: choices.last),
        ],
      );
    },
  );

  Widget _measurement(
    BuildContext context, {
    required bool isWeight,
    required bool invalid,
  }) {
    final controller = isWeight ? weight : height;
    final title = isWeight ? 'Масса тела' : 'Рост';
    final unit = isWeight ? 'кг' : 'см';
    return Column(
      key: ObjectKey(controller),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: label(title, size: 15, color: AppColors.text, bold: true),
        ),
        gap(8),
        Semantics(
          label: '$title, $unit',
          child: TextField(
            key: ValueKey(
              isWeight ? 'registration-weight' : 'registration-height',
            ),
            controller: controller,
            focusNode: isWeight ? null : heightFocus,
            autofillHints: null,
            keyboardType: TextInputType.numberWithOptions(decimal: isWeight),
            textInputAction: isWeight
                ? TextInputAction.next
                : TextInputAction.done,
            onEditingComplete: isWeight ? heightFocus.requestFocus : null,
            onTapOutside: (_) => FocusScope.of(context).unfocus(),
            onChanged: (_) => onChange(group, adult),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            decoration: InputDecoration(
              hintText: isWeight ? 'Введите вес' : 'Необязательно',
              constraints: const BoxConstraints(minHeight: 56),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 11,
              ),
              enabledBorder: _accessBorder(
                active: isWeight && controller.text.isEmpty,
                invalid: invalid,
              ),
              focusedBorder: _accessBorder(active: true, invalid: invalid),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  label(unit, size: 16),
                  if (controller.text.isEmpty)
                    gap(16)
                  else
                    IconButton(
                      tooltip: isWeight ? 'Очистить массу' : 'Очистить рост',
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () {
                        controller.clear();
                        onChange(group, adult);
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = RegistrationLevel.parseWeight(weight.text);
    final invalid = weight.text.isNotEmpty && g == null;
    final invalidHeight =
        height.text.trim().isNotEmpty &&
        RegistrationLevel.parseHeight(height.text) == null;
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
          gap(narrow || keyboard ? Space.section : 80),
          const CircularProgressIndicator(color: orange),
        ],
      );
    }
    return _formWithActions(
      [
        if (!keyboard) ...[
          const _Heading('Ваш уровень', form: true),
          gap(14),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: label(
              'Масса тела определяет весовую категорию.\nПол нужен для сравнения результатов.',
              size: 16,
            ),
          ),
          gap(narrow ? 12 : 22),
        ],
        _measurement(context, isWeight: true, invalid: invalid),
        Padding(
          padding: EdgeInsets.fromLTRB(
            Space.inset,
            narrow ? 8 : 12,
            Space.inset,
            0,
          ),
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
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: Space.inset,
                    children: [
                      label('Весовая категория', size: 14),
                      Text(
                        categoryLabel,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFFF9858),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        gap(narrow ? 12 : 18),
        _measurement(context, isWeight: false, invalid: invalidHeight),
        if (invalidHeight) ...[
          gap(Space.small),
          Semantics(
            liveRegion: true,
            child: label(
              'Укажите рост в целых сантиметрах от 1 до 300',
              size: 13,
              color: red,
            ),
          ),
        ],
        gap(narrow ? 12 : 18),
        const Padding(
          padding: EdgeInsets.only(left: 4),
          child: Text(
            'Пол',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        gap(10),
        _choices(),
        gap(narrow ? 12 : 18),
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
                    width: 30,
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
        if (!keyboard) gap(20),
      ],
      [
        if (!keyboard)
          action(
            'Создать аккаунт',
            submit,
            accent: submit != null,
            fontSize: 17,
          ),
      ],
    );
  }
}

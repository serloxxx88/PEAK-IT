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
    required this.weightFocus,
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
  final FocusNode weightFocus, heightFocus;
  final void Function(String, bool) onChange;
  final VoidCallback? submit;
  final Widget? error;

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
            focusNode: isWeight ? weightFocus : heightFocus,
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
          const _Heading('Данные для рейтинга', form: true),
          gap(14),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: label(
              'Вес определяет категорию. Пол нужен для сравнения результатов.',
              size: 16,
            ),
          ),
          gap(narrow ? 12 : 22),
        ],
        _measurement(context, isWeight: true, invalid: invalid),
        if (categoryLabel != null || invalid)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Semantics(
              liveRegion: true,
              child: label(
                invalid
                    ? 'Проверьте массу тела. Пример — 78,5 кг'
                    : 'Категория · $categoryLabel',
                color: invalid ? red : orange,
                size: 15,
              ),
            ),
          ),
        if (!weightFocus.hasFocus && g != null && (g < 20000 || g > 500000))
          label(
            'Вы указали ${numText(g / 1000, 3)} кг. Проверьте запятую.',
            color: orange,
          ),
        gap(narrow ? 12 : 18),
        _measurement(context, isWeight: false, invalid: invalidHeight),
        if (RegistrationLevel.parseHeight(height.text) case final cm?
            when !heightFocus.hasFocus && (cm < 50 || cm > 270))
          label('Проверьте рост · $cm см', color: orange),
        if (invalidHeight) ...[
          gap(Space.small),
          Semantics(
            liveRegion: true,
            child: label(
              'Укажите рост в целых сантиметрах от 1 до 300. Пример — 179 см',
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
        GlassSegments<String>(
          options: const {'M': 'Мужской', 'F': 'Женский'},
          value: group.isEmpty ? null : group,
          onChanged: (code) {
            FocusScope.of(context).unfocus();
            onChange(code, adult);
          },
        ),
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
        if (!keyboard) ...[
          action(
            'Создать аккаунт',
            submit,
            accent: submit != null,
            fontSize: 17,
          ),
          const PrivacyLink(),
        ],
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'core/app_colors.dart';
import 'domain/journal.dart';
import 'store.dart';
export 'core/app_colors.dart';
export 'package:flutter/material.dart' hide Threshold;
export 'store.dart';
export 'domain/journal.dart';
export 'domain/catalog.dart';
export 'domain/progress.dart';

const orange = AppColors.accent,
    green = AppColors.green,
    red = AppColors.red,
    muted = AppColors.caption,
    panel = AppColors.field,
    line = AppColors.panel;
const months = [
  'Январь',
  'Февраль',
  'Март',
  'Апрель',
  'Май',
  'Июнь',
  'Июль',
  'Август',
  'Сентябрь',
  'Октябрь',
  'Ноябрь',
  'Декабрь',
];
const week = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
Journal get diary => store.data;
Future<T?> push<T>(BuildContext c, Widget page) =>
    Navigator.push<T>(c, MaterialPageRoute(builder: (_) => page));
void close(BuildContext c, [dynamic result]) {
  if (c.mounted) Navigator.pop(c, result);
}

Widget live(Widget Function() builder) =>
    ListenableBuilder(listenable: store, builder: (_, _) => builder());
Widget gap([double n = 12]) => SizedBox(height: n, width: n);
Widget label(
  String s, {
  double size = 14,
  Color color = muted,
  bool bold = false,
  TextAlign? align,
}) => Text(
  s,
  textAlign: align,
  style: TextStyle(
    fontSize: size,
    color: color,
    fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
  ),
);
Widget gradientText(
  String text, {
  Gradient gradient = AppColors.secondaryText,
  double size = 14,
  FontWeight weight = FontWeight.w400,
  double? height,
  TextAlign? align,
}) => ShaderMask(
  blendMode: BlendMode.srcIn,
  shaderCallback: gradient.createShader,
  child: Text(
    text,
    textAlign: align,
    style: TextStyle(fontSize: size, height: height, fontWeight: weight),
  ),
);

Widget title(String s) => label(s, size: 18, color: Colors.white, bold: true);
Widget section(String text) => Padding(
  padding: const EdgeInsets.only(top: 21, bottom: 10),
  child: title(text),
);
Widget logo({double width = 100}) => SvgPicture.asset(
  'design/assets/logo.svg',
  width: width,
  semanticsLabel: 'PEAK-IT',
);
// The five 4× Pixso exports include all six glow layers and their transparent
// margins. Keep the 50.281-unit vector badge independent of the glow bounds.
const _levelGroups = [
  (minimum: 1, pixels: 408),
  (minimum: 2, pixels: 400),
  (minimum: 4, pixels: 399),
  (minimum: 8, pixels: 395),
  (minimum: 10, pixels: 398),
];
int plateCount(int rank) =>
    _levelGroups.where((group) => rank >= group.minimum).length;

Widget levelIcon(int rank, {double size = 60}) {
  final group = _levelGroups[plateCount(rank) - 1];
  final inset = (size - group.pixels / 4 * size / 50.281) / 2;
  return SizedBox.square(
    dimension: size,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          left: inset,
          top: inset,
          right: inset,
          bottom: inset,
          child: Image.asset(
            'design/assets/levels_v1/glow-${group.minimum}.png',
            excludeFromSemantics: true,
            filterQuality: FilterQuality.medium,
          ),
        ),
        SvgPicture.asset(
          'design/assets/levels_v1/$rank.svg',
          width: size,
          height: size,
          semanticsLabel: 'Уровень $rank',
        ),
      ],
    ),
  );
}

Widget box(
  Widget child, {
  VoidCallback? tap,
  Color color = panel,
  double padding = 16,
  bool outlined = false,
}) => Material(
  color: color,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(outlined ? 4 : 14),
    side: outlined ? const BorderSide(color: line, width: 2) : BorderSide.none,
  ),
  clipBehavior: Clip.antiAlias,
  child: InkWell(
    onTap: tap,
    child: Padding(padding: EdgeInsets.all(padding), child: child),
  ),
);
Widget action(
  String s,
  VoidCallback? tap, {
  IconData? icon,
  bool primary = true,
  bool profileMenu = false,
}) {
  final content = Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      if (icon != null) ...[Icon(icon, size: 20), gap(8)],
      Flexible(
        child: profileMenu
            ? gradientText(s, size: 19, align: TextAlign.center)
            : Text(
                s,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    ],
  );
  return primary
      ? FilledButton(onPressed: tap, child: content)
      : OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 50),
            foregroundColor: Colors.white,
            side: BorderSide(color: line, width: profileMenu ? 2 : 1),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(profileMenu ? 4 : 12),
            ),
          ),
          onPressed: tap,
          child: content,
        );
}

Widget item(
  String s,
  VoidCallback? tap, {
  String? sub,
  IconData? icon,
  Widget? tail,
  Color? color,
  bool filter = false,
}) => ListTile(
  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
  onTap: tap,
  leading: icon == null ? null : Icon(icon, color: color ?? muted),
  title: filter
      ? gradientText(s)
      : Text(s, style: TextStyle(color: color ?? Colors.white)),
  subtitle: sub == null
      ? null
      : filter
      ? gradientText(sub, size: 13)
      : label(sub, size: 13),
  trailing:
      tail ??
      (tap == null
          ? null
          : const Icon(Icons.chevron_right, color: muted, size: 20)),
);
Widget stat(String name, String value, {Color? color}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: Row(
    children: [
      Expanded(flex: 3, child: label(name, color: AppColors.metric)),
      gap(6),
      Expanded(
        flex: 2,
        child: color == null
            ? gradientText(
                value,
                gradient: AppColors.value,
                weight: FontWeight.w600,
                align: TextAlign.end,
              )
            : label(value, color: color, bold: true, align: TextAlign.end),
      ),
    ],
  ),
);
Widget field(
  TextEditingController edit,
  String text, {
  bool number = false,
  bool focus = false,
  ValueChanged<String>? onChange,
  int lines = 1,
}) => TextField(
  controller: edit,
  keyboardType: number
      ? const TextInputType.numberWithOptions(decimal: true)
      : TextInputType.text,
  autofocus: focus,
  onChanged: onChange,
  maxLines: lines,
  textInputAction: TextInputAction.next,
  onTap: number
      ? () {
          edit.selection = TextSelection(
            baseOffset: 0,
            extentOffset: edit.text.length,
          );
        }
      : null,
  decoration: InputDecoration(labelText: text),
);
Widget choices<T>(Map<T, String> values, T selected, ValueChanged<T> choose) =>
    Wrap(
      spacing: 6,
      children: [
        for (final e in values.entries)
          ChoiceChip(
            showCheckmark: false,
            selectedColor: orange.withValues(alpha: .2),
            label: Text(
              e.value,
              style: TextStyle(color: e.key == selected ? orange : muted),
            ),
            selected: e.key == selected,
            onSelected: (_) => choose(e.key),
          ),
      ],
    );
Widget page(
  String name,
  List<Widget> children, {
  List<Widget>? actions,
  Widget? bottom,
  Key? key,
}) => Scaffold(
  appBar: AppBar(title: Text(name), actions: actions),
  bottomNavigationBar: bottom == null
      ? null
      : SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
            child: bottom,
          ),
        ),
  body: SafeArea(
    child: ListView(
      key: key,
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 32),
      children: children,
    ),
  ),
);
Widget tab(
  String name,
  List<Widget> children, {
  Key? key,
  Widget? footer,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 30),
  child: ColoredBox(
    color: Colors.black,
    child: ListView(
      key: key,
      padding: EdgeInsets.zero,
      children: [
        ColoredBox(
          color: AppColors.navigationBackground,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(19, 12, 19, 14),
                child: Align(alignment: Alignment.centerLeft, child: logo()),
              ),
              Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: const BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
                ),
                child: gradientText(
                  name,
                  gradient: AppColors.heading,
                  size: 20,
                  weight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
            ],
          ),
        ),
        gap(16),
        for (final child in children)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: child,
          ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 30),
          child: footer,
        ),
      ],
    ),
  ),
);
Future<bool> confirm(
  BuildContext c,
  String text, {
  String yes = 'Подтвердить',
}) async =>
    await showDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => close(ctx, false),
            child: const Text('Отмена'),
          ),
          TextButton(onPressed: () => close(ctx, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;
Future<T?> sheet<T>(
  BuildContext c,
  String name,
  List<Widget> Function(BuildContext, VoidCallback) builder,
) => showModalBottomSheet<T>(
  context: c,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (ctx) => StatefulBuilder(
    builder: (s, update) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(s).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              title(name),
              gap(16),
              ...builder(s, () => update(() {})),
            ],
          ),
        ),
      ),
    ),
  ),
);
Future<int?> pickDay(BuildContext c, int day, {int? min, int? max}) async {
  DateTime localDay(int d) {
    final t = date(d);
    return DateTime(t.year, t.month, t.day);
  }

  final selected = await showDatePicker(
    context: c,
    initialDate: localDay(day),
    firstDate: localDay(min ?? civil(DateTime(1970))),
    lastDate: localDay(max ?? today()),
  );
  return selected == null ? null : civil(selected);
}

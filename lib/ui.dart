import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'core/app_colors.dart';
import 'domain/journal.dart';
import 'store.dart';
import 'widgets/app_surface.dart';
import 'widgets/glass.dart';
import 'widgets/primary_action.dart';
export 'widgets/primary_action.dart';
export 'widgets/glass.dart';
export 'core/app_colors.dart';
export 'package:flutter/material.dart' hide Threshold;
export 'store.dart';
export 'domain/journal.dart';
export 'domain/catalog.dart';
export 'domain/progress.dart';
export 'domain/sport.dart';

const orange = AppColors.accent,
    green = AppColors.green,
    red = Color(0xFFFF7778),
    muted = AppColors.caption,
    line = Color(0xFF303034);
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
const warmUpColor = Color(0xFF888888);
Color effortColor(Effort effort) => switch (effort) {
  Effort.low => const Color(0xFF5DCE78),
  Effort.medium => const Color(0xFFF6C848),
  Effort.high => const Color(0xFFEC8133),
  Effort.maximum => const Color(0xFFEA2929),
};

Color markerColor(Marker marker) => switch (marker) {
  Marker.none => muted,
  Marker.silver => AppColors.silver,
  Marker.green => green,
  Marker.yellow => AppColors.yellow,
  Marker.orange => AppColors.orange,
  Marker.red => AppColors.red,
};
Journal get diary => store.data;
Future<T?> push<T>(BuildContext c, Widget page) =>
    Navigator.push<T>(c, MaterialPageRoute(builder: (_) => page));
void close(BuildContext c, [dynamic result]) {
  if (c.mounted) Navigator.pop(c, result);
}

Future<DateTimeRange?> pickJournalPeriod(
  BuildContext context,
  DateTimeRange? applied,
) => showDateRangePicker(
  context: context,
  initialDateRange: applied,
  firstDate: DateTime(1970),
  lastDate: DateTime.now(),
  fieldStartLabelText: 'С',
  fieldEndLabelText: 'По',
  fieldStartHintText: 'Начало периода',
  fieldEndHintText: 'Конец периода',
  errorInvalidRangeText: 'Конец раньше начала',
  errorInvalidText: 'Укажите дату не позднее сегодняшней',
  builder: (context, picker) {
    // Both dates share the header with the input-mode switch.
    final style = Theme.of(context).textTheme.titleSmall;
    return DatePickerTheme(
      data: DatePickerTheme.of(context).copyWith(
        headerHeadlineStyle: style,
        rangePickerHeaderHeadlineStyle: style,
      ),
      child: picker!,
    );
  },
);

Widget live(Widget Function() builder) =>
    ListenableBuilder(listenable: store, builder: (_, _) => builder());

/// Logical pixels. Keep screen-specific artwork and compact layouts local.
abstract final class Space {
  static const inset = 4.0;
  static const small = 8.0;
  static const field = 12.0;
  static const page = 16.0;
  static const action = 14.0;
  static const top = 14.0;
  static const section = 24.0;
  static const touch = kMinInteractiveDimension;
}

Widget gap([double n = Space.field]) => SizedBox(height: n, width: n);
double textWidth(BuildContext context, String text, TextStyle style) =>
    TextPainter.computeWidth(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );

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
    fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
  ),
);
Widget title(String s) => label(s, size: 19, color: AppColors.text, bold: true);
Widget section(String text, {double top = 18, double bottom = 9}) => Padding(
  padding: EdgeInsets.only(left: Space.inset, top: top, bottom: bottom),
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

String grouped(int value) => value.toString().replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+$)'),
  (m) => '${m[1]} ',
);

/// Compact weight summaries. Input and stored values always use full precision.
String overviewWeight(num grams, {bool target = false}) {
  if (!diary.lb) return diary.weight(grams.round());
  final exact = grams / pound;
  final value = (target ? (exact * 10).ceil() : (exact * 10).round()) / 10;
  final prefix = value == exact
      ? ''
      : target
      ? 'от '
      : '≈ ';
  final unit = value % 1 == 0
      ? plural(value.toInt(), 'фунт', 'фунта', 'фунтов')
      : 'фунта';
  return '$prefix${numText(value, 1)}\u00a0$unit';
}

String strengthPoints(num points) {
  final n = points.floor();
  final value = grouped(n).replaceAll(' ', '\u00a0');
  return '$value\u00a0${plural(n, 'балл', 'балла', 'баллов')} силы';
}

String sessionsText(int n) =>
    '$n ${plural(n, 'занятие', 'занятия', 'занятий')}';
String elapsedText(int seconds) {
  final n = seconds.abs();
  final parts = [
    if (n >= 3600) '${n ~/ 3600} ч',
    if (n ~/ 60 % 60 != 0) '${n ~/ 60 % 60} мин',
    if (n % 60 != 0 || n == 0) '${n % 60} с',
  ];
  return '${seconds < 0 ? '−' : ''}${parts.join(' ')}';
}

String durationText(int seconds) {
  final h = seconds ~/ 3600, m = seconds ~/ 60 % 60;
  return [
    if (h > 0) '$h ч',
    if (m > 0 || seconds == 0) '$m мин',
    if (seconds > 0 && seconds < 60) '$seconds с',
  ].join(' ');
}

const digits = [FontFeature.tabularFigures()];
Widget metric(
  String value, {
  double size = 22,
  Color color = AppColors.text,
  TextAlign? align,
}) => Text(
  value,
  textAlign: align,
  style: TextStyle(
    fontSize: size,
    fontWeight: FontWeight.w700,
    fontFeatures: digits,
    color: color,
  ),
);
Widget gauge(double progress, {double height = 6, Color? color}) => ClipRRect(
  borderRadius: BorderRadius.circular(height / 2),
  child: Container(
    height: height,
    color: const Color(0xff45454b),
    alignment: Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: progress.clamp(0, 1),
      heightFactor: 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(height / 2),
          gradient: LinearGradient(
            colors: color == null
                ? const [Color(0xFFFF873C), Color(0xFFFF620E)]
                : [color, color],
          ),
        ),
      ),
    ),
  ),
);

/// Update mounted cards, including inactive tabs, when the preference changes.
class CardOutlines extends InheritedWidget {
  const CardOutlines({super.key, required this.enabled, required super.child});
  final bool enabled;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CardOutlines>()?.enabled ??
      diary.cardOutlines;

  @override
  bool updateShouldNotify(CardOutlines oldWidget) =>
      enabled != oldWidget.enabled;
}

Widget box(
  Widget child, {
  Key? key,
  VoidCallback? tap,
  Color? color,
  double padding = Space.page,
  double radius = 15,
  List<Color>? colors,
  Gradient? gradient,
}) => Builder(
  key: key,
  builder: (c) {
    final contrast = MediaQuery.highContrastOf(c);
    final shape = BorderRadius.circular(radius);
    final background =
        gradient ??
        (colors == null
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
              ));
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        color: contrast ? AppColors.background : color ?? AppColors.card,
        gradient: contrast || color != null ? null : background,
      ),
      position: DecorationPosition.background,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: shape,
          border: contrast || CardOutlines.of(c)
              ? Border.all(
                  width: .7,
                  color: contrast ? Colors.white70 : AppColors.cardOutline,
                )
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: tap,
            child: Padding(padding: EdgeInsets.all(padding), child: child),
          ),
        ),
      ),
    );
  },
);

/// Content stays opaque and independent of the floating controls' preferences.
Widget contentPanel({
  Key? key,
  required Widget child,
  EdgeInsetsGeometry padding = EdgeInsets.zero,
  VoidCallback? onTap,
  double radius = 14,
  bool raised = false,
}) => box(
  Padding(padding: padding, child: child),
  key: key,
  tap: onTap,
  padding: 0,
  radius: radius,
  color: raised ? AppColors.panel : AppColors.card,
);

Widget groupRows(
  List<Widget> rows, {
  double indent = Space.page,
  double radius = 17,
  List<Color>? colors,
}) => box(
  Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, row) in rows.indexed) ...[
        if (i > 0)
          Divider(
            indent: indent,
            endIndent: Space.page,
            color: AppColors.cardDivider,
          ),
        row,
      ],
    ],
  ),
  padding: 0,
  radius: radius,
  colors: colors,
);
Widget dockAction(Widget child) => SafeArea(
  top: false,
  child: Padding(
    padding: const EdgeInsets.fromLTRB(
      Space.action,
      0,
      Space.action,
      Space.field,
    ),
    child: Align(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 465),
        child: child,
      ),
    ),
  ),
);
Widget actionRow(
  String name,
  VoidCallback? onTap, {
  Widget? leading,
  Widget? trailing,
  String? sub,
  bool stackSub = false,
  double height = 55,
  double horizontalPadding = Space.page,
  Color? color,
}) => InkWell(
  onTap: onTap,
  child: Container(
    constraints: BoxConstraints(minHeight: height),
    padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 6),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (leading != null) ...[leading, gap(Space.page)],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: color ?? AppColors.text,
                    ),
                  ),
                  if (!stackSub && sub != null) label(sub),
                ],
              ),
            ),
            gap(5),
            trailing ??
                const Icon(Icons.chevron_right_rounded, size: 19, color: muted),
          ],
        ),
        if (stackSub && sub != null) ...[gap(Space.inset), label(sub)],
      ],
    ),
  ),
);
Widget action(
  String s,
  VoidCallback? tap, {
  IconData? icon,
  bool primary = true,
  bool accent = false,
  bool busy = false,
  double height = 56,
  double fontSize = 16,
  Color background = const Color(0xff303137),
  double? radius,
}) {
  final rounding = radius ?? (primary ? height / 2 : 15.0);
  final button = FilledButton(
    style: FilledButton.styleFrom(
      minimumSize: Size(0, height),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      backgroundColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      foregroundColor: accent ? AppColors.ink : AppColors.text,
      disabledForegroundColor: busy
          ? AppColors.navigationIcon
          : const Color(0xffa4a4ab),
      disabledBackgroundColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(rounding),
      ),
    ),
    onPressed: tap,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy) ...[
          const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: muted),
          ),
          gap(8),
        ] else if (icon != null) ...[
          Icon(icon, size: 20),
          gap(8),
        ],
        Flexible(
          child: Text(
            s,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
  if (accent && tap != null) return PrimarySurface(child: button);
  return Material(
    color: tap == null ? const Color(0xff1d1d21) : background,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(rounding),
      side: tap == null
          ? BorderSide.none
          : const BorderSide(color: Colors.white24, width: .8),
    ),
    clipBehavior: Clip.antiAlias,
    child: button,
  );
}

Widget item(
  String s,
  VoidCallback? tap, {
  String? sub,
  IconData? icon,
  Widget? leading,
  Widget? tail,
  Color? color,
  Color? iconColor,
  double horizontalPadding = 10,
}) => ListTile(
  contentPadding: EdgeInsets.symmetric(horizontal: horizontalPadding),
  onTap: tap,
  leading:
      leading ??
      (icon == null ? null : Icon(icon, color: iconColor ?? color ?? muted)),
  title: Text(
    s,
    style: TextStyle(
      color: color ?? Colors.white,
      fontSize: 16,
      fontWeight: FontWeight.w500,
    ),
  ),
  subtitle: sub == null ? null : label(sub, size: 13),
  trailing:
      tail ??
      (tap == null
          ? null
          : const Icon(Icons.chevron_right_rounded, color: muted, size: 21)),
);

Widget metricCell(
  String name,
  String value, {
  Color color = AppColors.text,
  double size = 21,
}) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    label(name),
    gap(4),
    metric(value, size: size, color: color),
  ],
);
Widget split(Widget left, Widget right, {double space = 14}) => IntrinsicHeight(
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: Center(
          child: Align(alignment: Alignment.centerLeft, child: left),
        ),
      ),
      VerticalDivider(width: space * 2),
      Expanded(
        child: Center(
          child: Align(alignment: Alignment.centerLeft, child: right),
        ),
      ),
    ],
  ),
);
Widget heading(
  String text,
  String detail, {
  double size = 19,
  double top = Space.page,
  double bottom = 10,
}) => SizedBox(
  width: double.infinity,
  child: Padding(
    padding: EdgeInsets.fromLTRB(Space.inset, top, Space.inset, bottom),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: Space.inset,
      children: [
        label(text, size: size, color: AppColors.text, bold: true),
        label(detail, align: TextAlign.right),
      ],
    ),
  ),
);

Widget overflowActions(
  String label,
  Map<String, VoidCallback> actions, {
  String? destructive,
}) => Padding(
  padding: const EdgeInsets.only(right: 6),
  child: PopupMenuButton<String>(
    tooltip: label,
    padding: EdgeInsets.zero,
    icon: const GlassPanel(
      radius: 21,
      raised: true,
      child: SizedBox.square(dimension: 42, child: Icon(Icons.more_horiz)),
    ),
    onSelected: (name) => actions[name]!(),
    itemBuilder: (_) => [
      for (final name in actions.keys)
        PopupMenuItem(
          value: name,
          child: Text(
            name,
            style: TextStyle(color: name == destructive ? red : AppColors.text),
          ),
        ),
    ],
  ),
);

Widget toolbarButton(
  String tooltip,
  IconData icon,
  VoidCallback onPressed, {
  Color? color,
}) => Padding(
  padding: const EdgeInsets.only(right: 6),
  child: IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    padding: EdgeInsets.zero,
    icon: GlassPanel(
      radius: 21,
      raised: true,
      child: SizedBox.square(
        dimension: 42,
        child: Icon(icon, size: 22, color: color),
      ),
    ),
  ),
);

Widget divisions(
  int total,
  int done, {
  double width = 130,
  bool Function(int)? filled,
}) => SizedBox(
  width: width,
  height: 4,
  child: Row(
    children: [
      for (int i = 0; i < total.clamp(1, 16); i++)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: gauge(
              filled != null
                  ? (filled(i) ? 1 : 0)
                  : ((done / total) * total.clamp(1, 16) - i).clamp(0, 1),
            ),
          ),
        ),
    ],
  ),
);
Widget stat(String name, String value, {Color? color}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: Row(
    children: [
      Expanded(flex: 3, child: label(name, color: AppColors.metric)),
      gap(6),
      Expanded(
        flex: 2,
        child: label(
          value,
          color: color ?? Colors.white,
          bold: true,
          align: TextAlign.end,
        ),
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
      spacing: Space.small,
      runSpacing: Space.small,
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

/// Each route shares its background with the header and system bars.
class PeakScaffold extends StatelessWidget {
  const PeakScaffold({
    super.key,
    required this.body,
    required this.appBar,
    this.floatingActionButton,
    this.bottomNavigationBar,
    this.previewBackground,
  });
  final Widget body;
  final PreferredSizeWidget appBar;
  final Widget? floatingActionButton, bottomNavigationBar;
  final AppBackground? previewBackground;

  @override
  Widget build(BuildContext context) => WallpaperScaffold(
    preview: previewBackground,
    appBar: appBar,
    floatingActionButton: floatingActionButton,
    bottomNavigationBar: bottomNavigationBar,
    body: AppSurface(
      rounded: true,
      preview: previewBackground,
      hasBottomActions: bottomNavigationBar != null,
      child: body,
    ),
  );
}

Widget page(
  String name,
  List<Widget> children, {
  double topPadding = 12,
  List<Widget>? actions,
  Widget? bottom,
  Widget? floating,
  Key? key,
}) => PeakScaffold(
  appBar: AppBar(
    title: FittedBox(fit: BoxFit.scaleDown, child: Text(name)),
    actions: actions,
  ),
  floatingActionButton: floating,
  bottomNavigationBar: bottom == null ? null : dockAction(bottom),
  body: SafeArea(
    bottom: bottom == null,
    child: Builder(
      builder: (context) => ListView(
        key: key,
        padding: EdgeInsets.fromLTRB(
          Space.page,
          topPadding,
          Space.page,
          floating == null ? actionClearance(context) : 96,
        ),
        children: children,
      ),
    ),
  ),
);

/// Scaffold.extendBody reports the actual footer height (including safe area,
/// wrapped labels and inline errors) to descendants through MediaQuery.
double actionClearance(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom + 32;

Widget tabTitle(String name, double width, {bool compact = false}) => Container(
  constraints: BoxConstraints(minHeight: compact ? 68 : 72),
  padding: compact
      ? const EdgeInsets.symmetric(horizontal: 20)
      : const EdgeInsets.fromLTRB(20, 10, 20, 14),
  child: Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: metric(name, size: 30),
          ),
        ),
      ),
      gap(6),
      Builder(
        builder: (c) => logo(
          width: MediaQuery.textScalerOf(c).scale(30) > 40 && width < 380
              ? 76
              : 101,
        ),
      ),
    ],
  ),
);
Widget tab(
  String name,
  List<Widget> children, {
  Key? key,
  Widget? footer,
  ScrollController? controller,
}) => Builder(
  builder: (context) => ListView(
    controller: controller,
    key: key,
    padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 18),
    children: [
      LayoutBuilder(builder: (_, bounds) => tabTitle(name, bounds.maxWidth)),
      for (final child in children)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.page),
          child: child,
        ),
      ?footer,
    ],
  ),
);
Future<bool> confirm(
  BuildContext c,
  String text, {
  Widget? detail,
  String yes = 'Подтвердить',
  String no = 'Отмена',
  bool danger = false,
}) async =>
    await showDialog<bool>(
      context: c,
      barrierColor: GlassStyle.of(c).barrier(),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: GlassPanel(
          radius: 18,
          raised: true,
          frosted: true,
          padding: const EdgeInsets.fromLTRB(
            20,
            Space.section,
            20,
            Space.field,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  text,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                ?detail,
                gap(12),
                if (danger) ...[
                  action(no, () => close(ctx, false)),
                  gap(Space.small),
                  action(
                    yes,
                    () => close(ctx, true),
                    background: const Color(0xff9a2427),
                  ),
                ] else
                  OverflowBar(
                    alignment: MainAxisAlignment.end,
                    spacing: Space.small,
                    overflowSpacing: Space.small,
                    children: [
                      TextButton(
                        onPressed: () => close(ctx, false),
                        child: Text(no, style: const TextStyle(color: muted)),
                      ),
                      TextButton(
                        onPressed: () => close(ctx, true),
                        child: Text(yes),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    ) ??
    false;

Future<T?> sheet<T>(
  BuildContext c,
  String name,
  List<Widget> Function(BuildContext, VoidCallback) builder, {
  bool Function()? locked,
}) => showModalBottomSheet<T>(
  context: c,
  // A drag dismisses the route directly, bypassing PopScope.
  enableDrag: locked == null,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  elevation: 0,
  barrierColor: GlassStyle.of(c).barrier(const Color(0x94000000)),
  builder: (ctx) => StatefulBuilder(
    builder: (s, update) {
      final content = Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(s).bottom),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.all(Space.small),
          child: GlassPanel(
            raised: true,
            radius: 20,
            frosted: true,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                Space.page,
                10,
                Space.page,
                20,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: const ShapeDecoration(
                        shape: StadiumBorder(),
                        color: Colors.white38,
                      ),
                    ),
                  ),
                  gap(16),
                  title(name),
                  gap(16),
                  ...builder(s, () => update(() {})),
                ],
              ),
            ),
          ),
        ),
      );
      if (locked == null) return content;
      return PopScope<T>(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          // Check synchronously even if Back arrived before the next frame.
          if (!didPop && !locked()) close(s, result);
        },
        child: AbsorbPointer(absorbing: locked(), child: content),
      );
    },
  ),
);
Future<int?> pickDay(
  BuildContext c,
  int day, {
  int? min,
  int? max,
  String? prompt,
}) async {
  DateTime localDay(int d) {
    final t = date(d);
    return DateTime(t.year, t.month, t.day);
  }

  final selected = await showDatePicker(
    context: c,
    initialDate: localDay(day),
    helpText: prompt,
    firstDate: localDay(min ?? civil(DateTime(1970))),
    lastDate: localDay(max ?? today()),
  );
  return selected == null ? null : civil(selected);
}

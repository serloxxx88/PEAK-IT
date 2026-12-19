import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'core/app_colors.dart';
import 'domain/journal.dart';
import 'store.dart';
import 'widgets/app_surface.dart';
import 'widgets/glass.dart';
export 'widgets/glass.dart';
export 'core/app_colors.dart';
export 'package:flutter/material.dart' hide Threshold;
export 'store.dart';
export 'domain/journal.dart';
export 'domain/catalog.dart';
export 'domain/progress.dart';

const orange = AppColors.accent,
    green = AppColors.green,
    red = Color(0xFFFF7778),
    muted = AppColors.caption,
    panel = AppColors.field,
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
  Color? color,
  double padding = 16,
}) => GlassPanel(
  onTap: tap,
  tint: color,
  padding: EdgeInsets.all(padding),
  child: child,
);

Widget action(
  String s,
  VoidCallback? tap, {
  IconData? icon,
  bool primary = true,
  bool warm = false,
  bool forward = false,
  bool busy = false,
  double height = 50,
}) {
  final lit = warm && primary && tap != null;
  final button = FilledButton(
    style: FilledButton.styleFrom(
      minimumSize: Size(0, height),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      backgroundColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      foregroundColor: !primary
          ? Colors.white
          : forward
          ? const Color(0xFFFF9858)
          : const Color(0xFFFF8B4A),
      disabledForegroundColor: busy
          ? AppColors.navigationIcon
          : warm
          ? const Color(0xFF89898F)
          : null,
      disabledBackgroundColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
            style: TextStyle(
              fontSize: warm && height == 52 ? 17 : 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (forward) ...[
          gap(8),
          const Icon(Icons.arrow_forward_rounded, size: 21),
        ],
      ],
    ),
  );
  return GlassPanel(
    radius: 16,
    raised: primary && tap != null,
    interactive: tap != null,
    tint: warm
        ? const Color(0xFF141418)
        : primary && tap != null
        ? const Color(0x882A2A2D)
        : const Color(0x66242428),
    child: lit
        ? DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0x99D66019), width: .8),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF48281D),
                  Color(0xFF321D16),
                  Color(0xFF251710),
                ],
                stops: [0, .52, 1],
              ),
            ),
            child: button,
          )
        : button,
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
}) => ListTile(
  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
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

/// The content sheet sits below the graphite header on every route.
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
    body: AppSurface(rounded: true, preview: previewBackground, child: body),
  );
}

Widget page(
  String name,
  List<Widget> children, {
  List<Widget>? actions,
  Widget? bottom,
  Widget? floating,
  Key? key,
}) => PeakScaffold(
  appBar: AppBar(title: Text(name), actions: actions),
  floatingActionButton: floating,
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
      padding: EdgeInsets.fromLTRB(18, 10, 18, floating == null ? 32 : 96),
      children: children,
    ),
  ),
);
Widget screenTitle(String name, {double height = 48}) => ColoredBox(
  color: AppColors.navigationBackground,
  child: Container(
    key: ValueKey('sheet-$name'),
    height: height,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
    ),
    child: Column(
      children: [
        Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(
          height: 2,
          width: double.infinity,
          child: ColoredBox(color: AppColors.navigationBackground),
        ),
      ],
    ),
  ),
);

Widget tab(
  String name,
  List<Widget> children, {
  Key? key,
  Widget? footer,
}) => Builder(
  builder: (context) => ListView(
    key: key,
    padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 18),
    children: [
      Container(
        color: AppColors.navigationBackground,
        padding: const EdgeInsets.fromLTRB(19, 12, 19, 15),
        child: Align(alignment: Alignment.centerLeft, child: logo(width: 101)),
      ),
      screenTitle(name),
      gap(16),
      for (final child in children)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: child,
        ),
      ?footer,
    ],
  ),
);
Future<bool> confirm(
  BuildContext c,
  String text, {
  String yes = 'Подтвердить',
}) async =>
    await showDialog<bool>(
      context: c,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: GlassPanel(
          radius: 18,
          raised: true,
          frosted: true,
          tint: const Color(0xA61C1C1F),
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 12),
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
                gap(12),
                OverflowBar(
                  alignment: MainAxisAlignment.end,
                  spacing: 10,
                  children: [
                    TextButton(
                      onPressed: () => close(ctx, false),
                      child: const Text(
                        'Отмена',
                        style: TextStyle(color: muted),
                      ),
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
  List<Widget> Function(BuildContext, VoidCallback) builder,
) => showModalBottomSheet<T>(
  context: c,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  elevation: 0,
  barrierColor: const Color(0x94000000),
  builder: (ctx) => StatefulBuilder(
    builder: (s, update) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(s).bottom),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.all(8),
        child: GlassPanel(
          raised: true,
          radius: 20,
          frosted: true,
          tint: const Color(0x9E18181B),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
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

import 'package:flutter/gestures.dart' show DragStartBehavior;
import '../ui.dart';

Widget choices<T extends Object>(
  Map<T, String> values,
  T selected,
  ValueChanged<T> choose,
) => GlassSegments(
  options: values,
  value: values.containsKey(selected) ? selected : null,
  onChanged: choose,
  grid: values.length > 3,
);

class GlassSegments<T extends Object> extends StatefulWidget {
  const GlassSegments({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.disabled = const <Never>{},
    this.grid = false,
    this.semantics,
  });

  final Map<T, String> options;
  final T? value;
  final ValueChanged<T> onChanged;
  final Set<T> disabled;
  final bool grid;
  final Map<T, String>? semantics;

  @override
  State<GlassSegments<T>> createState() => _GlassSegmentsState<T>();
}

class _GlassSegmentsState<T extends Object> extends State<GlassSegments<T>> {
  final _drag = ValueNotifier<double?>(null);

  @override
  void dispose() {
    _drag.dispose();
    super.dispose();
  }

  TextStyle _style(double size, {required bool selected}) =>
      Theme.of(context).textTheme.labelLarge!.copyWith(
        fontSize: size,
        letterSpacing: 0,
        height: 1.28,
        fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
      );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final keys = widget.options.keys.toList();
      final count = keys.length;
      final week = !widget.grid && count == 7;
      final scale = MediaQuery.textScalerOf(context);
      // A full week still has seven 48 dp targets at exactly 336 dp.
      final splitWeek =
          week && (bounds.maxWidth < 7 * Space.touch || scale.scale(15) > 17);
      final inset = week && !splitWeek && bounds.maxWidth < 7 * Space.touch + 4
          ? 0.0
          : 2.0;
      final width = bounds.maxWidth - inset * 2;
      final size = widget.grid || count == 3 ? 14.0 : 15.0;
      final compact = width < 22 * scale.scale(size);
      var columns = count;
      if (widget.grid) {
        columns = compact && scale.scale(size) > 17 ? 1 : 2;
      } else if (!week) {
        // Reserve the check and its gap for every possible selection.
        final available = width / count - (count == 3 ? 27 : 34);
        final style = _style(size, selected: true);
        if (widget.options.values.any(
          (label) => textWidth(context, label, style) > available,
        )) {
          columns = 1;
        }
      }

      final rows = <Widget>[];
      for (int first = 0; first < count;) {
        // Exercise format and cable type have two wide and three short labels.
        final triple = widget.grid && count == 5 && !compact && first == 2;
        final row = keys.skip(first).take(triple ? 3 : columns).toList();
        rows.add(
          _segments(
            row,
            first: first,
            width: width,
            splitWeek: splitWeek,
            fontSize: triple ? 13 : size,
          ),
        );
        first += row.length;
      }
      return contentPanel(
        padding: EdgeInsets.symmetric(horizontal: inset, vertical: 2),
        child: Column(mainAxisSize: MainAxisSize.min, children: rows),
      );
    },
  );

  Widget _segments(
    List<T> keys, {
    required int first,
    required double width,
    required bool splitWeek,
    required double fontSize,
  }) {
    final selected = keys.indexWhere((key) => key == widget.value);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final columns = splitWeek ? 4 : keys.length;

    // A compact week has four days above three centred days. Use the same
    // half-cell offset for hit testing, drag tracking and the selection lens.
    double position(Offset point) {
      final fraction = point.dx / width;
      final x = (rtl ? 1 - fraction : fraction) * columns - .5;
      if (splitWeek && point.dy >= (context.size!.height - 4) / 2) {
        return columns + (x - .5).clamp(0.0, 2.0);
      }
      return x.clamp(0.0, columns - 1).toDouble();
    }

    AlignmentDirectional alignment(double index) {
      if (columns == 1) return AlignmentDirectional.center;
      final second = index >= columns;
      final x = second ? index - columns + .5 : index;
      return AlignmentDirectional(
        2 * x / (columns - 1) - 1,
        splitWeek ? (second ? 1 : -1) : 0,
      );
    }

    void start(DragStartDetails details) {
      final index = position(details.localPosition);
      if (!widget.disabled.contains(keys[index.round()])) {
        _drag.value = first + index;
      }
    }

    void update(DragUpdateDetails details) {
      if (_drag.value != null) {
        _drag.value = first + position(details.localPosition);
      }
    }

    void cancel() => _drag.value = null;

    void end(DragEndDetails _) {
      final index = _drag.value?.round();
      cancel();
      if (index == null || index < first || index >= first + keys.length) {
        return;
      }
      final key = keys[index - first];
      if (key != widget.value && !widget.disabled.contains(key)) {
        widget.onChanged(key);
      }
    }

    final horizontal = !splitWeek && columns > 1;
    return Listener(
      onPointerCancel: (_) => cancel(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: horizontal ? start : null,
        onHorizontalDragUpdate: horizontal ? update : null,
        onHorizontalDragCancel: horizontal ? cancel : null,
        onHorizontalDragEnd: horizontal ? end : null,
        onPanStart: splitWeek ? start : null,
        onPanUpdate: splitWeek ? update : null,
        onPanCancel: splitWeek ? cancel : null,
        onPanEnd: splitWeek ? end : null,
        child: Stack(
          children: [
            Positioned.fill(
              child: ValueListenableBuilder<double?>(
                valueListenable: _drag,
                builder: (_, drag, _) {
                  final index = drag == null
                      ? selected.toDouble()
                      : drag - first;
                  if (index < 0 || index >= keys.length) {
                    return const SizedBox.shrink();
                  }
                  return AnimatedAlign(
                    alignment: alignment(index),
                    duration: reduced || drag != null
                        ? Duration.zero
                        : const Duration(milliseconds: 190),
                    curve: Curves.easeOutCubic,
                    child: FractionallySizedBox(
                      widthFactor: 1 / columns,
                      heightFactor: splitWeek ? .5 : 1,
                      child: _lens(context, drag != null, reduced),
                    ),
                  );
                },
              ),
            ),
            if (splitWeek)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buttons(keys.take(columns), fontSize),
                  _buttons(keys.skip(columns), fontSize, centered: true),
                ],
              )
            else
              _buttons(keys, fontSize),
          ],
        ),
      ),
    );
  }

  Widget _lens(BuildContext context, bool active, bool reduced) =>
      TweenAnimationBuilder<double>(
        tween: Tween(end: active && !reduced ? 1 : 0),
        duration: reduced
            ? Duration.zero
            : Duration(milliseconds: active ? 125 : 190),
        curve: Curves.easeOutCubic,
        builder: (_, lift, _) => Padding(
          padding: EdgeInsets.all(2 - 2 * lift),
          child: DecoratedBox(
            key: const ValueKey('segment-lens'),
            decoration: BoxDecoration(
              color: Color.lerp(
                const Color(0xff2d2e32),
                const Color(0xff404148),
                lift,
              ),
              borderRadius: BorderRadius.circular(10),
              border: MediaQuery.highContrastOf(context)
                  ? Border.all(color: Colors.white)
                  : null,
            ),
          ),
        ),
      );

  Widget _buttons(Iterable<T> keys, double fontSize, {bool centered = false}) {
    final pair = widget.options.length == 2;
    final week = !widget.grid && widget.options.length == 7;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (centered) const Spacer(),
          for (final key in keys)
            Expanded(
              flex: 2,
              child: Semantics(
                selected: key == widget.value,
                inMutuallyExclusiveGroup: true,
                child: TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.symmetric(
                      horizontal: week ? 2 : 4,
                      vertical: 6,
                    ),
                    splashFactory: NoSplash.splashFactory,
                    minimumSize: const Size(0, Space.touch),
                    visualDensity: VisualDensity.standard,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(10)),
                    ),
                    foregroundColor: key == widget.value
                        ? AppColors.text
                        : const Color(0xffc6c7cf),
                    disabledForegroundColor: Colors.white30,
                    textStyle: _style(fontSize, selected: key == widget.value),
                  ),
                  onPressed: widget.disabled.contains(key)
                      ? null
                      : () => widget.onChanged(key),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (key == widget.value) ...[
                        Icon(
                          Icons.check_rounded,
                          size: pair ? 18 : 15,
                          color: orange,
                        ),
                        gap(pair ? 8 : 4),
                      ],
                      Flexible(
                        child: Text(
                          widget.options[key]!,
                          textAlign: TextAlign.center,
                          semanticsLabel: widget.semantics?[key],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (centered) const Spacer(),
        ],
      ),
    );
  }
}

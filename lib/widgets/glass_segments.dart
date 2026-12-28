import 'package:flutter/gestures.dart' show DragStartBehavior;
import '../ui.dart';

class GlassSegments<T extends Object> extends StatefulWidget {
  const GlassSegments({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.disabled = const <Never>{},
    this.accent = false,
    this.semantics,
  });

  final Map<T, String> options;
  final T? value;
  final ValueChanged<T> onChanged;
  final Set<T> disabled;
  final bool accent;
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

  @override
  Widget build(BuildContext context) {
    final scaled = MediaQuery.textScalerOf(context).scale(14);
    final largeLabels =
        widget.semantics != null &&
        (scaled > 17 ||
            widget.options.values.any(
              (label) =>
                  textWidth(
                        context,
                        label,
                        const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ) +
                      43 >
                  (MediaQuery.sizeOf(context).width - 2 * Space.page) /
                      widget.options.length,
            ));
    if (largeLabels ||
        scaled > 17 &&
            widget.options.values.any((label) => label.length > 6) &&
            scaled * 22 > MediaQuery.sizeOf(context).width) {
      return box(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final option in widget.options.entries)
              Semantics(
                selected: option.key == widget.value,
                inMutuallyExclusiveGroup: true,
                child: TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                    backgroundColor: option.key == widget.value
                        ? const Color(0xff3d2418)
                        : null,
                    foregroundColor: option.key == widget.value
                        ? orange
                        : AppColors.text,
                  ),
                  onPressed: widget.disabled.contains(option.key)
                      ? null
                      : () => widget.onChanged(option.key),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 26,
                        child: option.key == widget.value
                            ? const Icon(Icons.check_rounded, size: 18)
                            : null,
                      ),
                      Expanded(
                        child: Text(
                          option.value,
                          semanticsLabel: widget.semantics?[option.key],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        padding: 4,
      );
    }
    if (widget.options.length != 7) return _segments(splitWeek: false);
    return LayoutBuilder(
      builder: (context, bounds) {
        final cell = bounds.maxWidth / 7;
        final split =
            cell < Space.touch ||
            widget.options.values.any(
              (day) =>
                  textWidth(
                        context,
                        day,
                        const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ) +
                      8 >
                  cell,
            );
        return _segments(splitWeek: split);
      },
    );
  }

  Widget _segments({required bool splitWeek}) {
    final keys = widget.options.keys.toList();
    final selected = keys.indexWhere((key) => key == widget.value);
    assert((widget.value == null || selected >= 0) && keys.length > 1);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final columns = splitWeek ? 4 : keys.length;

    // A compact week has four days above three centred days. Use the same
    // half-cell offset for hit testing, drag tracking and the selection lens.
    double position(Offset point) {
      final size = context.size!;
      final fraction = point.dx / size.width;
      final x = (rtl ? 1 - fraction : fraction) * columns - .5;
      if (splitWeek && point.dy >= size.height / 2) {
        return columns + (x - .5).clamp(0.0, 2.0);
      }
      return x.clamp(0.0, columns - 1).toDouble();
    }

    AlignmentDirectional alignment(double index) {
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
        _drag.value = index;
      }
    }

    void update(DragUpdateDetails details) {
      if (_drag.value != null) _drag.value = position(details.localPosition);
    }

    void cancel() => _drag.value = null;

    void end(DragEndDetails _) {
      final index = _drag.value?.round();
      cancel();
      if (index != null &&
          index != selected &&
          !widget.disabled.contains(keys[index])) {
        widget.onChanged(keys[index]);
      }
    }

    return contentPanel(
      // Flutter can report drag end even for a cancelled pointer.
      child: Listener(
        onPointerCancel: (_) => cancel(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragStart: splitWeek ? null : start,
          onHorizontalDragUpdate: splitWeek ? null : update,
          onHorizontalDragCancel: splitWeek ? null : cancel,
          onHorizontalDragEnd: splitWeek ? null : end,
          onPanStart: splitWeek ? start : null,
          onPanUpdate: splitWeek ? update : null,
          onPanCancel: splitWeek ? cancel : null,
          onPanEnd: splitWeek ? end : null,
          child: Stack(
            children: [
              Positioned.fill(
                child: ValueListenableBuilder<double?>(
                  valueListenable: _drag,
                  builder: (_, drag, _) => selected < 0 && drag == null
                      ? const SizedBox.shrink()
                      : AnimatedAlign(
                          alignment: alignment(drag ?? selected.toDouble()),
                          duration: reduced || drag != null
                              ? Duration.zero
                              : const Duration(milliseconds: 190),
                          curve: Curves.easeOutCubic,
                          child: FractionallySizedBox(
                            widthFactor: 1 / columns,
                            heightFactor: splitWeek ? .5 : 1,
                            child: _lens(context, drag != null, reduced),
                          ),
                        ),
                ),
              ),
              if (splitWeek)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buttons(widget.options.entries.take(columns)),
                    _buttons(
                      widget.options.entries.skip(columns),
                      centered: true,
                    ),
                  ],
                )
              else
                _buttons(widget.options.entries),
            ],
          ),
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
          padding: EdgeInsets.symmetric(
            horizontal: 3 - 2 * lift,
            vertical: 4 - 2 * lift,
          ),
          child: widget.accent
              ? DecoratedBox(
                  key: const ValueKey('segment-lens'),
                  decoration: BoxDecoration(
                    color: const Color(0xff3d2418),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: orange, width: .8),
                  ),
                  child: const SizedBox.expand(),
                )
              : DecoratedBox(
                  key: const ValueKey('segment-lens'),
                  decoration: BoxDecoration(
                    color: Color.lerp(
                      const Color(0xff404148),
                      const Color(0xff54565f),
                      lift,
                    ),
                    borderRadius: BorderRadius.circular(11),
                    border: MediaQuery.highContrastOf(context)
                        ? Border.all(color: Colors.white)
                        : null,
                  ),
                ),
        ),
      );

  Widget _buttons(
    Iterable<MapEntry<T, String>> entries, {
    bool centered = false,
  }) => Row(
    children: [
      if (centered) const Spacer(),
      for (final option in entries)
        Expanded(
          flex: 2,
          child: Semantics(
            selected: option.key == widget.value,
            inMutuallyExclusiveGroup: true,
            child: TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.semantics == null ? 4 : 11,
                ),
                splashFactory: NoSplash.splashFactory,
                minimumSize: Size(
                  0,
                  widget.accent && MediaQuery.sizeOf(context).height >= 840
                      ? 56
                      : 48,
                ),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(8)),
                ),
                foregroundColor: option.key == widget.value
                    ? widget.accent
                          ? orange
                          : Colors.white
                    : muted,
                disabledForegroundColor: Colors.white30,
              ),
              onPressed: widget.disabled.contains(option.key)
                  ? null
                  : () => widget.onChanged(option.key),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.accent && option.key == widget.value) ...[
                      const Icon(Icons.check_rounded, size: 16),
                      gap(5),
                    ],
                    Text(
                      option.value,
                      semanticsLabel: widget.semantics?[option.key],
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      if (centered) const Spacer(),
    ],
  );
}

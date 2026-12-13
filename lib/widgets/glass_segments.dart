import 'package:flutter/gestures.dart' show DragStartBehavior;
import '../ui.dart';

class GlassSegments<T extends Object> extends StatefulWidget {
  const GlassSegments({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.disabled = const <Never>{},
  });

  final Map<T, String> options;
  final T? value;
  final ValueChanged<T> onChanged;
  final Set<T> disabled;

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
    final keys = widget.options.keys.toList();
    final selected = keys.indexWhere((key) => key == widget.value);
    assert((widget.value == null || selected >= 0) && keys.length > 1);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final reduced = MediaQuery.disableAnimationsOf(context);
    double position(double x) {
      final fraction = x / context.size!.width;
      return ((rtl ? 1 - fraction : fraction) * keys.length - .5)
          .clamp(0, keys.length - 1)
          .toDouble();
    }

    return GlassPanel(
      // Flutter can report drag end even for a cancelled pointer.
      child: Listener(
        onPointerCancel: (_) => _drag.value = null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragStart: (e) {
            final start = position(e.localPosition.dx);
            if (!widget.disabled.contains(keys[start.round()])) {
              _drag.value = start;
            }
          },
          onHorizontalDragUpdate: (e) {
            if (_drag.value != null) _drag.value = position(e.localPosition.dx);
          },
          onHorizontalDragCancel: () => _drag.value = null,
          onHorizontalDragEnd: (_) {
            final index = _drag.value?.round();
            _drag.value = null;
            if (index == null ||
                index == selected ||
                widget.disabled.contains(keys[index])) {
              return;
            }
            widget.onChanged(keys[index]);
          },
          child: Stack(
            children: [
              Positioned.fill(
                child: ValueListenableBuilder<double?>(
                  valueListenable: _drag,
                  builder: (_, drag, _) => selected < 0 && drag == null
                      ? const SizedBox.shrink()
                      : AnimatedAlign(
                          alignment: AlignmentDirectional(
                            2 * (drag ?? selected) / (keys.length - 1) - 1,
                            0,
                          ),
                          duration: reduced || drag != null
                              ? Duration.zero
                              : const Duration(milliseconds: 190),
                          curve: Curves.easeOutCubic,
                          child: FractionallySizedBox(
                            widthFactor: 1 / keys.length,
                            heightFactor: 1,
                            child: _lens(drag != null, reduced),
                          ),
                        ),
                ),
              ),
              _buttons(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _lens(bool active, bool reduced) => TweenAnimationBuilder<double>(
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
      child: GlassPanel(
        key: const ValueKey('segment-lens'),
        raised: true,
        radius: 11,
        selection: true,
        tint: Color.lerp(
          const Color(0x23FFFFFF),
          const Color(0x54FFFFFF),
          lift,
        ),
        child: const SizedBox.expand(),
      ),
    ),
  );

  Widget _buttons() => Row(
    children: [
      for (final option in widget.options.entries)
        Expanded(
          child: Semantics(
            selected: option.key == widget.value,
            inMutuallyExclusiveGroup: true,
            child: TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                splashFactory: NoSplash.splashFactory,
                minimumSize: const Size(0, 48),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(8)),
                ),
                foregroundColor: option.key == widget.value
                    ? Colors.white
                    : muted,
                disabledForegroundColor: Colors.white30,
              ),
              onPressed: widget.disabled.contains(option.key)
                  ? null
                  : () => widget.onChanged(option.key),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  option.value,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

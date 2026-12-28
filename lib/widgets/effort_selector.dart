import 'dart:math' as math;

import '../ui.dart';

class EffortSelector extends StatelessWidget {
  const EffortSelector({
    super.key,
    required this.warm,
    required this.effort,
    required this.onPick,
  });

  final bool warm;
  final Effort? effort;

  /// A null pick is the warm-up button. The owner handles toggling off.
  final ValueChanged<Effort?> onPick;

  static const _warmLabel = 'Разминка';
  static const _warmStyle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: -.2,
    height: 1.15,
  );

  @override
  Widget build(BuildContext context) {
    final selected = warm ? null : effort;
    final captionColor = switch (selected) {
      null => warm ? const Color(0xFFD0D0D4) : muted,
      Effort.maximum => const Color(0xFFFF6767),
      _ => effortColor(selected),
    };
    return Column(
      key: const ValueKey('effort-selector'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.inset,
            Space.page,
            Space.inset,
            Space.small,
          ),
          child: LayoutBuilder(
            builder: (context, bounds) {
              const heading = Text(
                'Усилие',
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 19,
                  height: 24 / 19,
                  fontWeight: FontWeight.w700,
                ),
              );
              const style = TextStyle(
                fontSize: 15,
                height: 1.3,
                fontWeight: FontWeight.w600,
              );
              final caption = Text(
                warm ? _warmLabel : selected?.title ?? 'Не выбрано',
                style: style.copyWith(
                  color: captionColor,
                  fontWeight: warm || selected != null ? null : FontWeight.w400,
                ),
              );
              // Keep tap targets still when changing to the longest label.
              final needed =
                  textWidth(context, heading.data!, heading.style!) +
                  Space.inset +
                  textWidth(context, Effort.maximum.title, style);
              if (needed > bounds.maxWidth) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: Space.inset,
                  children: [heading, caption],
                );
              }
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  heading,
                  Flexible(child: caption),
                ],
              );
            },
          ),
        ),
        box(LayoutBuilder(builder: _buttons), padding: Space.inset, radius: 16),
      ],
    );
  }

  Widget _buttons(BuildContext context, BoxConstraints bounds) {
    final levels = [
      for (final level in Effort.values) Expanded(child: _option(level)),
    ];
    // Reserve room for the bold label even before selection so taps never move.
    final minWarm = math.max(
      86.0,
      textWidth(context, _warmLabel, _warmStyle) + Space.small,
    );
    final maxWarm = bounds.maxWidth - levels.length * Space.touch - 1;
    if (minWarm > maxWarm) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _option(null),
          const Divider(height: 1, indent: Space.small, endIndent: Space.small),
          Row(children: levels),
        ],
      );
    }
    final preferred = bounds.maxWidth * 1.76 / (levels.length + 1.76);
    return Row(
      children: [
        SizedBox(
          width: preferred.clamp(minWarm, maxWarm),
          child: _option(null),
        ),
        SizedBox(
          width: 1,
          height: 22,
          child: warm || effort == Effort.low
              ? null
              : const ColoredBox(color: Color(0x23FFFFFF)),
        ),
        ...levels,
      ],
    );
  }

  Widget _option(Effort? level) {
    final active = level == null ? warm : !warm && effort == level;
    final color = level == null ? warmUpColor : effortColor(level);
    final ink = !active
        ? const Color(0xFFE3E3E8)
        : level == null
        ? const Color(0xFFEEEEEF)
        : color;
    return TextButton(
      key: ValueKey('effort-${level?.name ?? 'warm'}'),
      style: TextButton.styleFrom(
        minimumSize: const Size.square(Space.touch),
        visualDensity: VisualDensity.standard,
        padding: EdgeInsets.zero,
        backgroundColor: active
            ? color.withValues(alpha: level == null ? .29 : .17)
            : null,
        foregroundColor: ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: () => onPick(level),
      child: Semantics(
        label: level?.title,
        selected: active,
        inMutuallyExclusiveGroup: true,
        child: level == null
            ? Text(
                _warmLabel,
                style: active
                    ? _warmStyle
                    : _warmStyle.copyWith(fontWeight: FontWeight.w500),
              )
            : _bars(level, ink, active),
      ),
    );
  }

  Widget _bars(Effort level, Color ink, bool active) {
    const heights = [7.0, 12.0, 17.0, 21.0];
    final dimmed = ink.withValues(alpha: active ? .23 : .18);
    return AnimatedScale(
      scale: active ? 1.09 : 1,
      duration: const Duration(milliseconds: 160),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 3,
        children: [
          for (final (index, height) in heights.indexed)
            Container(
              width: 4,
              height: height,
              decoration: BoxDecoration(
                color: index <= level.index ? ink : dimmed,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      ),
    );
  }
}

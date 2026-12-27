import 'package:flutter/material.dart';

import '../core/app_colors.dart';

/// Only the floating dock provides a filtered background for the amber tint.
class PrimarySurface extends StatelessWidget {
  const PrimarySurface({
    super.key,
    required this.child,
    this.overGlass = false,
  });
  final Widget child;
  final bool overGlass;

  static final _tinted = [
    for (final color in AppColors.amber) color.withValues(alpha: .95),
  ];

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      shape: const StadiumBorder(),
      gradient: LinearGradient(
        begin: const Alignment(-1, -1),
        end: const Alignment(-.35, 3.2),
        colors: overGlass ? _tinted : AppColors.amber,
        stops: const [0, .28, .65, 1],
      ),
    ),
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: const ShapeDecoration(
        shape: StadiumBorder(
          side: BorderSide(color: Color(0x40FFFFFF), width: .8),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    ),
  );
}

/// Shared by the three tabs, appearance preview and live workout setup.
/// Only an active workout has a separately tappable control on the right.
class WorkoutButton extends StatelessWidget {
  const WorkoutButton({
    super.key,
    required this.onPressed,
    this.label = 'Начать тренировку',
    this.compact = false,
    this.overGlass = false,
    this.onPause,
    this.paused = false,
  });

  final VoidCallback? onPressed, onPause;
  final String label;
  final bool compact, paused, overGlass;

  static double height(BuildContext context) =>
      56 + (MediaQuery.textScalerOf(context).scale(17) - 17).clamp(0, 40) * 2.5;

  @override
  Widget build(BuildContext context) {
    final large = !compact && MediaQuery.textScalerOf(context).scale(17) > 22;
    final title = Text(
      label,
      textAlign: TextAlign.center,
      style: TextStyle(
        height: 1.15,
        fontSize: compact ? 15 : 17,
        fontWeight: FontWeight.w700,
      ),
    );
    return SizedBox(
      key: const ValueKey('workout-accessory'),
      height: height(context),
      child: PrimarySurface(
        overGlass: overGlass,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  foregroundColor: AppColors.ink,
                  disabledForegroundColor: AppColors.ink,
                  minimumSize: const Size(0, 48),
                  padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 16),
                  shape: const StadiumBorder(),
                ),
                onPressed: onPressed,
                child: Row(
                  children: [
                    if (!compact) const SizedBox(width: 11),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (!compact) ...[
                            const Icon(Icons.fitness_center_rounded, size: 21),
                            const SizedBox(width: 10),
                          ],
                          Flexible(
                            child: LayoutBuilder(
                              builder: (_, box) => FittedBox(
                                fit: BoxFit.scaleDown,
                                child: large
                                    ? SizedBox(
                                        width: box.maxWidth,
                                        child: title,
                                      )
                                    : title,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onPause == null)
                      const Icon(Icons.play_arrow_rounded, size: 25),
                  ],
                ),
              ),
            ),
            if (onPause != null)
              IconButton(
                tooltip: paused ? 'Возобновить занятие' : 'Пауза занятия',
                icon: Icon(
                  paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                ),
                color: AppColors.ink,
                onPressed: onPause,
              ),
          ],
        ),
      ),
    );
  }
}

part of 'workout.dart';

/// Both routes read the same timestamps. Only the visible clock ticks.
class _WorkoutClock extends StatefulWidget {
  const _WorkoutClock(this.now, {this.slim = false});
  final int Function() now;
  final bool slim;

  @override
  State<_WorkoutClock> createState() => _WorkoutClockState();
}

class _WorkoutClockState extends State<_WorkoutClock> {
  Timer? timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled) {
      timer?.cancel();
      timer = null;
    } else {
      timer ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> change(void Function(Session) edit) async {
    await store.change((j) => edit(j.draft!));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final session = diary.draft;
    if (session == null) return const SizedBox.shrink();
    final now = widget.now();
    final rest = session.restSeconds(now);
    final paused = session.paused != null;
    final running = session.restEnd != null;
    final play = rest == null;
    final workoutHint = paused ? 'Продолжить занятие' : 'Пауза занятия';
    final restHint = play
        ? 'Начать отдых'
        : running
        ? 'Пауза отдыха'
        : 'Продолжить отдых';
    void toggleWorkout() => change((s) => s.togglePause(widget.now()));
    void toggleRest() => change((s) => s.toggleRest(widget.now(), diary.rest));
    void extendRest() => change((s) => s.extendRest(widget.now()));
    void resetRest() => change((s) => s.startRest(0, widget.now()));

    String stampClock(int seconds) {
      final time = clock(seconds.abs());
      final value = seconds.abs() < 3600 ? time.substring(3) : time;
      return seconds < 0 ? '−$value' : value;
    }

    final elapsed = stampClock(session.seconds(now));
    final remaining = stampClock(rest ?? diary.rest);
    final slim = widget.slim;
    final size = slim ? 16.0 : 24.0;

    Widget button(
      String hint,
      VoidCallback onTap,
      Widget content, {
      String? value,
    }) => Semantics(
      button: true,
      label: hint,
      value: value,
      onTap: onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: hint,
        excludeFromSemantics: true,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: Space.touch,
              minWidth: Space.touch,
            ),
            child: content,
          ),
        ),
      ),
    );

    Widget counter(
      String caption,
      String value,
      String hint,
      VoidCallback onTap,
      bool running,
      Color color,
    ) => button(
      hint,
      onTap,
      Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: label(caption, size: slim ? 13 : 14),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (slim)
                Icon(
                  running ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: orange,
                  size: 20,
                ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: size,
                      color: color,
                      fontWeight: FontWeight.w600,
                      fontFeatures: digits,
                    ),
                  ),
                ),
              ),
              if (!slim)
                Icon(
                  running ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: orange,
                  size: 24,
                ),
            ],
          ),
        ],
      ),
      value: value,
    );

    final activity = counter(
      slim
          ? 'Занятие'
          : paused
          ? 'На паузе'
          : 'Тренировка',
      elapsed,
      workoutHint,
      toggleWorkout,
      !paused,
      paused ? orange : AppColors.text,
    );
    final countdown = counter(
      'Отдых',
      remaining,
      restHint,
      toggleRest,
      running,
      rest == null
          ? AppColors.text
          : rest <= 0
          ? red
          : green,
    );
    final restGroup = Row(
      children: [
        Expanded(child: countdown),
        button(
          play ? 'Начать отдых на 15 секунд' : 'Добавить 15 секунд отдыха',
          extendRest,
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(16) > 20 ? 74 : 58,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (play)
                      const Icon(
                        Icons.play_arrow_rounded,
                        size: 18,
                        color: orange,
                      ),
                    Text(
                      play ? '15 с' : '+15 с',
                      style: const TextStyle(
                        color: orange,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (!play)
          button(
            'Сбросить отдых',
            resetRest,
            const Icon(Icons.stop_rounded, color: muted, size: 22),
          ),
      ],
    );
    final panel = LayoutBuilder(
      builder: (context, bounds) {
        final wide = MediaQuery.textScalerOf(context).scale(16) > 20;
        final long = elapsed.length > 5 || remaining.length > 6;
        final stacked =
            wide ||
            bounds.maxWidth < (slim ? (long ? 314 : 280) : (long ? 380 : 326));
        final row = stacked
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [activity, const Divider(height: 1), restGroup],
              )
            : Row(
                children: [
                  Expanded(flex: 4, child: activity),
                  const SizedBox(height: 42, child: VerticalDivider(width: 1)),
                  Expanded(flex: 7, child: restGroup),
                ],
              );
        return ConstrainedBox(
          constraints: BoxConstraints(minHeight: slim ? 56 : 76),
          child: row,
        );
      },
    );
    if (slim) {
      return GlassPanel(
        raised: true,
        radius: 16,
        child: KeyedSubtree(
          key: const ValueKey('exercise-clock'),
          child: panel,
        ),
      );
    }
    final compact = MediaQuery.sizeOf(context).height < 840;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, compact ? 8 : 14, 16, 2),
      child: box(
        panel,
        colors: AppColors.calendarGradient,
        padding: compact ? 10 : 16,
      ),
    );
  }
}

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
    final left = (session.restEnd ?? now) - now;
    final rest = session.restLeft ?? (left > 0 ? (left / 1000).ceil() : 0);
    final paused = session.paused != null;
    final running = rest > 0 && session.restEnd != null;
    final workoutHint = paused ? 'Возобновить занятие' : 'Пауза занятия';
    final restHint = rest <= 0 ? 'Запустить отдых' : 'Пауза или продолжение';
    void toggleWorkout() => change((s) => s.togglePause(widget.now()));
    void toggleRest() => change((s) {
      if (running) {
        s.restLeft = rest;
        s.restEnd = null;
      } else {
        s.restEnd = widget.now() + (rest <= 0 ? diary.rest : rest) * 1000;
        s.restLeft = null;
      }
    });
    void extendRest() => change((s) {
      if (s.restLeft != null) {
        s.restLeft = rest + 15;
      } else {
        s.restEnd = widget.now() + (rest.clamp(0, 7200) + 15) * 1000;
      }
    });
    void resetRest() => change((s) => s.restEnd = s.restLeft = null);

    const time = TextStyle(
      fontWeight: FontWeight.w600,
      fontSize: 16,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    Widget button(
      String tooltip,
      IconData icon,
      VoidCallback action,
      Color color,
    ) => IconButton(
      tooltip: tooltip,
      icon: Icon(icon, size: 22, color: color),
      onPressed: action,
    );
    if (widget.slim) {
      const divider = VerticalDivider(
        width: 1,
        thickness: 1,
        indent: 11,
        endIndent: 11,
        color: Colors.white12,
      );
      // The entire clock is tappable, leaving room for two independent timers
      // and the rest controls even on a 320 dp phone.
      Widget counter({
        required String hint,
        required int seconds,
        required IconData icon,
        required Color accent,
        required Color valueColor,
        required VoidCallback onTap,
      }) => Expanded(
        child: Tooltip(
          message: hint,
          child: InkWell(
            onTap: onTap,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 20, color: accent),
                      gap(6),
                      Text(
                        seconds < 3600
                            ? clock(seconds).substring(3)
                            : clock(seconds),
                        style: time.copyWith(color: valueColor),
                      ),
                      if (icon == Icons.timer_outlined)
                        const Icon(
                          Icons.play_arrow_rounded,
                          size: 22,
                          color: orange,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      return GlassPanel(
        raised: true,
        radius: 16,
        child: SizedBox(
          key: const ValueKey('exercise-clock'),
          height: 56,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              counter(
                hint: workoutHint,
                seconds: session.seconds(now),
                icon: paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                accent: orange,
                valueColor: paused ? orange : Colors.white,
                onTap: toggleWorkout,
              ),
              divider,
              counter(
                hint: restHint,
                seconds: rest == 0 ? diary.rest : rest,
                icon: rest == 0
                    ? Icons.timer_outlined
                    : running
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                accent: rest > 0 ? green : muted,
                valueColor: rest > 0 ? green : AppColors.text,
                onTap: toggleRest,
              ),
              divider,
              SizedBox(
                width: 54,
                child: TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                  onPressed: extendRest,
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '+15 с',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              if (rest > 0)
                button('Сброс', Icons.stop_rounded, resetRest, muted),
            ],
          ),
        ),
      );
    }
    String stampClock(int seconds) =>
        seconds < 3600 ? clock(seconds).substring(3) : clock(seconds);
    final elapsed = session.seconds(now);
    final activity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        label(
          paused ? 'На паузе' : 'Тренировка',
          color: paused ? orange : muted,
        ),
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: metric(stampClock(elapsed), size: 28),
              ),
            ),
            gap(8),
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white24),
                color: AppColors.panel,
              ),
              child: button(
                workoutHint,
                paused ? Icons.play_circle : Icons.pause_rounded,
                toggleWorkout,
                orange,
              ),
            ),
          ],
        ),
      ],
    );
    final countdown = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        label('Отдых'),
        Row(
          children: [
            Expanded(
              child: Tooltip(
                message: restHint,
                child: InkWell(
                  onTap: toggleRest,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: metric(
                              stampClock(rest == 0 ? diary.rest : rest),
                              size: 24,
                              color: rest == 0 ? AppColors.text : green,
                            ),
                          ),
                        ),
                        Icon(
                          running
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: orange,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                padding: EdgeInsets.zero,
              ),
              onPressed: extendRest,
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '+15 с',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            if (rest > 0) button('Сброс', Icons.stop_rounded, resetRest, muted),
          ],
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
      child: box(
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 76),
          child:
              MediaQuery.sizeOf(context).width < 360 ||
                  MediaQuery.textScalerOf(context).scale(14) > 18
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [activity, const Divider(), countdown],
                )
              : Row(
                  children: [
                    Expanded(flex: rest > 0 ? 4 : 5, child: activity),
                    SizedBox(
                      height: 72,
                      child: VerticalDivider(
                        width: MediaQuery.sizeOf(context).width < 380 ? 20 : 32,
                      ),
                    ),
                    Expanded(flex: 6, child: countdown),
                  ],
                ),
        ),
        colors: AppColors.calendarGradient,
        padding: MediaQuery.sizeOf(context).height < 840 ? 10 : 16,
      ),
    );
  }
}

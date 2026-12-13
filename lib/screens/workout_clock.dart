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
          height: 48,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              counter(
                hint: workoutHint,
                seconds: session.seconds(now),
                icon: paused ? Icons.play_circle : Icons.pause_circle_outline,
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
                valueColor: rest > 0 ? green : muted,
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
                    child: Text('+15 с'),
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
    final workout = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(
          workoutHint,
          paused ? Icons.play_circle : Icons.pause_circle_outline,
          toggleWorkout,
          orange,
        ),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(clock(session.seconds(now)), style: time),
          ),
        ),
      ],
    );
    final countdown = Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              rest == 0 ? 'Отдых · ${diary.rest} с' : 'Отдых · ${clock(rest)}',
              style: time.copyWith(
                fontSize: 14,
                color: rest > 0 ? green : muted,
              ),
            ),
          ),
        ),
        button(
          restHint,
          running ? Icons.pause_rounded : Icons.play_arrow_rounded,
          toggleRest,
          rest > 0 ? green : orange,
        ),
        TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 5),
          ),
          onPressed: extendRest,
          child: const Text('+15 с'),
        ),
        if (rest > 0) button('Сброс', Icons.stop_rounded, resetRest, muted),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
      child: GlassPanel(
        raised: true,
        radius: 18,
        child: LayoutBuilder(
          builder: (context, bounds) {
            final compact =
                bounds.maxWidth < (rest > 0 ? 362 : 320) ||
                MediaQuery.textScalerOf(context).scale(14) > 16;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (compact) ...[
                  workout,
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: countdown,
                  ),
                ] else
                  Row(
                    children: [
                      SizedBox(width: 118, child: workout),
                      gap(8),
                      Expanded(child: countdown),
                    ],
                  ),
                if (paused)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: label('Таймер занятия на паузе', color: orange),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

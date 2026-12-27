import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../store.dart';
import 'home_rating.dart' show sportPlaceholder;
import 'bench/bench_sequence.dart';
import 'start_motion.dart';
import 'start_painter.dart';
import 'sunrise.dart';

export 'start_motion.dart' show StartArt;

class StartTransition extends StatefulWidget {
  const StartTransition({
    super.key,
    required this.dawn,
    required this.art,
    required this.login,
    required this.category,
    required this.home,
    required this.ratingKey,
  });
  final Animation<double> dawn;
  final StartArt art;
  final String login, category;
  final Widget home;
  final GlobalKey ratingKey;
  @override
  State<StartTransition> createState() => _StartTransitionState();
}

class _StartTransitionState extends State<StartTransition> {
  final _time = ValueNotifier<double>(0);
  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  Widget _success(BuildContext context, BoxConstraints box) {
    final layout = StartLayout(
      box.biggest,
      MediaQuery.viewPaddingOf(context),
      MediaQuery.textScalerOf(context),
    );
    return Semantics(
      container: true,
      label:
          'Аккаунт создан. ${widget.login}. Весовая категория ${widget.category}',
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: nightColor),
          Positioned.fromRect(
            rect: layout.mountain,
            child: RepaintBoundary(
              child: CustomPaint(painter: SunrisePainter(widget.dawn)),
            ),
          ),
          RepaintBoundary(
            child: CustomPaint(
              painter: StartPainter(
                art: widget.art,
                layout: layout,
                time: _time,
                dawn: widget.dawn,
                login: widget.login,
                category: widget.category,
                reduced: false,
                successOnly: true,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge(double glow) {
    final rank = store.sport == null
        ? store.score?.rank ?? 1
        : store.sport!.rank;
    if (rank == null) {
      return sportPlaceholder;
    }
    return LayoutBuilder(
      builder: (context, box) {
        final margin = (box.maxWidth - 102 * box.maxWidth / 50.281) / 2;
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              left: margin,
              right: margin,
              top: margin,
              bottom: margin,
              child: Opacity(
                opacity: glow,
                child: Image.asset(
                  'design/assets/levels_v1/glow-1.png',
                  excludeFromSemantics: true,
                ),
              ),
            ),
            SvgPicture.asset(
              'design/assets/levels_v1/$rank.svg',
              semanticsLabel: 'Уровень $rank',
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => BenchSequence(
      dawn: widget.dawn,
      success: LayoutBuilder(builder: _success),
      home: widget.home,
      ratingKey: widget.ratingKey,
      badge: _badge,
      vibrate: store.data.vibrate,
      sound: store.data.sound,
    ),
  );
}

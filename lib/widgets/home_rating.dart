import 'dart:ui' as ui;
import 'package:flutter_svg/flutter_svg.dart';
import '../ui.dart';

/// Layer positions follow the 402-unit grid from 02_home.svg.
class HomeRating extends StatelessWidget {
  const HomeRating({
    required this.score,
    required this.onOpen,
    required this.onStats,
    super.key,
  });
  final Score? score;
  final VoidCallback onOpen, onStats;

  @override
  Widget build(BuildContext context) {
    final current = score;
    final rank = current?.rank ?? 1;
    final value = current?.r ?? 0;
    final low = levels[rank - 1];
    final high = rank == levels.length ? maxElo : levels[rank];
    final delta = current?.log.lastOrNull?.delta ?? 0;
    final fraction = (value - low) / (high - low);
    final caption = current == null
        ? 'Укажите массу и группу'
        : rank == levels.length
        ? 'Высший уровень'
        : '+${high - value} до уровня ${rank + 1}';
    return AspectRatio(
      aspectRatio: 402 / 96,
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: 402,
          height: 96,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: Semantics(
                  button: true,
                  label: current == null
                      ? 'Включить рейтинг'
                      : 'Рейтинг $value ELO, уровень $rank. $caption',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onOpen,
                    child: ExcludeSemantics(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            left: 24.298,
                            right: 24.298,
                            top: 0,
                            bottom: 0,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.all(
                                  Radius.circular(4),
                                ),
                                gradient: AppColors.card,
                              ),
                            ),
                          ),
                          Positioned(
                            left: 0,
                            top: 14.5,
                            child: Barbell(rank: current == null ? 0 : rank),
                          ),
                          Positioned(
                            left: 125.765,
                            top: 14.602,
                            child: current == null
                                ? const CircleAvatar(
                                    radius: 25,
                                    backgroundColor: panel,
                                    child: Icon(Icons.add, color: orange),
                                  )
                                : levelIcon(rank, size: 50.281),
                          ),
                          Positioned(
                            left: 187,
                            top: 22,
                            width: 132,
                            height: 35,
                            child: Row(
                              children: [
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      current == null
                                          ? 'Включить рейтинг'
                                          : '$value',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: current == null ? 15 : 18,
                                      ),
                                    ),
                                  ),
                                ),
                                if (delta != 0) ...[
                                  gap(5),
                                  Tooltip(
                                    message: '${signed(delta)} ELO',
                                    child: _Momentum(delta),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Positioned(
                            left: 125.765,
                            top: 68.925,
                            width: 231.887,
                            height: 5.057,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: orange.withValues(alpha: .5),
                                ),
                                borderRadius: BorderRadius.circular(2),
                              ),
                              child: FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: fraction,
                                child: const DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: orange,
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(2),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 126,
                            top: 75,
                            width: 232,
                            height: 17,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: SizedBox(
                                width: 232,
                                child: Row(
                                  children: [
                                    label('$low', size: 10),
                                    Expanded(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: label(
                                          caption,
                                          size: 10,
                                          align: TextAlign.center,
                                        ),
                                      ),
                                    ),
                                    label('$high', size: 10),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 326,
                top: 16,
                child: IconButton(
                  tooltip: 'Статистика',
                  onPressed: onStats,
                  icon: SvgPicture.asset(
                    'design/assets/home/stats.svg',
                    width: 15,
                    height: 15,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Momentum extends StatelessWidget {
  const _Momentum(this.delta);
  final int delta;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 18,
    height: 22,
    child: Stack(
      children: [
        for (final dy in [0.0, 5.0])
          Positioned(
            top: dy,
            child: Icon(
              delta > 0 ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
              color: delta > 0 ? green : red,
              size: 18,
            ),
          ),
      ],
    ),
  );
}

class Barbell extends StatelessWidget {
  final int rank;
  const Barbell({required this.rank, super.key});
  @override
  Widget build(BuildContext context) {
    final count = plateCount(rank);
    const plateWidth = 10.184;
    Widget artwork({bool shadow = false}) => Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          top: 29,
          width: 103,
          height: 9,
          child: SvgPicture.asset('design/assets/home/bar.svg'),
        ),
        for (int i = 0; i < count; i++)
          Positioned(
            left: 44.885 + plateWidth * i,
            top: 0,
            width: plateWidth,
            height: 67,
            child: SvgPicture.asset(
              'design/assets/home/plate-${i + 1}.svg',
              key: shadow ? null : ValueKey('plate-${i + 1}'),
            ),
          ),
        Positioned(
          left: 44.885 + plateWidth * count - 2.4,
          top: 29,
          width: 9,
          height: 20,
          child: SvgPicture.asset('design/assets/home/clip.svg'),
        ),
      ],
    );
    return SizedBox(
      width: 103,
      height: 67,
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          // Pixso 25:16 casts a single shadow from the combined silhouette.
          Transform.translate(
            offset: const Offset(-5, 5),
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: 4 / 3,
                sigmaY: 4 / 3,
                tileMode: TileMode.decal,
              ),
              child: ColorFiltered(
                colorFilter: ColorFilter.mode(
                  Colors.black.withValues(alpha: .26),
                  BlendMode.srcIn,
                ),
                child: artwork(shadow: true),
              ),
            ),
          ),
          artwork(),
        ],
      ),
    );
  }
}

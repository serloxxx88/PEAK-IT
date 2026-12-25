import 'package:flutter/material.dart';

/// Front or back view, cropped to make the selected area legible at 44 dp.
class MuscleBadge extends StatelessWidget {
  const MuscleBadge(this.muscle, {super.key});
  final String muscle;

  @override
  Widget build(BuildContext context) {
    final area = _Area.byTitle[muscle];
    return Container(
      height: 44,
      width: 44,
      decoration: const BoxDecoration(
        color: Color(0xff17181b),
        shape: BoxShape.circle,
      ),
      foregroundDecoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xff72747c), width: .8),
      ),
      clipBehavior: Clip.antiAlias,
      child: area == null
          ? const Icon(
              Icons.fitness_center_rounded,
              color: Colors.white60,
              size: 20,
            )
          : CustomPaint(painter: _Figure(area)),
    );
  }
}

enum _Area {
  chest('Грудь'),
  lats('Широчайшие мышцы спины', back: true),
  midBack('Средняя часть спины', back: true),
  traps('Трапеции', back: true),
  shoulders('Плечи'),
  biceps('Бицепс'),
  triceps('Трицепс', back: true),
  forearms('Предплечья и хват'),
  abs('Пресс и косые мышцы живота'),
  lumbar('Поясница', back: true),
  glutes('Ягодицы', back: true, below: true),
  abductors('Отводящие мышцы бедра', below: true),
  adductors('Приводящие мышцы бедра', below: true),
  quads('Квадрицепсы', below: true),
  hamstrings('Задняя поверхность бедра', back: true, below: true),
  calves('Голени', back: true, below: true),
  body('Всё тело');

  const _Area(this.title, {this.back = false, this.below = false});
  final String title;
  final bool back, below;
  static final byTitle = {for (final area in values) area.title: area};
}

class _Figure extends CustomPainter {
  const _Figure(this.area);
  final _Area area;
  @override
  void paint(Canvas canvas, Size size) {
    final all = area == _Area.body;
    final span = all
        ? 102.0
        : area.below
        ? 54.0
        : 56.0;
    canvas.save();
    canvas.scale(size.width / span);
    canvas.translate(
      span / 2,
      all
          ? 0
          : area.below
          ? (area == _Area.calves ? -48 : -34)
          : 1,
    );
    final fill = Paint();
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xff202126)
      ..strokeWidth = .65;
    void part(Path p, [_Area? muscle]) {
      fill.color = muscle == area || all && muscle != null
          ? const Color(0xffff3034)
          : const Color(0xff878a91);
      canvas.drawPath(p, fill);
      canvas.drawPath(p, edge);
    }

    part(
      Path()..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(-4.6, 1, 4.6, 13),
          const Radius.circular(4.5),
        ),
      ),
    );
    // The paths describe one half of the figure in a 100-unit coordinate space.
    for (final mirror in [1.0, -1.0]) {
      canvas.save();
      canvas.scale(mirror, 1);
      part(
        Path()
          ..moveTo(0, 12)
          ..lineTo(3.2, 11)
          ..lineTo(4, 15)
          ..lineTo(14, 19)
          ..lineTo(12, 30)
          ..lineTo(8, 40)
          ..lineTo(10, 48)
          ..lineTo(0, 54)
          ..close(),
      );
      part(
        Path()
          ..moveTo(10, 18)
          ..quadraticBezierTo(20, 16, 19, 26)
          ..lineTo(13, 25)
          ..close(),
        _Area.shoulders,
      );
      part(
        Path()
          ..moveTo(13, 24)
          ..quadraticBezierTo(19, 22, 20, 30)
          ..lineTo(20, 34)
          ..quadraticBezierTo(14, 36, 13, 24),
        area.back ? _Area.triceps : _Area.biceps,
      );
      part(
        Path()
          ..moveTo(16.5, 33)
          ..lineTo(20, 32)
          ..quadraticBezierTo(24, 36, 24.5, 44)
          ..lineTo(21.3, 45)
          ..quadraticBezierTo(16, 39, 16.5, 33),
        _Area.forearms,
      );
      part(
        Path()
          ..moveTo(21.3, 45)
          ..lineTo(24.5, 44)
          ..lineTo(27, 50)
          ..lineTo(24, 52)
          ..lineTo(21, 48)
          ..close(),
      );
      if (area.back) {
        part(
          Path()
            ..moveTo(0, 13)
            ..lineTo(3.5, 12)
            ..quadraticBezierTo(4, 16, 13, 18)
            ..lineTo(5, 22)
            ..lineTo(0, 30)
            ..close(),
          _Area.traps,
        );
        part(
          Path()
            ..moveTo(12, 19)
            ..lineTo(13, 26)
            ..lineTo(4, 31)
            ..lineTo(.3, 29)
            ..lineTo(5, 22)
            ..close(),
          _Area.midBack,
        );
        part(
          Path()
            ..moveTo(13, 26)
            ..quadraticBezierTo(13, 34, 8, 39)
            ..lineTo(2, 35)
            ..lineTo(1, 30)
            ..lineTo(4, 30)
            ..close(),
          _Area.lats,
        );
        part(
          Path()
            ..moveTo(.3, 29)
            ..lineTo(7, 39)
            ..lineTo(3, 46)
            ..lineTo(.3, 47)
            ..close(),
          _Area.lumbar,
        );
      } else {
        part(
          Path()
            ..moveTo(.4, 19)
            ..quadraticBezierTo(13, 16, 13, 24)
            ..quadraticBezierTo(11, 30, .4, 27)
            ..close(),
          _Area.chest,
        );
        part(
          Path()
            ..moveTo(6, 29)
            ..lineTo(12, 27)
            ..lineTo(8, 40)
            ..lineTo(5, 43)
            ..close(),
          _Area.abs,
        );
        for (final y in [28.0, 32.5, 37.0, 41.5]) {
          part(
            Path()..addRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(.3, y, 4.9, 4.3),
                const Radius.circular(1.3),
              ),
            ),
            _Area.abs,
          );
        }
      }
      part(
        Path()
          ..moveTo(0, 52)
          ..lineTo(9, 45)
          ..quadraticBezierTo(15, 54, 10, 71)
          ..lineTo(5, 71)
          ..lineTo(1, 59)
          ..close(),
      );
      part(
        Path()
          ..moveTo(1, 52)
          ..lineTo(6, 50)
          ..lineTo(5, 66)
          ..lineTo(1, 60)
          ..close(),
        _Area.adductors,
      );
      part(
        Path()
          ..moveTo(5, 49)
          ..lineTo(10, 47)
          ..quadraticBezierTo(14, 60, 9, 70)
          ..lineTo(5, 69)
          ..quadraticBezierTo(3, 60, 5, 49),
        area.back ? _Area.hamstrings : _Area.quads,
      );
      if (area.back) {
        part(
          Path()
            ..moveTo(.4, 46)
            ..quadraticBezierTo(11, 41, 11, 54)
            ..quadraticBezierTo(5, 58, .4, 54)
            ..close(),
          _Area.glutes,
        );
      } else {
        part(
          Path()
            ..moveTo(9, 45)
            ..quadraticBezierTo(14, 49, 11, 60)
            ..lineTo(8, 52)
            ..close(),
          _Area.abductors,
        );
      }
      part(
        Path()
          ..moveTo(5, 70)
          ..lineTo(10, 70)
          ..quadraticBezierTo(13, 80, 10, 91)
          ..lineTo(7, 92)
          ..lineTo(4, 79)
          ..close(),
      );
      part(
        Path()
          ..moveTo(6, 73)
          ..quadraticBezierTo(13, 71, 11, 84)
          ..lineTo(9, 88)
          ..lineTo(5, 83)
          ..quadraticBezierTo(3, 79, 6, 73),
        _Area.calves,
      );
      part(
        Path()
          ..moveTo(7, 91)
          ..lineTo(10, 91)
          ..lineTo(14, 97)
          ..lineTo(7, 97)
          ..close(),
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Figure old) => area != old.area;
}

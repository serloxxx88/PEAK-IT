import 'journal.dart';

/// Only used to initialise a newly created journal. Later changes use evidence().
class RegistrationLevel {
  const RegistrationLevel(
    this.weight,
    this.group, {
    required this.adult,
    this.heightCm,
  });

  final int weight;
  final int? heightCm;
  final String group;
  final bool adult;

  static int? parseWeight(String input) {
    final g = grams(input, false);
    return g != null && g > 0 && g <= 1000000 ? g : null;
  }

  static int? parseHeight(String input) {
    final cm = int.tryParse(input.trim(), radix: 10);
    return cm != null && cm > 0 && cm <= 300 ? cm : null;
  }

  Journal initialJournal() {
    require(
      weight > 0 &&
          weight <= 1000000 &&
          (heightCm == null || (heightCm! > 0 && heightCm! <= 300)) &&
          adult &&
          (group == 'M' || group == 'F'),
    );
    final at = nowMs();
    final day = civil(DateTime.fromMillisecondsSinceEpoch(at));
    return Journal()
      ..sportVersion = 3
      ..lastClock = at
      ..heightCm = heightCm
      ..body.add(Measure(day, 0, weight))
      ..periods.add(Period(day, at, category(weight), group, [day]));
  }
}

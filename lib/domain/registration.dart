import 'journal.dart';

/// Only used to initialise a newly created journal. Later changes use evidence().
class RegistrationLevel {
  const RegistrationLevel(this.weight, this.group, {required this.adult});

  final int weight;
  final String group;
  final bool adult;

  static int? parseWeight(String input) {
    final g = grams(input, false);
    return g != null && g > 0 && g <= 1000000 ? g : null;
  }

  Journal initialJournal() {
    require(
      weight > 0 &&
          weight <= 1000000 &&
          adult &&
          (group == 'M' || group == 'F'),
    );
    final at = nowMs();
    final day = civil(DateTime.fromMillisecondsSinceEpoch(at));
    return Journal()
      ..lastClock = at
      ..body.add(Measure(day, 0, weight))
      ..periods.add(Period(day, at, category(weight), group, [day]));
  }
}

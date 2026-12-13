import 'journal.dart';

enum Sex { male, female }

enum Activity {
  sedentary('Минимальная', 'Сидячий образ жизни', 1.2),
  light('Низкая', 'Лёгкие нагрузки 1–3 дня в неделю', 1.375),
  moderate('Средняя', 'Тренировки 3–5 дней в неделю', 1.55),
  high('Высокая', 'Интенсивные тренировки 6–7 дней в неделю', 1.725),
  veryHigh('Очень высокая', 'Тяжёлая физическая работа и тренировки', 1.9);

  const Activity(this.title, this.description, this.factor);
  final String title, description;
  final double factor;
}

typedef MaxEstimates = ({
  double brzycki,
  double epley,
  double lander,
  double mean,
});

/// The comparison uses the rounded Epley coefficient in the design.
/// Rating and diary statistics keep using estimate() from journal.dart.
MaxEstimates oneRepMax(double weight, int reps) {
  require(
    weight.isFinite && weight > 0 && reps >= 1 && reps <= 10,
    'Укажите вес и от 1 до 10 повторений',
  );
  if (reps == 1) {
    return (brzycki: weight, epley: weight, lander: weight, mean: weight);
  }
  final brzycki = weight / (1.0278 - .0278 * reps);
  final epley = weight * (1 + .033 * reps);
  final lander = 100 * weight / (101.3 - 2.67123 * reps);
  return (
    brzycki: brzycki,
    epley: epley,
    lander: lander,
    mean: (brzycki + epley + lander) / 3,
  );
}

String bodyFrame(double wrist, Sex sex) {
  final lower = sex == Sex.male ? 18 : 15;
  if (wrist < lower) return 'Астенический';
  if (wrist > lower + 2) return 'Гиперстенический';
  return 'Нормостенический';
}

Map<String, double> proportions(double wrist) {
  final chest = 6.5 * wrist;
  return {
    'Грудь': chest,
    'Бёдра': chest * .85,
    'Талия': chest * .7,
    'Бедро': chest * .53,
    'Шея': chest * .37,
    'Бицепс': chest * .36,
    'Голень': chest * .34,
    'Предплечье': chest * .29,
  };
}

/// Jackson–Pollock four-site equation. Skinfold thickness is in millimetres.
double bodyFat({
  required int age,
  required Sex sex,
  required double abdomen,
  required double triceps,
  required double thigh,
  required double suprailiac,
}) {
  final sum = abdomen + triceps + thigh + suprailiac;
  final percent = sex == Sex.male
      ? .29288 * sum - .0005 * sum * sum + .15845 * age - 5.76377
      : .29669 * sum - .00043 * sum * sum + .02963 * age + 1.4072;
  require(
    percent > 0 && percent < 100,
    'Для этих данных оценка недоступна. Проверьте возраст и замеры в миллиметрах.',
  );
  return percent;
}

({double cm, int stepsPerKm}) walkingStep(double height, Sex sex) {
  final cm = height * (sex == Sex.male ? .415 : .413);
  // Match the reference's approximate step count, rounded to the nearest ten.
  return (cm: cm, stepsPerKm: (10000 / cm).round() * 10);
}

({int low, int high}) pulseZone(int age, int resting) {
  final reserve = 220 - age - resting;
  require(
    reserve > 0,
    'Пульс в покое должен быть ниже расчётного максимума. Проверьте возраст и пульс.',
  );
  return (
    low: (resting + .60 * reserve).round(),
    high: (resting + .70 * reserve).round(),
  );
}

({double basal, double daily}) metabolism({
  required double kg,
  required double height,
  required int age,
  required Activity activity,
  required Sex sex,
}) {
  final basal = sex == Sex.male
      ? 66 + 13.7 * kg + 5 * height - 6.8 * age
      : 655 + 9.6 * kg + 1.8 * height - 4.7 * age;
  require(basal > 0, 'Проверьте массу тела, рост и возраст.');
  return (basal: basal, daily: basal * activity.factor);
}

double trainingCalories(double kg, double minutes, int pulse) {
  final result = .014 * kg * minutes * (.12 * pulse - 7);
  require(
    result > 0,
    'При таком пульсе формула не даёт положительного результата.',
  );
  return result;
}

Map<double, int> plates(double goal, double bar) {
  var side = ((goal - bar) * 1000 + 1e-7).floor() ~/ 2;
  final result = <double, int>{};
  for (final size in [25000, 20000, 15000, 10000, 5000, 2500, 1250, 500, 250]) {
    if (side >= size) {
      result[size / 1000] = side ~/ size;
      side %= size;
    }
  }
  return result;
}

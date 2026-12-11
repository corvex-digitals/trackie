/// One step of a routine: what, when (minutes since midnight) and for how
/// long.
class RoutineStep {
  const RoutineStep({
    required this.title,
    required this.startMinute,
    required this.durationMin,
    this.categoryId,
  });

  final String title;
  final int startMinute;
  final int durationMin;
  final String? categoryId;
}

/// A ready-made routine the user can copy and adjust.
class RoutineTemplate {
  const RoutineTemplate(this.id, this.nameEn, this.nameAm, this.steps);

  final String id;
  final String nameEn;
  final String nameAm;

  /// (English, Amharic, start, duration)
  final List<(String, String, int, int)> steps;

  String name({required bool amharic}) => amharic ? nameAm : nameEn;

  List<RoutineStep> stepsFor({required bool amharic}) => [
        for (final (en, am, start, duration) in steps)
          RoutineStep(
              title: amharic ? am : en,
              startMinute: start,
              durationMin: duration),
      ];
}

const kRoutineTemplates = <RoutineTemplate>[
  RoutineTemplate('morning', 'Morning routine', 'የጠዋት ልማድ', [
    ('Wake up and pray', 'መነሳትና ጸሎት', 6 * 60, 15),
    ('Exercise', 'የአካል ብቃት እንቅስቃሴ', 6 * 60 + 30, 30),
    ('Breakfast', 'ቁርስ', 7 * 60 + 15, 20),
    ('Plan the day', 'ቀኑን ማቀድ', 7 * 60 + 40, 10),
  ]),
  RoutineTemplate('study', 'Study block', 'የጥናት ጊዜ', [
    ('Study session', 'ጥናት', 9 * 60, 50),
    ('Break', 'እረፍት', 9 * 60 + 50, 10),
    ('Study session', 'ጥናት', 10 * 60, 50),
    ('Review notes', 'ማስታወሻ መከለስ', 11 * 60, 20),
  ]),
  RoutineTemplate('ramadan', 'Ramadan day', 'የረመዳን ቀን', [
    ('Suhoor', 'ሱሑር', 4 * 60 + 15, 30),
    ('Quran reading', 'ቁርኣን ንባብ', 5 * 60 + 30, 30),
    ('Iftar', 'ኢፍጣር', 18 * 60 + 30, 45),
    ('Tarawih', 'ተራዊሕ', 20 * 60, 60),
  ]),
  RoutineTemplate('evening', 'Evening wind-down', 'የምሽት ልማድ', [
    ('Dinner', 'እራት', 19 * 60, 40),
    ('Family time', 'ከቤተሰብ ጋር', 19 * 60 + 45, 45),
    ('Read', 'ንባብ', 21 * 60, 30),
    ('Sleep', 'መኝታ', 22 * 60, 15),
  ]),
];

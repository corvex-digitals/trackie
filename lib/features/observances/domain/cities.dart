/// A place for prayer times. Choosing a city avoids asking for the
/// location permission.
class PrayerCity {
  const PrayerCity(this.id, this.nameEn, this.nameAm, this.latitude, this.longitude);

  final String id;
  final String nameEn;
  final String nameAm;
  final double latitude;
  final double longitude;

  String name({required bool amharic}) => amharic ? nameAm : nameEn;
}

/// Major Ethiopian cities, regional capitals first by population.
const kPrayerCities = <PrayerCity>[
  PrayerCity('addis_ababa', 'Addis Ababa', 'አዲስ አበባ', 9.03, 38.74),
  PrayerCity('dire_dawa', 'Dire Dawa', 'ድሬ ዳዋ', 9.60, 41.85),
  PrayerCity('adama', 'Adama', 'አዳማ', 8.54, 39.27),
  PrayerCity('mekelle', 'Mekelle', 'መቀሌ', 13.50, 39.47),
  PrayerCity('gondar', 'Gondar', 'ጎንደር', 12.60, 37.47),
  PrayerCity('hawassa', 'Hawassa', 'ሀዋሳ', 7.06, 38.48),
  PrayerCity('bahir_dar', 'Bahir Dar', 'ባሕር ዳር', 11.59, 37.39),
  PrayerCity('dessie', 'Dessie', 'ደሴ', 11.13, 39.63),
  PrayerCity('jimma', 'Jimma', 'ጅማ', 7.67, 36.83),
  PrayerCity('jijiga', 'Jijiga', 'ጅጅጋ', 9.35, 42.80),
  PrayerCity('harar', 'Harar', 'ሐረር', 9.31, 42.12),
  PrayerCity('shashemene', 'Shashemene', 'ሻሸመኔ', 7.20, 38.60),
  PrayerCity('kombolcha', 'Kombolcha', 'ኮምቦልቻ', 11.08, 39.74),
  PrayerCity('nekemte', 'Nekemte', 'ነቀምት', 9.08, 36.55),
  PrayerCity('debre_markos', 'Debre Markos', 'ደብረ ማርቆስ', 10.33, 37.72),
  PrayerCity('arba_minch', 'Arba Minch', 'አርባ ምንጭ', 6.03, 37.55),
  PrayerCity('wolaita_sodo', 'Wolaita Sodo', 'ወላይታ ሶዶ', 6.86, 37.76),
  PrayerCity('semera', 'Semera', 'ሰመራ', 11.79, 41.01),
  PrayerCity('asosa', 'Asosa', 'አሶሳ', 10.07, 34.53),
  PrayerCity('gambela', 'Gambela', 'ጋምቤላ', 8.25, 34.59),
];

PrayerCity? prayerCityById(String? id) {
  for (final c in kPrayerCities) {
    if (c.id == id) return c;
  }
  return null;
}

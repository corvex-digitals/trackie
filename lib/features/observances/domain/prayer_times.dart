import 'dart:math' as math;

import '../../../core/utils/local_date.dart';

enum Prayer { fajr, sunrise, dhuhr, asr, maghrib, isha }

/// The five daily prayers (and sunrise) for one date and place, as UTC
/// instants.
///
/// Uses the Muslim World League angles (Fajr 18°, Isha 17°) and the Shafi'i
/// Asr (shadow equal to the object), the conventions most used in Ethiopia.
/// The sun's position is taken once at local noon, which is accurate to
/// about a minute at Ethiopian latitudes.
class PrayerTimes {
  PrayerTimes._(this.times);

  final Map<Prayer, DateTime> times;

  factory PrayerTimes.calculate(
    LocalDate date, {
    required double latitude,
    required double longitude,
  }) {
    // Julian date at local solar noon (the JDN itself is 12:00 UTC).
    final jd = date.julianDay - longitude / 360;
    final sun = _SunPosition(jd);
    final noon = _fixHour(12 - sun.equation - longitude / 15); // UTC hours
    final lat = _rad(latitude);
    final decl = sun.declination;

    double hourAngle(double angleBelowHorizon) {
      final cosH = (-math.sin(_rad(angleBelowHorizon)) -
              math.sin(lat) * math.sin(decl)) /
          (math.cos(lat) * math.cos(decl));
      return _deg(math.acos(cosH.clamp(-1.0, 1.0))) / 15;
    }

    double asrAngle() {
      final shadow = 1 + math.tan((lat - decl).abs());
      final altitude = math.atan(1 / shadow);
      final cosH = (math.sin(altitude) - math.sin(lat) * math.sin(decl)) /
          (math.cos(lat) * math.cos(decl));
      return _deg(math.acos(cosH.clamp(-1.0, 1.0))) / 15;
    }

    final midnight = DateTime.utc(date.year, date.month, date.day);
    DateTime at(double hours) =>
        midnight.add(Duration(seconds: (hours * 3600).round()));

    return PrayerTimes._({
      Prayer.fajr: at(noon - hourAngle(18)),
      Prayer.sunrise: at(noon - hourAngle(0.833)),
      Prayer.dhuhr: at(noon),
      Prayer.asr: at(noon + asrAngle()),
      Prayer.maghrib: at(noon + hourAngle(0.833)),
      Prayer.isha: at(noon + hourAngle(17)),
    });
  }

  static double _rad(double d) => d * math.pi / 180;
  static double _deg(double r) => r * 180 / math.pi;
  static double _fixHour(double h) => (h % 24 + 24) % 24;
}

/// Sun declination (radians) and equation of time (hours) at Julian date
/// [jd], from the U.S. Naval Observatory's approximate formulas.
class _SunPosition {
  _SunPosition(double jd) {
    final d = jd - 2451545.0;
    final g = _rad(_fixAngle(357.529 + 0.98560028 * d));
    final q = _fixAngle(280.459 + 0.98564736 * d);
    final l = _rad(_fixAngle(q + 1.915 * math.sin(g) + 0.020 * math.sin(2 * g)));
    final e = _rad(23.439 - 0.00000036 * d);
    final ra = _deg(math.atan2(math.cos(e) * math.sin(l), math.cos(l))) / 15;
    declination = math.asin(math.sin(e) * math.sin(l));
    var eq = q / 15 - ((ra % 24) + 24) % 24;
    // Keep the equation of time within ±12 hours.
    if (eq > 12) eq -= 24;
    if (eq < -12) eq += 24;
    equation = eq;
  }

  late final double declination;
  late final double equation;

  static double _rad(double d) => d * math.pi / 180;
  static double _deg(double r) => r * 180 / math.pi;
  static double _fixAngle(double a) => (a % 360 + 360) % 360;
}

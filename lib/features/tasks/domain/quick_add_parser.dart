import '../../../core/utils/ethiopian_calendar.dart';
import '../../../core/utils/ethiopian_time.dart';
import '../../../core/utils/local_date.dart';
import 'recurrence.dart';
import 'task_draft.dart' show Priority;

/// What a one-line task description means, e.g. "gym tomorrow 7am for 1h"
/// or "ነገ ጠዋት 3 ሰዓት ጂም".
class QuickAddResult {
  const QuickAddResult({
    required this.title,
    required this.date,
    required this.dateGiven,
    this.startMinute,
    this.durationMin,
    this.rule,
    this.priority = Priority.normal,
  });

  /// What is left once dates, times and the like are taken out.
  final String title;
  final LocalDate date;

  /// False when [date] is only the default (today, or tomorrow when the
  /// time has already passed).
  final bool dateGiven;

  /// Minutes since midnight; null when no time was written.
  final int? startMinute;
  final int? durationMin;
  final RecurrenceRule? rule;
  final Priority priority;

  bool get hasTitle => title.isNotEmpty;
}

/// Understands short task descriptions in English and Amharic, fully
/// offline (no AI service).
///
/// English: `today`, `tonight`, `tomorrow`, weekday names (`fri`, `next
/// monday`), `in 3 days`, `dec 25`, `7am`, `7:30pm`, `at 18:00`, `noon`,
/// `every day`, `every other day`, `every 3 days`, `weekdays`, `every mon and
/// wed`, `weekly`, `monthly`, `for 45 min`, `for 1.5h`, `!` / `urgent`.
///
/// Amharic: `ዛሬ`, `ነገ`, `ከነገ ወዲያ`, weekday names (`ሰኞ`, `በዓርብ`), Ethiopian
/// dates (`መስከረም 17`), times on the Ethiopian clock (`ጠዋት 3 ሰዓት`, `በ7
/// ሰዓት`, `ማታ 2:30 ሰዓት`, `3 ሰዓት ተኩል`), `በየቀኑ`, `በሥራ ቀናት`, `በየሳምንቱ`,
/// `በየወሩ`, `በየሰኞው`, `ለ30 ደቂቃ`, `ለ1 ሰዓት`, `አስቸኳይ`.
///
/// Times in Amharic follow the Ethiopian clock: "3 ሰዓት" is 9:00, and a
/// time without a part of the day is read in daylight (7:00–18:00).
class QuickAddParser {
  QuickAddParser({required this.today, required this.nowMinute});

  final LocalDate today;

  /// Minutes since midnight now; a time already past moves an undated task
  /// to tomorrow.
  final int nowMinute;

  static const _b = r'(?<![\p{L}\p{N}])'; // start of a word
  static const _e = r'(?![\p{L}\p{N}])'; // end of a word

  static RegExp _re(String pattern) =>
      RegExp(pattern, caseSensitive: false, unicode: true);

  // --------------------------------------------------------------- weekdays

  static const _enWeekdays = {
    'monday': 1, 'mon': 1, 'tuesday': 2, 'tues': 2, 'tue': 2, //
    'wednesday': 3, 'wed': 3, 'thursday': 4, 'thurs': 4, 'thu': 4,
    'friday': 5, 'fri': 5, 'saturday': 6, 'sat': 6, 'sunday': 7, 'sun': 7,
  };

  // Longest first, so ማክሰኞ is not read as ሰኞ.
  static const _amWeekdays = {
    'ማክሰኞ': 2, 'ሰኞ': 1, 'ረቡዕ': 3, 'ረቡእ': 3, 'ሐሙስ': 4, 'ሀሙስ': 4, //
    'ሃሙስ': 4, 'ዓርብ': 5, 'አርብ': 5, 'ቅዳሜ': 6, 'እሁድ': 7, 'እሑድ': 7,
  };

  static final _enDay = _alt(_enWeekdays.keys);
  static final _amDay = _alt(_amWeekdays.keys);

  static String _alt(Iterable<String> words) =>
      '(?:${(words.toList()..sort((a, b) => b.length.compareTo(a.length))).map(RegExp.escape).join('|')})';

  static int _weekday(String word) =>
      _enWeekdays[word.toLowerCase()] ?? _amWeekdays[word]!;

  // ------------------------------------------------------------ Amharic time

  static const _dayParts = [
    'ከሰዓት በኋላ', 'ከሰአት በኋላ', 'ከሰዓት', 'ከሰአት', 'ከጠዋቱ', 'ጠዋት', //
    'ረፋድ', 'ከቀኑ', 'ቀን',
  ];
  static const _nightParts = ['ከምሽቱ', 'ምሽት', 'ከማታው', 'ማታ', 'ከሌሊቱ', 'ሌሊት'];
  static final _part = _alt([..._dayParts, ..._nightParts]);
  static const _hourWord = '(?:ሰዓት|ሰአት)';

  static const _enMonths = {
    'january': 1, 'jan': 1, 'february': 2, 'feb': 2, 'march': 3, 'mar': 3, //
    'april': 4, 'apr': 4, 'may': 5, 'june': 6, 'jun': 6, 'july': 7,
    'jul': 7, 'august': 8, 'aug': 8, 'september': 9, 'sept': 9, 'sep': 9,
    'october': 10, 'oct': 10, 'november': 11, 'nov': 11, 'december': 12,
    'dec': 12,
  };

  QuickAddResult parse(String input) {
    var text = ' ${input.trim()} ';
    LocalDate? date;
    int? minute;
    int? duration;
    RecurrenceRule? rule;
    var priority = Priority.normal;

    /// Runs [pattern] once; on a match calls [apply] and blanks the text.
    bool take(String pattern, void Function(RegExpMatch m) apply) {
      final m = _re(pattern).firstMatch(text);
      if (m == null) return false;
      apply(m);
      text = text.replaceRange(m.start, m.end, ' ');
      return true;
    }

    // ---------------------------------------------------------- recurrence
    take('$_b(?:every\\s+other\\s+day)$_e',
        (_) => rule = RecurrenceRule(frequency: Frequency.daily, interval: 2));
    take('${_b}every\\s+(\\d+)\\s+days?$_e', (m) {
      final n = int.parse(m[1]!);
      if (n >= 1) rule = RecurrenceRule(frequency: Frequency.daily, interval: n);
    });
    take('$_b(?:every\\s*day|daily|everyday)$_e',
        (_) => rule = RecurrenceRule(frequency: Frequency.daily));
    take('$_b(?:every\\s+weekday|on\\s+weekdays|weekdays)$_e',
        (_) => rule = RecurrenceRule.weekdays());
    take('$_b(?:every\\s+weekend|weekends)$_e',
        (_) => rule = RecurrenceRule(
            frequency: Frequency.weekly, byWeekdays: const {6, 7}));
    take(
        '${_b}every\\s+($_enDay(?:\\s*(?:,|and|&)\\s*$_enDay)*)$_e',
        (m) => rule = RecurrenceRule(
              frequency: Frequency.weekly,
              byWeekdays: {
                for (final w in _re(_enDay).allMatches(m[1]!)) _weekday(w[0]!),
              },
            ));
    take('${_b}every\\s+(\\d+)\\s+weeks?$_e', (m) {
      final n = int.parse(m[1]!);
      if (n >= 1) rule = RecurrenceRule(frequency: Frequency.weekly, interval: n);
    });
    take('$_b(?:every\\s+week|weekly)$_e',
        (_) => rule = RecurrenceRule(frequency: Frequency.weekly));
    take('$_b(?:every\\s+month|monthly)$_e',
        (_) => rule = RecurrenceRule(frequency: Frequency.monthly));

    take('$_b(?:በየቀኑ|በየእለቱ|በየዕለቱ|ሁልጊዜ|ዘወትር)$_e',
        (_) => rule = RecurrenceRule(frequency: Frequency.daily));
    take('$_b(?:በ|የ)?(?:ሥራ|ስራ)\\s*ቀናት$_e',
        (_) => rule = RecurrenceRule.weekdays());
    take('$_bበየ\\s*($_amDay)(?:ው|ዉ)?$_e',
        (m) => rule = RecurrenceRule(
            frequency: Frequency.weekly, byWeekdays: {_weekday(m[1]!)}));
    take('$_bበየሳምንቱ$_e',
        (_) => rule = RecurrenceRule(frequency: Frequency.weekly));
    take('$_bበየወሩ$_e',
        (_) => rule = RecurrenceRule(frequency: Frequency.monthly));

    // ------------------------------------------------------------ duration
    take(
        '${_b}for\\s+(\\d+(?:\\.\\d+)?)\\s*(h|hr|hrs|hours?|m|mins?|minutes?)$_e',
        (m) {
      final n = double.parse(m[1]!);
      duration = (m[2]!.toLowerCase().startsWith('h') ? n * 60 : n).round();
    });
    take('${_b}for\\s+(?:an?\\s+)?hour$_e', (_) => duration = 60);
    take('${_b}for\\s+half\\s+an\\s+hour$_e', (_) => duration = 30);
    take('$_bለ\\s*(\\d+(?:\\.\\d+)?)\\s*(ደቂቃ|$_hourWord)$_e', (m) {
      final n = double.parse(m[1]!);
      duration = (m[2] == 'ደቂቃ' ? n : n * 60).round();
    });
    take('$_bለግማሽ\\s*$_hourWord$_e', (_) => duration = 30);

    // ------------------------------------------------- Amharic (Ethiopian) time
    int ethiopian(String hour, String? min, String? part, String? extra) {
      final h = int.parse(hour);
      var m = min == null ? 0 : int.parse(min);
      if (extra != null && extra.contains('ተኩል')) m = 30;
      if (extra != null && extra.contains('ሩብ')) m = 15;
      final daylight = part == null || !_nightParts.contains(part.trim());
      return EthiopianTime.hour24(h, daylight: daylight) * 60 + m;
    }

    const extra = r'(\s*(?:ተኩል|ከሩብ))?';
    final amTime = [
      // ጠዋት 3 ሰዓት · ከቀኑ በ7:30 ሰዓት · ማታ 2
      '$_b($_part)\\s*በ?\\s*(\\d{1,2})(?::(\\d{2}))?(?:\\s*$_hourWord)?$extra$_e',
      // 3 ሰዓት ጠዋት · በ3:30 ሰዓት ተኩል
      '$_bበ?\\s*(\\d{1,2})(?::(\\d{2}))?\\s*$_hourWord$extra(?:\\s*($_part))?$_e',
    ];
    if (!take(amTime[0], (m) {
      final h = int.parse(m[2]!);
      if (h >= 1 && h <= 12) minute = ethiopian(m[2]!, m[3], m[1], m[4]);
    })) {
      take(amTime[1], (m) {
        final h = int.parse(m[1]!);
        if (h >= 1 && h <= 12) minute = ethiopian(m[1]!, m[2], m[4], m[3]);
      });
    }

    // ------------------------------------------------------- English time
    if (minute == null) {
      take(
          '$_b(?:at\\s+)?(\\d{1,2})(?:[:.](\\d{2}))?\\s*(am|pm|a\\.m\\.|p\\.m\\.)(?![\\p{L}\\p{N}])',
          (m) {
        var h = int.parse(m[1]!);
        final min = m[2] == null ? 0 : int.parse(m[2]!);
        if (h < 1 || h > 12 || min > 59) return;
        final pm = m[3]!.toLowerCase().startsWith('p');
        h = h % 12 + (pm ? 12 : 0);
        minute = h * 60 + min;
      });
    }
    if (minute == null) {
      take('$_b(?:at\\s+)?(\\d{1,2}):(\\d{2})$_e', (m) {
        final h = int.parse(m[1]!);
        final min = int.parse(m[2]!);
        if (h < 24 && min < 60) minute = h * 60 + min;
      });
    }
    if (minute == null) {
      take('${_b}at\\s+(\\d{1,2})$_e', (m) {
        final h = int.parse(m[1]!);
        if (h > 23) return;
        // "at 3" means the afternoon; "at 8" the morning.
        minute = (h >= 1 && h <= 6 ? h + 12 : h) * 60;
      });
    }
    if (minute == null) {
      take('$_b(?:at\\s+)?(?:noon|midday)$_e', (_) => minute = 12 * 60);
      take('$_b(?:at\\s+)?midnight$_e', (_) => minute = 0);
    }

    // --------------------------------------------------------------- dates
    var tonight = false;
    take('${_b}day\\s+after\\s+tomorrow$_e', (_) => date = today.addDays(2));
    take('$_bከነገ\\s*ወዲያ$_e', (_) => date = today.addDays(2));
    take('$_b(?:tomorrow|tmrw|tmr)$_e', (_) => date ??= today.addDays(1));
    take('$_bነገ$_e', (_) => date ??= today.addDays(1));
    take('$_b(?:tonight|ዛሬ\\s*ማታ)$_e', (_) {
      date ??= today;
      tonight = true;
    });
    take('$_b(?:today|ዛሬ)$_e', (_) => date ??= today);
    take('${_b}in\\s+(\\d+)\\s+(days?|weeks?)$_e', (m) {
      final n = int.parse(m[1]!);
      date ??= today.addDays(m[2]!.toLowerCase().startsWith('w') ? n * 7 : n);
    });
    take('$_b(next\\s+|this\\s+|on\\s+)?($_enDay)$_e', (m) {
      date ??= _nextWeekday(_weekday(m[2]!),
          forceNextWeek: (m[1] ?? '').trim().toLowerCase() == 'next');
    });
    take('$_b(በሚቀጥለው\\s*|በዚህ\\s*|በ)?($_amDay)(?:ው|ዕለት)?$_e', (m) {
      date ??= _nextWeekday(_weekday(m[2]!),
          forceNextWeek: (m[1] ?? '').contains('ሚቀጥለው'));
    });
    // Ethiopian dates: "መስከረም 17", "Meskerem 17".
    final etMonths = _alt([...EthiopianDate.monthNamesAm, ...EthiopianDate.monthNamesEn]);
    take('$_b($etMonths)\\s*(\\d{1,2})$_e', (m) {
      date ??= _ethiopianDate(m[1]!, int.parse(m[2]!));
    });
    final enMonths = _alt(_enMonths.keys);
    if (!take('$_b($enMonths)\\.?\\s+(\\d{1,2})(?:st|nd|rd|th)?$_e',
        (m) => date ??= _gregorianDate(_enMonths[m[1]!.toLowerCase()]!, int.parse(m[2]!)))) {
      take('$_b(\\d{1,2})(?:st|nd|rd|th)?\\s+(?:of\\s+)?($enMonths)$_e',
          (m) => date ??= _gregorianDate(_enMonths[m[2]!.toLowerCase()]!, int.parse(m[1]!)));
    }

    // Parts of the day on their own.
    if (minute == null) {
      take('$_b(?:in\\s+the\\s+|this\\s+)?morning$_e', (_) => minute = 9 * 60);
      take('$_b(?:in\\s+the\\s+|this\\s+)?afternoon$_e', (_) => minute = 15 * 60);
      take('$_b(?:in\\s+the\\s+|this\\s+)?evening$_e', (_) => minute = 19 * 60);
    }
    if (minute == null && tonight) minute = 20 * 60;

    // ------------------------------------------------------------ priority
    take(r'(?:^|\s)!(?:high|h)?(?=\s|$)', (_) => priority = Priority.high);
    take(r'(?:^|\s)!low(?=\s|$)', (_) => priority = Priority.low);
    take('$_b(?:urgent|important|asap|አስቸኳይ|አስፈላጊ)$_e',
        (_) => priority = Priority.high);

    // --------------------------------------------------------------- title
    var title = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    // Connectors left behind ("call mom at", "ስብሰባ ላይ").
    final dangling = _re(r'(?:^|\s)(?:at|on|in|for|by|from|to|and|every|በ|ላይ|ለ)$');
    final leading = _re(r'^(?:at|on|in|for|by|from|and|every|በ|ለ)(?:\s|$)');
    var changed = true;
    while (changed) {
      final before = title;
      title = title.replaceFirst(dangling, '').replaceFirst(leading, '').trim();
      title = title.replaceAll(RegExp(r'^[,;:.\-–·]+|[,;:\-–·]+$'), '').trim();
      changed = title != before;
    }

    final dateGiven = date != null;
    var day = date ?? today;
    // An undated time that has already passed means tomorrow.
    if (!dateGiven && minute != null && minute! <= nowMinute) {
      day = today.addDays(1);
    }
    return QuickAddResult(
      title: title,
      date: day,
      dateGiven: dateGiven,
      startMinute: minute,
      durationMin: duration,
      rule: rule,
      priority: priority,
    );
  }

  /// The coming [weekday]: today itself counts, except for "next monday"
  /// said on a Monday, which means a week later.
  LocalDate _nextWeekday(int weekday, {bool forceNextWeek = false}) {
    var diff = (weekday - today.weekday) % 7;
    if (forceNextWeek && diff == 0) diff = 7;
    return today.addDays(diff);
  }

  /// [month]/[day] this year, or next year once it has passed.
  LocalDate? _gregorianDate(int month, int day) {
    for (final year in [today.year, today.year + 1]) {
      try {
        final d = LocalDate(year, month, day);
        if (!d.isBefore(today)) return d;
      } on ArgumentError {
        return null;
      }
    }
    return null;
  }

  LocalDate? _ethiopianDate(String monthName, int day) {
    var month = EthiopianDate.monthNamesAm.indexOf(monthName);
    if (month < 0) {
      month = EthiopianDate.monthNamesEn
          .indexWhere((n) => n.toLowerCase() == monthName.toLowerCase());
    }
    if (month < 0) return null;
    final thisYear = EthiopianDate.fromGregorian(today).year;
    for (final year in [thisYear, thisYear + 1]) {
      if (day < 1 || day > EthiopianDate.daysInMonth(year, month + 1)) continue;
      final d = EthiopianDate(year, month + 1, day).toGregorian();
      if (!d.isBefore(today)) return d;
    }
    return null;
  }
}

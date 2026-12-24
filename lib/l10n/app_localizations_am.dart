// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Amharic (`am`).
class AppLocalizationsAm extends AppLocalizations {
  AppLocalizationsAm([String locale = 'am']) : super(locale);

  @override
  String get appTitle => 'Trackie';

  @override
  String get tabToday => 'ዛሬ';

  @override
  String get tabCalendar => 'የቀን መቁጠሪያ';

  @override
  String get tabInsights => 'ግንዛቤዎች';

  @override
  String get tabSettings => 'ቅንብሮች';

  @override
  String get newTask => 'አዲስ ተግባር';

  @override
  String get editTask => 'ተግባር አስተካክል';

  @override
  String get fieldTitle => 'ርዕስ';

  @override
  String get fieldDate => 'ቀን';

  @override
  String get fieldTime => 'ሰዓት';

  @override
  String get fieldDuration => 'የቆይታ ጊዜ';

  @override
  String get fieldNotes => 'ማስታወሻ';

  @override
  String get fieldPriority => 'ቅድሚያ';

  @override
  String get fieldRepeat => 'ድግግሞሽ';

  @override
  String get fieldReminders => 'ማሳሰቢያዎች';

  @override
  String get priorityLow => 'ዝቅተኛ';

  @override
  String get priorityNormal => 'መደበኛ';

  @override
  String get priorityHigh => 'ከፍተኛ';

  @override
  String get repeatNone => 'አይደገምም';

  @override
  String get repeatDaily => 'በየቀኑ';

  @override
  String get repeatWeekdays => 'የሥራ ቀናት (ሰኞ–ዓርብ)';

  @override
  String get repeatWeekly => 'በየሳምንቱ';

  @override
  String get repeatMonthly => 'በየወሩ';

  @override
  String get reminderAtStart => 'ሲጀምር';

  @override
  String reminderBefore(int minutes) {
    return 'ከ$minutes ደቂቃ በፊት';
  }

  @override
  String durationMinutes(int minutes) {
    return '$minutes ደቂቃ';
  }

  @override
  String get save => 'አስቀምጥ';

  @override
  String get cancel => 'ተው';

  @override
  String get delete => 'ሰርዝ';

  @override
  String get undo => 'መልስ';

  @override
  String get titleRequired => 'ርዕስ ያስገቡ';

  @override
  String get applyToWhich => 'ለየትኞቹ ይተገበር?';

  @override
  String get onlyThisOne => 'ይህን ብቻ';

  @override
  String get wholeSeries => 'ሁሉንም ተደጋጋሚዎች';

  @override
  String get actionDone => 'ተከናውኗል';

  @override
  String get actionSkip => 'ዝለል';

  @override
  String get statusDone => 'ተከናውኗል';

  @override
  String get statusSkipped => 'ተዘሏል';

  @override
  String get statusMissed => 'ያመለጠ';

  @override
  String get markedDone => 'ተከናውኗል ተብሎ ተመዝግቧል';

  @override
  String get markedSkipped => 'ተዘሏል';

  @override
  String get emptyTodayTitle => 'ዛሬ የታቀደ ነገር የለም';

  @override
  String get emptyTodayBody => 'ተግባር ያክሉ፤ Trackie በሰዓቱ ያስታውስዎታል።';

  @override
  String get nextUp => 'ቀጣይ';

  @override
  String get settingLanguage => 'ቋንቋ';

  @override
  String get settingCalendar => 'የቀን አቆጣጠር';

  @override
  String get calendarGregorian => 'ግሪጎሪያን';

  @override
  String get calendarEthiopian => 'ኢትዮጵያዊ';

  @override
  String get enableNotifications => 'ማሳሰቢያዎችን ፍቀድ';

  @override
  String get enableNotificationsBody =>
      'Trackie በእያንዳንዱ ተግባር ትክክለኛ ሰዓት እንዲያሳውቅዎ ፈቃድ ያስፈልገዋል።';

  @override
  String get statusPending => 'የታቀደ';

  @override
  String get actionSnooze => 'አራዝም';

  @override
  String snoozeMinutes(int minutes) {
    return '$minutes ደቂቃ';
  }

  @override
  String snoozedFor(int minutes) {
    return 'ማሳሰቢያው ለ$minutes ደቂቃ ተራዝሟል';
  }

  @override
  String get actionReschedule => 'ጊዜ ቀይር';

  @override
  String get actionEdit => 'አስተካክል';

  @override
  String get actionReset => 'እንዳልተከናወነ ምልክት አድርግ';

  @override
  String rescheduled(String time) {
    return 'ወደ $time ተዛውሯል';
  }

  @override
  String get projectedNote =>
      'ይህ የተደጋጋሚው የወደፊት ክፍል ነው። ለመቀየር ሙሉውን ተደጋጋሚ ያስተካክሉ።';

  @override
  String get editSeries => 'ተደጋጋሚውን አስተካክል';

  @override
  String timeRange(String start, String end) {
    return '$start – $end';
  }

  @override
  String get fieldCategory => 'ምድብ';

  @override
  String get categoryNone => 'ምድብ የለም';

  @override
  String get viewWeek => 'ሳምንት';

  @override
  String get viewMonth => 'ወር';

  @override
  String get previous => 'ቀዳሚ';

  @override
  String get next => 'ቀጣይ';

  @override
  String get goToToday => 'ዛሬ';

  @override
  String get noTasks => 'ምንም ተግባር የለም';

  @override
  String moreCount(int count) {
    return '+$count ተጨማሪ';
  }

  @override
  String get categoriesTitle => 'ምድቦች';

  @override
  String get newCategory => 'አዲስ ምድብ';

  @override
  String get editCategory => 'ምድብ አስተካክል';

  @override
  String get fieldName => 'ስም';

  @override
  String get fieldColor => 'ቀለም';

  @override
  String get fieldIcon => 'ምልክት';

  @override
  String get nameRequired => 'ስም ያስገቡ';

  @override
  String get noCategories => 'እስካሁን ምድብ የለም። ለመጨመር + ይንኩ።';

  @override
  String deleteCategoryTitle(String name) {
    return '\"$name\" ይሰረዝ?';
  }

  @override
  String get deleteCategoryBody => 'ተግባሮቹ ያለ ምድብ ይቀመጣሉ።';

  @override
  String get sectionReminders => 'ማሳሰቢያዎች';

  @override
  String get sectionPeople => 'ሰዎች እና ቡድኖች';

  @override
  String get sectionPlanning => 'ተግባራት እና እቅድ';

  @override
  String get sectionAppearance => 'ገጽታ እና ክልል';

  @override
  String get sectionData => 'መረጃ እና ግላዊነት';

  @override
  String get permNotificationsTitle => 'ማሳወቂያዎች';

  @override
  String get permNotificationsBody => 'ማሳሰቢያዎችን ለማሳየት ያስፈልጋል።';

  @override
  String get permExactTitle => 'ማንቂያዎች እና ማሳሰቢያዎች';

  @override
  String get permExactBody => 'ማሳሰቢያዎች በትክክለኛው ደቂቃ እንዲደርሱ ያደርጋል።';

  @override
  String get permBatteryTitle => 'ባትሪ፦ ያልተገደበ';

  @override
  String get permBatteryBody =>
      'አንዳንድ ስልኮች ባትሪ ለመቆጠብ ማሳሰቢያዎችን ያቆማሉ። በዝርዝሩ ውስጥ Trackieን \"ያልተገደበ\" ያድርጉት።';

  @override
  String get autostartTitle => 'በራስ መጀመር';

  @override
  String autostartBody(String maker) {
    return 'በ$maker ስልኮች ላይ፣ የመተግበሪያ ቅንብሮችን ከፍተው Trackie በራሱ እንዲጀምር እና ከበስተጀርባ እንዲሠራ ይፍቀዱ።';
  }

  @override
  String get permAllow => 'ፍቀድ';

  @override
  String get permOpenSettings => 'ቅንብሮችን ክፈት';

  @override
  String get permGranted => 'ተፈቅዷል';

  @override
  String get settingDefaultReminder => 'ነባሪ ማሳሰቢያ';

  @override
  String get settingTheme => 'ገጽታ';

  @override
  String get themeSystem => 'የስልኩ';

  @override
  String get themeLight => 'ብሩህ';

  @override
  String get themeDark => 'ጨለማ';

  @override
  String get deleteAllData => 'ሁሉንም መረጃ ሰርዝ';

  @override
  String get deleteAllDataBody =>
      'ሁሉንም ተግባሮች፣ ታሪካቸውን እና ቅንብሮችዎን ከዚህ ስልክ ያስወግዳል። ይህ ሊመለስ አይችልም።';

  @override
  String get deleteEverything => 'ሁሉንም ሰርዝ';

  @override
  String get onboardingWelcomeTitle => 'ቀንዎን ያቅዱ። በሰዓቱ ይታወሱ።';

  @override
  String get onboardingWelcomeBody =>
      'ቋንቋዎን እና የቀን አቆጣጠርዎን ይምረጡ። በኋላ በቅንብሮች ውስጥ መቀየር ይችላሉ።';

  @override
  String get onboardingRemindersTitle => 'ማሳሰቢያዎችን አስተማማኝ ያድርጉ';

  @override
  String get onboardingRemindersBody =>
      'Trackie መተግበሪያው ቢዘጋም እንዲደርስ እያንዳንዱን ማሳሰቢያ ለስልክዎ ይሰጣል። ምንም እንዳያመልጥ እነዚህን ይፍቀዱ።';

  @override
  String get continueButton => 'ቀጥል';

  @override
  String get getStarted => 'ጀምር';

  @override
  String get back => 'ተመለስ';

  @override
  String semanticsOccurrence(String title, String time, String status) {
    return '$title፣ $time፣ $status';
  }

  @override
  String get settingQuietHours => 'የጸጥታ ሰዓታት';

  @override
  String get quietHoursOff => 'ጠፍቷል። ማስታወሻዎች በማንኛውም ሰዓት ሊጮሁ ይችላሉ።';

  @override
  String quietHoursOn(String start, String end) {
    return 'ከ$start እስከ $end ማስታወሻ የለም። ከፍተኛ ቅድሚያ ያላቸው ተግባራት አሁንም ያሳውቃሉ።';
  }

  @override
  String get quietHoursFrom => 'ከ';

  @override
  String get quietHoursUntil => 'እስከ';

  @override
  String get priorityHighLabel => 'ከፍተኛ ቅድሚያ';

  @override
  String get insightsWeek => '7 ቀናት';

  @override
  String get insightsMonth => '30 ቀናት';

  @override
  String get insightsCompletion => 'የማጠናቀቅ መጠን';

  @override
  String insightsCounts(int done, int skipped, int missed) {
    return '$done ተጠናቋል · $skipped ታልፏል · $missed አምልጧል';
  }

  @override
  String get insightsCompletionHint => 'የታለፉ ተግባራት በእርስዎ ላይ አይቆጠሩም።';

  @override
  String get insightsStreak => 'ተከታታይ ቀናት';

  @override
  String insightsDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ቀናት',
      one: '1 ቀን',
    );
    return '$_temp0';
  }

  @override
  String insightsBestStreak(String days) {
    return 'ምርጥ፦ $days';
  }

  @override
  String get insightsStreakHint => 'ተግባራት የተጠናቀቁበትና ምንም ያላመለጠበት ተከታታይ ቀናት።';

  @override
  String get insightsLast7Days => 'ያለፉት 7 ቀናት';

  @override
  String insightsDaySummary(String day, int done, int total) {
    return '$day፦ ከ$total $done ተጠናቋል';
  }

  @override
  String get insightsTimeByCategory => 'በተጠናቀቁ ተግባራት ላይ የዋለ ጊዜ';

  @override
  String get insightsNoCategory => 'ምድብ የለም';

  @override
  String insightsDuration(int hours, int minutes) {
    return '$hours ሰ $minutes ደ';
  }

  @override
  String get insightsMostMissed => 'በብዛት ያመለጡ';

  @override
  String insightsMissedTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ጊዜ አምልጧል',
      one: 'አንድ ጊዜ አምልጧል',
    );
    return '$_temp0';
  }

  @override
  String get insightsEmpty =>
      'እስካሁን የተመዘገበ ነገር የለም። ተግባራትን እንደተጠናቀቁ ወይም እንደታለፉ ምልክት ያድርጉ፤ እድገትዎ እዚህ ይታያል።';

  @override
  String durationHours(int hours) {
    return '$hours ሰ';
  }

  @override
  String get tomorrow => 'ነገ';

  @override
  String get yesterday => 'ትናንት';

  @override
  String freeTime(String duration) {
    return '$duration ነጻ ጊዜ';
  }

  @override
  String get nowLabel => 'አሁን';

  @override
  String tasksDoneOf(int done, int total) {
    return 'ከ$total $done ተጠናቋል';
  }

  @override
  String startsIn(String duration) {
    return 'በ$duration ውስጥ ይጀምራል';
  }

  @override
  String get inProgress => 'በሂደት ላይ';

  @override
  String get allDay => 'ቀኑን ሙሉ';

  @override
  String get titleHint => 'ምን ማድረግ አለብዎት?';

  @override
  String get notesHint => 'ማስታወሻ ያክሉ';

  @override
  String get sectionWhen => 'መቼ';

  @override
  String get openDay => 'ቀኑን ክፈት';

  @override
  String get emptyDayBody => 'ለዚህ ቀን የታቀደ ነገር የለም።';

  @override
  String get planDay => 'ቀንዎን ያቅዱ';

  @override
  String get insightsBestLabel => 'ምርጥ ተከታታይ ቀናት';

  @override
  String get ethiopianHour => 'ሰዓት';

  @override
  String get ethiopianMinute => 'ደቂቃ';

  @override
  String get settingClock => 'የሰዓት አቆጣጠር';

  @override
  String get clockStandard => 'መደበኛ';

  @override
  String get clockEthiopian => 'ኢትዮጵያዊ';

  @override
  String repeatEveryNDays(int count) {
    return 'በየ$count ቀኑ';
  }

  @override
  String repeatEveryNWeeks(int count) {
    return 'በየ$count ሳምንቱ';
  }

  @override
  String repeatEveryNMonths(int count) {
    return 'በየ$count ወሩ';
  }

  @override
  String repeatOnDays(String days) {
    return 'በየ$days';
  }

  @override
  String get quickAddTitle => 'ፈጣን መጨመሪያ';

  @override
  String get quickAddHint => 'ነገ ጠዋት 3 ሰዓት ጂም';

  @override
  String get quickAddHelp =>
      'ተግባሩን ከጊዜው ጋር በአማርኛ ወይም በእንግሊዝኛ ይጻፉ፦ “ጸሎት በየቀኑ ጠዋት 12 ሰዓት”፣ “call mom friday 6pm”።';

  @override
  String get quickAddMoreOptions => 'ተጨማሪ አማራጮች';

  @override
  String get quickAddAdd => 'ጨምር';

  @override
  String quickAddAdded(String title) {
    return '“$title” ተጨምሯል';
  }

  @override
  String quickAddNoTime(String time) {
    return 'ጊዜ አልተገለጸም፦ $time';
  }

  @override
  String get obsEnkutatash => 'እንቁጣጣሽ (አዲስ ዓመት)';

  @override
  String get obsMeskel => 'መስቀል';

  @override
  String get obsGenna => 'ገና';

  @override
  String get obsTimket => 'ጥምቀት';

  @override
  String get obsAdwa => 'የዓድዋ ድል በዓል';

  @override
  String get obsLabour => 'የሠራተኞች ቀን';

  @override
  String get obsPatriots => 'የአርበኞች ቀን';

  @override
  String get obsDerg => 'ግንቦት 20';

  @override
  String get obsSiklet => 'ስቅለት';

  @override
  String get obsFasika => 'ፋሲካ';

  @override
  String get obsEidFitr => 'ዒድ አል ፈጥር';

  @override
  String get obsEidAdha => 'ዒድ አል አድሐ (አረፋ)';

  @override
  String get obsMawlid => 'መውሊድ';

  @override
  String get obsHosanna => 'ሆሳዕና';

  @override
  String get obsDebreZeit => 'ደብረ ዘይት';

  @override
  String get obsErget => 'ዕርገት';

  @override
  String get obsPeraklitos => 'ጰራቅሊጦስ';

  @override
  String get obsBuhe => 'ቡሄ';

  @override
  String get obsFilsetaFeast => 'ፍልሰታ';

  @override
  String get obsNenewe => 'ጾመ ነነዌ';

  @override
  String get obsAbiyTsom => 'ዐቢይ ጾም';

  @override
  String get obsHawaryat => 'ጾመ ሐዋርያት';

  @override
  String get obsFilseta => 'ጾመ ፍልሰታ';

  @override
  String get obsNebiyat => 'ጾመ ነቢያት';

  @override
  String get obsGahad => 'ገሀድ';

  @override
  String get obsWedFri => 'የጾም ቀን (ጾመ ድኅነት)';

  @override
  String get obsRamadan => 'ረመዳን';

  @override
  String get obsHijriNewYear => 'የሂጅራ አዲስ ዓመት';

  @override
  String get obsAshura => 'ዓሹራ';

  @override
  String get obsArafah => 'የዐረፋ ቀን';

  @override
  String obsDayNumber(String name, int day) {
    return '$name · ቀን $day';
  }

  @override
  String obsApproximate(String name) {
    return '$name (ግምታዊ)';
  }

  @override
  String get prayerFajr => 'ፈጅር';

  @override
  String get prayerSunrise => 'ፀሐይ መውጫ';

  @override
  String get prayerDhuhr => 'ዙህር';

  @override
  String get prayerAsr => 'ዐስር';

  @override
  String get prayerMaghrib => 'መግሪብ';

  @override
  String get prayerIsha => 'ዒሻ';

  @override
  String get sectionCalendarLayers => 'የቀን መቁጠሪያ ንብርብሮች';

  @override
  String get layerHolidays => 'ብሔራዊ በዓላት';

  @override
  String get layerHolidaysBody => 'ብሔራዊ፣ የኦርቶዶክስ እና የሙስሊም በዓላት';

  @override
  String get layerOrthodox => 'የኦርቶዶክስ አጽዋማትና በዓላት';

  @override
  String get layerOrthodoxBody => 'ረቡዕና ዓርብ፣ ዐቢይ ጾም፣ ፍልሰታ እና የቤተ ክርስቲያን በዓላት';

  @override
  String get layerIslamic => 'የእስልምና ቀን መቁጠሪያ';

  @override
  String get layerIslamicBody =>
      'ረመዳን፣ ዒዶች እና ሌሎች ቀናት። ቀኖቹ በጨረቃ መታየት አንድ ቀን ሊለያዩ ይችላሉ።';

  @override
  String get layerPrayer => 'የሶላት ሰዓቶች';

  @override
  String layerPrayerBody(String city) {
    return 'ለ$city በስልኩ የተሰላ';
  }

  @override
  String get prayerCityTitle => 'ለሶላት ሰዓቶች ከተማ';

  @override
  String get routinesTitle => 'ልማዶች';

  @override
  String get routinesBody => 'በአንድ ጊዜ ወደ ቀንዎ የሚጨመሩ የተግባራት ስብስቦች';

  @override
  String get routinesEmpty =>
      'እስካሁን ልማድ የለም። ከታች ካሉት ናሙናዎች ይጀምሩ ወይም የራስዎን ይፍጠሩ።';

  @override
  String get routineTemplates => 'ናሙናዎች';

  @override
  String get routineUseTemplate => 'ተጠቀም';

  @override
  String get routineNew => 'አዲስ ልማድ';

  @override
  String get routineEdit => 'ልማዱን አስተካክል';

  @override
  String get routineNameHint => 'የልማዱ ስም';

  @override
  String get routineSteps => 'ደረጃዎች';

  @override
  String get routineAddStep => 'ደረጃ ጨምር';

  @override
  String get routineStepHint => 'ምን ይደረግ';

  @override
  String routineStepsCount(int count) {
    return '$count ደረጃዎች';
  }

  @override
  String get routineApply => 'ወደ ቀን መቁጠሪያ ጨምር';

  @override
  String get routineStartDate => 'የሚጀምረው';

  @override
  String get routineOnce => 'አንድ ጊዜ ብቻ';

  @override
  String routineApplied(int count) {
    return '$count ተግባራት ተጨምረዋል';
  }

  @override
  String get routineDeleteConfirm =>
      'ይህን ልማድ ይሰርዙ? አስቀድመው የተጨመሩ ተግባራት በቀን መቁጠሪያዎ ላይ ይቆያሉ።';

  @override
  String get routineNeedsStep => 'ቢያንስ አንድ ደረጃ ይጨምሩ';

  @override
  String get routineNameRequired => 'ስም ያስገቡ';

  @override
  String get backupCreate => 'ወደ ፋይል ምትኬ ያስቀምጡ';

  @override
  String get backupCreateBody =>
      'በይለፍ ቃል የተጠበቀ። በGoogle Drive፣ በቴሌግራም ወይም በሚሞሪ ካርድ ያስቀምጡት።';

  @override
  String get backupRestore => 'ከምትኬ መልስ';

  @override
  String get backupRestoreBody => 'በዚህ ስልክ ላይ ያለውን ሁሉ ይተካል';

  @override
  String get backupPassword => 'የይለፍ ቃል';

  @override
  String get backupPasswordRepeat => 'የይለፍ ቃሉን ይድገሙ';

  @override
  String get backupPasswordShort => 'ቢያንስ 6 ፊደላት ይጠቀሙ';

  @override
  String get backupPasswordMismatch => 'የይለፍ ቃሎቹ አይመሳሰሉም';

  @override
  String get backupPasswordWarning =>
      'ያለዚህ የይለፍ ቃል ምትኬውን ማንም ሊከፍተው አይችልም። ይጻፉት።';

  @override
  String get backupContinue => 'ቀጥል';

  @override
  String get backupWorking => 'በሂደት ላይ…';

  @override
  String get backupShareSubject => 'የTrackie ምትኬ';

  @override
  String backupRestoreConfirm(String date, int count) {
    return 'የ$date ምትኬ፣ $count ተግባራት። በዚህ ስልክ ያለውን ሁሉ በዚህ ይተኩ?';
  }

  @override
  String get backupReplace => 'ተካ';

  @override
  String get backupRestored => 'ምትኬው ተመልሷል';

  @override
  String get backupErrorNotBackup => 'ይህ ፋይል የTrackie ምትኬ አይደለም';

  @override
  String get backupErrorPassword => 'የተሳሳተ የይለፍ ቃል፣ ወይም ፋይሉ ተበላሽቷል';

  @override
  String get backupErrorTooNew =>
      'ይህ ምትኬ በአዲስ የTrackie ስሪት የተሰራ ነው። መጀመሪያ መተግበሪያውን ያዘምኑ።';

  @override
  String get caregiverTitle => 'ተንከባካቢዎች';

  @override
  String get caregiverBody => 'አስፈላጊ ተግባር ሲያመልጥዎ ቤተሰብ በቴሌግራም ይነገራቸዋል';

  @override
  String get caregiverExplain =>
      'ተግባርን “ለተንከባካቢዎቼ ንገር” ብለው ምልክት ያድርጉ፤ ካመለጠ፣ እዚህ የሚጨምሯቸው ሰዎች የቴሌግራም መልእክት ይደርሳቸዋል። Trackie ሳይሆን ቴሌግራም ብቻ ያስፈልጋቸዋል።';

  @override
  String get caregiverUnavailable =>
      'የተንከባካቢ ማሳወቂያዎች የTrackie ሪሌይ አገልጋይ ያስፈልጋቸዋል፤ ይህ ስሪት አልተዋቀረለትም።';

  @override
  String get caregiverYourName => 'በመልእክቶቹ ላይ የሚታየው ስምዎ';

  @override
  String get caregiverAdd => 'ተንከባካቢ ጨምር';

  @override
  String get caregiverNameHint => 'ስማቸው፣ ለምሳሌ አበበ';

  @override
  String get caregiverWaiting => 'ሊንኩን እስኪከፍቱ በመጠበቅ ላይ';

  @override
  String get caregiverConnected => 'በቴሌግራም ተገናኝቷል';

  @override
  String get caregiverSendLink => 'ሊንክ ላክ';

  @override
  String get caregiverRemove => 'አስወግድ';

  @override
  String caregiverInvite(String name, String link) {
    return 'ሰላም $name፣ ዕለታዊ ተግባሮቼን በTrackie እከታተላለሁ። ይህን ሊንክ በቴሌግራም ይክፈቱ፤ አስፈላጊ ተግባር ካመለጠኝ መልእክት ይደርስዎታል፦ $link';
  }

  @override
  String get caregiverOffline => 'ከሪሌዩ ጋር መገናኘት አልተቻለም። የኢንተርኔት ግንኙነትዎን ያረጋግጡ።';

  @override
  String get caregiverTaskToggle => 'ይህ ካመለጠኝ ለተንከባካቢዎቼ ንገር';

  @override
  String caregiverTaskToggleBody(String names) {
    return 'ለ$names የቴሌግራም መልእክት';
  }

  @override
  String get tabTeam => 'ቡድን';

  @override
  String get teamTitle => 'ቡድን';

  @override
  String get teamBody => 'ለሰራተኞች ተግባር ይመድቡ፣ ሲጨርሱ ይወቁ';

  @override
  String get teamExplain =>
      'ኃላፊው ተግባር ይመድባል። እያንዳንዱ ሰው ተግባሩን በስልኩ ላይ ከማስታወሻ ጋር ያገኛል። ሲያጠናቅቅ አጭር ሪፖርት ይልካል፤ ኃላፊውም ያጸድቀዋል።';

  @override
  String get teamUnavailable =>
      'የቡድን ሁኔታ የTrackie ሰርቨር ያስፈልገዋል፤ ይህ ስሪት ሰርቨር አልተዋቀረለትም።';

  @override
  String get teamCreate => 'ቡድን ፍጠር';

  @override
  String get teamCreateBody => 'እርስዎ ባለቤት ይሆናሉ፣ ሰራተኞችን በኮድ ይጋብዛሉ።';

  @override
  String get teamJoin => 'ቡድን ተቀላቀል';

  @override
  String get teamJoinBody => 'ከኃላፊዎ የተሰጠዎትን የግብዣ ኮድ ያስገቡ።';

  @override
  String get teamName => 'የቡድን ስም';

  @override
  String get teamYourName => 'ስምዎ (ለቡድኑ የሚታይ)';

  @override
  String get teamCode => 'የግብዣ ኮድ';

  @override
  String get teamOffline => 'ሰርቨሩን ማግኘት አልተቻለም። ግንኙነትዎን ፈትሸው እንደገና ይሞክሩ።';

  @override
  String get teamBadCode => 'ኮዱ አልሰራም። ከኃላፊዎ አዲስ ኮድ ይጠይቁ።';

  @override
  String get teamShareInvite => 'አጋራ';

  @override
  String get teamNewCode => 'አዲስ ኮድ';

  @override
  String teamInviteMessage(String team, String code) {
    return 'በTrackie $teamን ይቀላቀሉ። በመተግበሪያው ቅንብሮች → ቡድን → ቡድን ተቀላቀል ውስጥ ይህን ኮድ ያስገቡ፦ $code';
  }

  @override
  String get teamMembers => 'አባላት';

  @override
  String get teamManager => 'ኃላፊ';

  @override
  String get teamMember => 'አባል';

  @override
  String get teamRemove => 'አስወግድ';

  @override
  String teamRemoveConfirm(String name) {
    return '$nameን ከቡድኑ ላስወግድ? ያልተጠናቀቁ ተግባሮቻቸው ይሰረዛሉ።';
  }

  @override
  String get teamNoMembers => 'እስካሁን ማንም አልተቀላቀለም። የግብዣ ኮዱን ለሰራተኞችዎ ያጋሩ።';

  @override
  String get teamAssign => 'ተግባር መድብ';

  @override
  String get teamAssignTo => 'ለማን';

  @override
  String get teamSend => 'ላክ';

  @override
  String teamSent(String name) {
    return 'ለ$name ተልኳል';
  }

  @override
  String get teamWhat => 'ምን መሰራት አለበት?';

  @override
  String get teamAnyTime => 'በማንኛውም ሰዓት';

  @override
  String get teamOpen => 'ያልተጠናቀቁ';

  @override
  String get teamFinished => 'የተጠናቀቁ';

  @override
  String get teamStatusAssigned => 'የሚሰራ';

  @override
  String get teamStatusDone => 'ተጠናቋል';

  @override
  String get teamStatusDeclined => 'አልተቀበሉም';

  @override
  String get teamStatusCancelled => 'ተሰርዟል';

  @override
  String get teamOverdue => 'ጊዜው አልፏል';

  @override
  String get teamMyTasks => 'የእኔ ተግባሮች';

  @override
  String get teamMarkDone => 'ተጠናቋል በል';

  @override
  String get teamDecline => 'አልቀበልም';

  @override
  String get teamReopen => 'እንደገና ክፈት';

  @override
  String get teamCancelTask => 'ተግባሩን ሰርዝ';

  @override
  String get teamNoteHint => 'ለኃላፊዎ ማስታወሻ (አማራጭ)';

  @override
  String get teamEmptyManager =>
      'እስካሁን ተግባር የለም። ለአንድ ሰው ስራ ለመስጠት «ተግባር መድብ»ን ይንኩ።';

  @override
  String get teamEmptyMember => 'አሁን የተመደበልዎ ተግባር የለም።';

  @override
  String get teamEmptyFinished => 'እስካሁን የተጠናቀቀ የለም።';

  @override
  String get teamTelegram => 'ፈጣን መልእክት በቴሌግራም';

  @override
  String get teamTelegramBody => 'ተግባር ሲመደብ ወይም ሲጠናቀቅ ወዲያውኑ የቴሌግራም መልእክት ያግኙ።';

  @override
  String get teamTelegramLinked => 'ቴሌግራም ተገናኝቷል';

  @override
  String get teamLeave => 'ከቡድኑ ውጣ';

  @override
  String get teamDelete => 'ቡድኑን ሰርዝ';

  @override
  String teamLeaveConfirm(String team) {
    return 'ከ$team ልውጣ? በስልክዎ ላይ ያሉ ተግባሮች ይቀራሉ።';
  }

  @override
  String teamDeleteConfirm(String team) {
    return '$teamን ለሁሉም ልሰርዝ? አባላት በስልካቸው ያሉትን ተግባሮች ይዘው ይቀራሉ።';
  }

  @override
  String get teamTaskPill => 'የቡድን ተግባር';

  @override
  String get teamWaitingToSend => 'ለመላክ በመጠባበቅ ላይ';

  @override
  String teamTo(String name) {
    return 'ለ$name';
  }

  @override
  String teamFrom(String name) {
    return 'ከ$name';
  }

  @override
  String teamProgress(int done, int total) {
    return 'ከ$total $done ተጠናቀዋል';
  }

  @override
  String get teamSignInTitle => 'በኢሜይልዎ ይግቡ';

  @override
  String get teamSignInBody =>
      'ቡድኖች ከኢሜይልዎ ጋር ይያያዛሉ፤ ስልክ ቢቀይሩም ተግባሮችዎና ሪከርድዎ ይከተሉዎታል። ባለ 6 አሃዝ ኮድ በኢሜይል እንልክልዎታለን፤ የይለፍ ቃል አያስፈልግም።';

  @override
  String get teamEmail => 'ኢሜይል';

  @override
  String get teamSendCode => 'ኮድ ላክ';

  @override
  String teamCodeSent(String email) {
    return 'ወደ $email ኮድ ልከናል። ለ10 ደቂቃ ያገለግላል።';
  }

  @override
  String get teamLoginCode => 'ባለ 6 አሃዝ ኮድ';

  @override
  String get teamVerify => 'ግባ';

  @override
  String get teamResend => 'አዲስ ኮድ ላክ';

  @override
  String get teamChangeEmail => 'ሌላ ኢሜይል ተጠቀም';

  @override
  String get teamBadEmail => 'ይህ ትክክለኛ የኢሜይል አድራሻ አይመስልም።';

  @override
  String get teamWrongCode => 'ኮዱ ትክክል አይደለም። ኢሜይሉን አይተው እንደገና ይሞክሩ።';

  @override
  String get teamCodeExpired => 'ኮዱ ጊዜው አልፏል። አዲስ ኮድ ይላኩ።';

  @override
  String get teamTooManyCodes => 'በጣም ብዙ ኮዶች ተልከዋል። ከአንድ ሰዓት በኋላ ይሞክሩ።';

  @override
  String teamSignedInAs(String email) {
    return 'በ$email ገብተዋል';
  }

  @override
  String get teamSignOut => 'ውጣ';

  @override
  String teamSignOutConfirm(String email) {
    return 'ከ$email በዚህ ስልክ ልውጣ? ተግባሮችዎ እዚህ ይቀራሉ፤ የቡድን ዝማኔዎችን ለማግኘት እንደገና ይግቡ።';
  }

  @override
  String get teamDeleteAccount => 'መለያ ሰርዝ';

  @override
  String teamDeleteAccountConfirm(String email) {
    return 'የ$email መለያ ይሰረዝ? ከቡድንዎ ይወጣሉ፣ ሪከርድዎም ይጠፋል። የቡድኑ ባለቤት ከሆኑ፣ ሌላ የገባ አስተዳዳሪ ካለ ባለቤትነቱ ይተላለፋል፤ ከሌለ ግን ቡድኑ ለሁሉም ይዘጋል። ይህ ሊመለስ አይችልም።';
  }

  @override
  String get teamPerformance => 'አፈጻጸም';

  @override
  String get teamMyRecord => 'የእኔ ሪከርድ';

  @override
  String get teamPeriodWeek => '7 ቀናት';

  @override
  String get teamPeriodMonth => '30 ቀናት';

  @override
  String get teamPeriodYear => '12 ወራት';

  @override
  String get teamStatDone => 'የተጠናቀቁ';

  @override
  String get teamStatOnTime => 'በሰዓቱ';

  @override
  String get teamStatCompletion => 'ማጠናቀቂያ';

  @override
  String get teamStatOverdue => 'ያለፈባቸው';

  @override
  String get teamStatDeclined => 'ያልተቀበሉ';

  @override
  String get teamStatUpcoming => 'የሚመጡ';

  @override
  String get teamNoRecord => 'በዚህ ጊዜ ውስጥ የደረሰ ተግባር የለም።';

  @override
  String get privacyPolicy => 'የግላዊነት ፖሊሲ';

  @override
  String get privacyPolicyBody => 'ከስልክዎ ምን እንደሚወጣና እንዴት እንደሚሰረዝ';

  @override
  String get teamPrivacyNotice =>
      'ኢሜይልዎ፣ የቡድን ስምዎና የተመደቡልዎ ተግባሮች በTrackie ሰርቨር ላይ ይቀመጣሉ፤ ኃላፊዎም የተግባር ሪከርድዎን ማየት ይችላሉ።';

  @override
  String get caregiverPrivacyNotice =>
      'የተንከባካቢዎች ስም እንዲሁም ያመለጠ ተግባር ርዕስና ሰዓት በTrackie ሰርቨርና በቴሌግራም በኩል ይላካሉ።';

  @override
  String get teamStatusInProgress => 'በሂደት ላይ';

  @override
  String get teamStatusSubmitted => 'ማረጋገጫ በመጠበቅ ላይ';

  @override
  String get teamStatusApproved => 'ጸድቋል';

  @override
  String get teamStatusReturned => 'ተመልሷል';

  @override
  String get teamNeedsReport => 'ሪፖርት ያስፈልጋል';

  @override
  String get teamSubmit => 'ሪፖርት ላክ';

  @override
  String get teamReport => 'ሪፖርት';

  @override
  String get teamReportHint => 'ምን ሰሩ? ሊታወቅ የሚገባ ነገር አለ?';

  @override
  String get teamApprove => 'አጽድቅ';

  @override
  String get teamApproveHint => 'አስተያየት (አማራጭ)';

  @override
  String get teamSendBack => 'መልስ';

  @override
  String get teamSendBackHint => 'ምን መስተካከል አለበት?';

  @override
  String get teamToReview => 'የሚገመገሙ';

  @override
  String get teamWithdraw => 'መልሰው ይውሰዱ';

  @override
  String get teamUndoDecline => 'በድጋሚ ተቀበል';

  @override
  String get teamChecklist => 'የስራ ዝርዝር';

  @override
  String get teamChecklistHint => 'ደረጃዎች፣ በየመስመሩ አንድ (አማራጭ)';

  @override
  String get teamPhotos => 'ፎቶዎች';

  @override
  String get teamAddPhoto => 'ፎቶ አክል';

  @override
  String get teamCamera => 'ካሜራ';

  @override
  String get teamGallery => 'ጋለሪ';

  @override
  String get teamPhotoFailed => 'ፎቶውን መላክ አልተቻለም። ግንኙነትዎን አረጋግጠው እንደገና ይሞክሩ።';

  @override
  String get teamPhotoNeedsServer => 'ፎቶዎች ከአገልጋዩ ጋር ግንኙነት ያስፈልጋቸዋል።';

  @override
  String get teamRoleOwner => 'ባለቤት';

  @override
  String get teamRoleAdmin => 'አስተዳዳሪ';

  @override
  String get teamInvited => 'ተጋብዟል';

  @override
  String get teamStatInReview => 'በግምገማ ላይ';

  @override
  String get teamConsole => 'የድር መቆጣጠሪያ';

  @override
  String get teamConsoleBody =>
      'ሰዎችን በኢሜይል ያክሉ፣ ሚናዎችንና ክፍሎችን ይወስኑ፣ ስራን በተግባር ማከማቻ ያቅዱ፣ የኦዲት መዝገቡን ይመልከቱ።';

  @override
  String teamChecklistProgress(int done, int total) {
    return '$done/$total ደረጃዎች';
  }

  @override
  String teamReturnedBy(String name) {
    return '$name መልሰውታል';
  }

  @override
  String teamApprovedBy(String name) {
    return '$name አጽድቀውታል';
  }

  @override
  String teamSentMany(int count) {
    return 'ለ$count ሰዎች ተልኳል';
  }

  @override
  String get teamNotAllowed => 'ይህን በዚህ ቡድን ማድረግ አይችሉም።';

  @override
  String get teamChanged => 'ይህ ተግባር በመሃል ተቀይሯል። ለማደስ ወደ ታች ይጎትቱ።';

  @override
  String get plansTitle => 'ግቦች እና ልዩ ቀናት';

  @override
  String get plansSummaryTitle => 'ሳምንታዊ፣ ወርሃዊ እና ልዩ ቀናት';

  @override
  String get plansSummaryBody =>
      'የሳምንትና የወር ግቦችን ይከታተሉ፤ ልደቶችንና መታሰቢያዎችን እንዳይረሱ ያስቀምጡ።';

  @override
  String get plansTabWeek => 'ሳምንት';

  @override
  String get plansTabMonth => 'ወር';

  @override
  String get plansTabSpecialDays => 'ልዩ ቀናት';

  @override
  String get goalsWeekTitle => 'የዚህ ሳምንት';

  @override
  String get goalsMonthTitle => 'የዚህ ወር';

  @override
  String get goalsAddHint => 'ሊያሳኩት የሚፈልጉትን ያክሉ…';

  @override
  String get goalsAdd => 'ግብ ያክሉ';

  @override
  String get goalsEdit => 'ግብ ያስተካክሉ';

  @override
  String get goalsTitleLabel => 'ግብ';

  @override
  String get goalsEmptyWeekTitle => 'ለዚህ ሳምንት ግብ የለም';

  @override
  String get goalsEmptyWeekBody => 'በዚህ ሳምንት ሊያሳኩዋቸው የሚፈልጉትን ዋና ዋና ነገሮች ይመዝግቡ።';

  @override
  String get goalsEmptyMonthTitle => 'ለዚህ ወር ግብ የለም';

  @override
  String get goalsEmptyMonthBody => 'ከዕለታዊ ተግባራት ተለይተው ትላልቅ ወርሃዊ ግቦችን ያስቀምጡ።';

  @override
  String goalsProgress(int done, int total) {
    return 'ከ$total $done ተሳክቷል';
  }

  @override
  String get goalsOpenSection => 'የሚሳኩ';

  @override
  String get goalsDoneSection => 'የተሳኩ';

  @override
  String get specialDayNew => 'ልዩ ቀን ያክሉ';

  @override
  String get specialDayEdit => 'ልዩ ቀን ያስተካክሉ';

  @override
  String get specialDayTitleLabel => 'ርዕስ (ምሳሌ፦ የእናቴ ልደት)';

  @override
  String get specialDayKindBirthday => 'ልደት';

  @override
  String get specialDayKindAnniversary => 'መታሰቢያ';

  @override
  String get specialDayKindOther => 'ሌላ';

  @override
  String get specialDayDate => 'ቀን';

  @override
  String get specialDayMonth => 'ወር';

  @override
  String get specialDayDay => 'ቀን';

  @override
  String get specialDayYearOptional => 'ዓመት (አማራጭ፣ ዕድሜ/ዓመታት ለማሳየት)';

  @override
  String get specialDayRemindLabel => 'አስታውሰኝ';

  @override
  String get specialDayRemindOnDay => 'በዕለቱ';

  @override
  String specialDayRemindBefore(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'ከ$days ቀናት በፊት',
      one: 'ከ1 ቀን በፊት',
    );
    return '$_temp0';
  }

  @override
  String get specialDayRemindTime => 'የማስታወሻ ሰዓት';

  @override
  String get specialDayEmptyTitle => 'ልዩ ቀን የለም';

  @override
  String get specialDayEmptyBody =>
      'ልደቶችን፣ መታሰቢያዎችን እና ዓመታዊ ቀናትን እንዳይረሱ ያስቀምጡ።';

  @override
  String get specialDayToday => 'ዛሬ!';

  @override
  String get specialDayTomorrow => 'ነገ';

  @override
  String specialDayInDays(int days) {
    return 'በ$days ቀናት ውስጥ';
  }

  @override
  String specialDayTurns(int years) {
    return '$yearsኛ ዓመት ልደት';
  }

  @override
  String specialDayAnniversaryYear(int years) {
    return '$yearsኛ ዓመት መታሰቢያ';
  }

  @override
  String specialDayOtherYear(int years) {
    return '$yearsኛ ዓመት';
  }

  @override
  String get recapTitle => 'የወሩ ስኬቶች';

  @override
  String get recapMonthlyLabel => 'የወሩ ማጠቃለያ';

  @override
  String recapCardTitle(String month) {
    return 'የ$month ስኬቶች';
  }

  @override
  String recapEndOfMonthTitle(String month) {
    return 'የ$month ማጠቃለያ ዝግጁ ነው!';
  }

  @override
  String recapCardSummary(int done, int streak) {
    return '$done ተግባራት · ምርጥ ተከታታይ $streak ቀናት';
  }

  @override
  String get recapCardEmpty => 'የወሩን የስኬት ካርድ ይመልከቱ እና ያጋሩ።';

  @override
  String get recapShareShort => 'አጋራ';

  @override
  String get recapShare => 'ለStory አጋራ';

  @override
  String get recapDownload => 'PNG አውርድ';

  @override
  String get recapSaved => 'ምስሉ ተቀምጧል';

  @override
  String get recapShareCaption => 'የወሩ ስኬቶቼ በTrackie።';

  @override
  String recapTasksDone(int count) {
    return '$count ተግባራት ተጠናቀዋል';
  }

  @override
  String recapActiveDays(int days) {
    return '$days ንቁ ቀናት';
  }

  @override
  String get recapFocusTime => 'የትኩረት ጊዜ';

  @override
  String get recapMonthlyGoals => 'ወርሃዊ ግቦች';

  @override
  String get recapTopCategory => 'ዋና ምድብ';

  @override
  String get recapBadgeStrong => 'ጠንካራ አፈጻጸም';

  @override
  String get recapBadgeStreak => '7 ቀን ተከታታይ';

  @override
  String get recapBadgeGoals => 'ግቦች ተሳክተዋል';

  @override
  String get recapBadgeFocus => 'ጥልቅ ትኩረት';

  @override
  String get recapBadgeConsistent => 'ቀጣይነት';

  @override
  String get recapFooterTitle => 'በTrackie የተዘጋጀ';

  @override
  String get recapFooterSubtitle => 'ዕለታዊ ተግባራት · ግቦች · ማሳሰቢያዎች';

  @override
  String get settingDualCalendar => 'ሁለቱንም የቀን መቁጠሪያዎች አሳይ';

  @override
  String get settingDualCalendarBody =>
      'በቀን መቁጠሪያ ውስጥ የኢትዮጵያና የግሪጎሪያን ቀናትን በአንድ ላይ አሳይ።';
}

// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Trackie';

  @override
  String get tabToday => 'Today';

  @override
  String get tabCalendar => 'Calendar';

  @override
  String get tabInsights => 'Insights';

  @override
  String get tabSettings => 'Settings';

  @override
  String get newTask => 'New task';

  @override
  String get editTask => 'Edit task';

  @override
  String get fieldTitle => 'Title';

  @override
  String get fieldDate => 'Date';

  @override
  String get fieldTime => 'Time';

  @override
  String get fieldDuration => 'Duration';

  @override
  String get fieldNotes => 'Notes';

  @override
  String get fieldPriority => 'Priority';

  @override
  String get fieldRepeat => 'Repeat';

  @override
  String get fieldReminders => 'Reminders';

  @override
  String get priorityLow => 'Low';

  @override
  String get priorityNormal => 'Normal';

  @override
  String get priorityHigh => 'High';

  @override
  String get repeatNone => 'Does not repeat';

  @override
  String get repeatDaily => 'Every day';

  @override
  String get repeatWeekdays => 'Weekdays (Mon–Fri)';

  @override
  String get repeatWeekly => 'Every week';

  @override
  String get repeatMonthly => 'Every month';

  @override
  String get reminderAtStart => 'At start';

  @override
  String reminderBefore(int minutes) {
    return '$minutes min before';
  }

  @override
  String durationMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get save => 'Save';

  @override
  String get cancel => 'Cancel';

  @override
  String get delete => 'Delete';

  @override
  String get undo => 'Undo';

  @override
  String get titleRequired => 'Enter a title';

  @override
  String get applyToWhich => 'Apply to which events?';

  @override
  String get onlyThisOne => 'Only this one';

  @override
  String get wholeSeries => 'All events in the series';

  @override
  String get actionDone => 'Done';

  @override
  String get actionSkip => 'Skip';

  @override
  String get statusDone => 'Done';

  @override
  String get statusSkipped => 'Skipped';

  @override
  String get statusMissed => 'Missed';

  @override
  String get markedDone => 'Marked done';

  @override
  String get markedSkipped => 'Skipped';

  @override
  String get emptyTodayTitle => 'Nothing planned today';

  @override
  String get emptyTodayBody =>
      'Add a task and Trackie will remind you on time.';

  @override
  String get nextUp => 'Next up';

  @override
  String get settingLanguage => 'Language';

  @override
  String get settingCalendar => 'Calendar';

  @override
  String get calendarGregorian => 'Gregorian';

  @override
  String get calendarEthiopian => 'Ethiopian';

  @override
  String get enableNotifications => 'Allow reminders';

  @override
  String get enableNotificationsBody =>
      'Trackie needs permission to alert you at the exact time of each task.';

  @override
  String get statusPending => 'Planned';

  @override
  String get actionSnooze => 'Snooze';

  @override
  String snoozeMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String snoozedFor(int minutes) {
    return 'Reminder snoozed for $minutes min';
  }

  @override
  String get actionReschedule => 'Reschedule';

  @override
  String get actionEdit => 'Edit';

  @override
  String get actionReset => 'Mark as not done';

  @override
  String rescheduled(String time) {
    return 'Moved to $time';
  }

  @override
  String get projectedNote =>
      'This is a future repeat of the series. Edit the series to change it.';

  @override
  String get editSeries => 'Edit series';

  @override
  String timeRange(String start, String end) {
    return '$start – $end';
  }

  @override
  String get fieldCategory => 'Category';

  @override
  String get categoryNone => 'No category';

  @override
  String get viewWeek => 'Week';

  @override
  String get viewMonth => 'Month';

  @override
  String get previous => 'Previous';

  @override
  String get next => 'Next';

  @override
  String get goToToday => 'Today';

  @override
  String get noTasks => 'No tasks';

  @override
  String moreCount(int count) {
    return '+$count more';
  }

  @override
  String get categoriesTitle => 'Categories';

  @override
  String get newCategory => 'New category';

  @override
  String get editCategory => 'Edit category';

  @override
  String get fieldName => 'Name';

  @override
  String get fieldColor => 'Colour';

  @override
  String get fieldIcon => 'Icon';

  @override
  String get nameRequired => 'Enter a name';

  @override
  String get noCategories => 'No categories yet. Tap + to add one.';

  @override
  String deleteCategoryTitle(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String get deleteCategoryBody => 'Its tasks will be kept without a category.';

  @override
  String get sectionReminders => 'Reminders';

  @override
  String get sectionPeople => 'People & teams';

  @override
  String get sectionPlanning => 'Tasks & planning';

  @override
  String get sectionAppearance => 'Appearance & region';

  @override
  String get sectionData => 'Data & privacy';

  @override
  String get permNotificationsTitle => 'Notifications';

  @override
  String get permNotificationsBody => 'Needed to show reminders.';

  @override
  String get permExactTitle => 'Alarms & reminders';

  @override
  String get permExactBody => 'Lets reminders arrive on the exact minute.';

  @override
  String get permBatteryTitle => 'Battery: unrestricted';

  @override
  String get permBatteryBody =>
      'Some phones stop reminders to save battery. In the list, set Trackie to \"Unrestricted\" or \"Don\'t optimise\".';

  @override
  String get autostartTitle => 'Auto-start';

  @override
  String autostartBody(String maker) {
    return 'On $maker phones, also open the app settings and allow Trackie to auto-start and run in the background.';
  }

  @override
  String get permAllow => 'Allow';

  @override
  String get permOpenSettings => 'Open settings';

  @override
  String get permGranted => 'Allowed';

  @override
  String get settingDefaultReminder => 'Default reminder';

  @override
  String get settingTheme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get deleteAllData => 'Delete all data';

  @override
  String get deleteAllDataBody =>
      'Removes every task, its history and your settings from this phone. This can\'t be undone.';

  @override
  String get deleteEverything => 'Delete everything';

  @override
  String get onboardingWelcomeTitle => 'Plan your day. Get reminded on time.';

  @override
  String get onboardingWelcomeBody =>
      'Choose your language and calendar. You can change them later in Settings.';

  @override
  String get onboardingRemindersTitle => 'Make reminders reliable';

  @override
  String get onboardingRemindersBody =>
      'Trackie hands each reminder to your phone so it fires even when the app is closed. Allow these so nothing is missed.';

  @override
  String get continueButton => 'Continue';

  @override
  String get getStarted => 'Get started';

  @override
  String get back => 'Back';

  @override
  String semanticsOccurrence(String title, String time, String status) {
    return '$title, $time, $status';
  }

  @override
  String get settingQuietHours => 'Quiet hours';

  @override
  String get quietHoursOff => 'Off. Reminders can sound at any time.';

  @override
  String quietHoursOn(String start, String end) {
    return 'No reminders from $start to $end. High-priority tasks still alert.';
  }

  @override
  String get quietHoursFrom => 'From';

  @override
  String get quietHoursUntil => 'Until';

  @override
  String get priorityHighLabel => 'High priority';

  @override
  String get insightsWeek => '7 days';

  @override
  String get insightsMonth => '30 days';

  @override
  String get insightsCompletion => 'Completion rate';

  @override
  String insightsCounts(int done, int skipped, int missed) {
    return '$done done · $skipped skipped · $missed missed';
  }

  @override
  String get insightsCompletionHint =>
      'Skipped tasks don\'t count against you.';

  @override
  String get insightsStreak => 'Streak';

  @override
  String insightsDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String insightsBestStreak(String days) {
    return 'Best: $days';
  }

  @override
  String get insightsStreakHint =>
      'Days in a row with tasks done and none missed.';

  @override
  String get insightsLast7Days => 'Last 7 days';

  @override
  String insightsDaySummary(String day, int done, int total) {
    return '$day: $done of $total done';
  }

  @override
  String get insightsTimeByCategory => 'Time on completed tasks';

  @override
  String get insightsNoCategory => 'No category';

  @override
  String insightsDuration(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String get insightsMostMissed => 'Most missed';

  @override
  String insightsMissedTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Missed $count times',
      one: 'Missed once',
    );
    return '$_temp0';
  }

  @override
  String get insightsEmpty =>
      'Nothing tracked yet. Mark tasks done or skipped and your progress shows up here.';

  @override
  String durationHours(int hours) {
    return '$hours h';
  }

  @override
  String get tomorrow => 'Tomorrow';

  @override
  String get yesterday => 'Yesterday';

  @override
  String freeTime(String duration) {
    return '$duration free';
  }

  @override
  String get nowLabel => 'Now';

  @override
  String tasksDoneOf(int done, int total) {
    return '$done of $total done';
  }

  @override
  String startsIn(String duration) {
    return 'Starts in $duration';
  }

  @override
  String get inProgress => 'In progress';

  @override
  String get allDay => 'All day';

  @override
  String get titleHint => 'What do you need to do?';

  @override
  String get notesHint => 'Add notes';

  @override
  String get sectionWhen => 'When';

  @override
  String get openDay => 'Open day';

  @override
  String get emptyDayBody => 'Nothing planned for this day.';

  @override
  String get planDay => 'Plan your day';

  @override
  String get insightsBestLabel => 'Best streak';

  @override
  String get ethiopianHour => 'Hour';

  @override
  String get ethiopianMinute => 'Minute';

  @override
  String get settingClock => 'Clock';

  @override
  String get clockStandard => 'Standard';

  @override
  String get clockEthiopian => 'Ethiopian';

  @override
  String repeatEveryNDays(int count) {
    return 'Every $count days';
  }

  @override
  String repeatEveryNWeeks(int count) {
    return 'Every $count weeks';
  }

  @override
  String repeatEveryNMonths(int count) {
    return 'Every $count months';
  }

  @override
  String repeatOnDays(String days) {
    return 'Every $days';
  }

  @override
  String get quickAddTitle => 'Quick add';

  @override
  String get quickAddHint => 'Gym tomorrow 7pm for 1h';

  @override
  String get quickAddHelp =>
      'Write the task with when it happens, in English or Amharic: “call mom friday 6pm”, “ጸሎት በየቀኑ ጠዋት 12 ሰዓት”.';

  @override
  String get quickAddMoreOptions => 'More options';

  @override
  String get quickAddAdd => 'Add';

  @override
  String quickAddAdded(String title) {
    return 'Added “$title”';
  }

  @override
  String quickAddNoTime(String time) {
    return 'No time given: $time';
  }

  @override
  String get obsEnkutatash => 'Enkutatash (New Year)';

  @override
  String get obsMeskel => 'Meskel';

  @override
  String get obsGenna => 'Genna (Christmas)';

  @override
  String get obsTimket => 'Timket (Epiphany)';

  @override
  String get obsAdwa => 'Adwa Victory Day';

  @override
  String get obsLabour => 'Labour Day';

  @override
  String get obsPatriots => 'Patriots\' Victory Day';

  @override
  String get obsDerg => 'Downfall of the Derg';

  @override
  String get obsSiklet => 'Siklet (Good Friday)';

  @override
  String get obsFasika => 'Fasika (Easter)';

  @override
  String get obsEidFitr => 'Eid al-Fitr';

  @override
  String get obsEidAdha => 'Eid al-Adha (Arefa)';

  @override
  String get obsMawlid => 'Mawlid';

  @override
  String get obsHosanna => 'Hosanna';

  @override
  String get obsDebreZeit => 'Debre Zeit';

  @override
  String get obsErget => 'Erget (Ascension)';

  @override
  String get obsPeraklitos => 'Peraklitos (Pentecost)';

  @override
  String get obsBuhe => 'Buhe';

  @override
  String get obsFilsetaFeast => 'Filseta (Assumption)';

  @override
  String get obsNenewe => 'Fast of Nineveh';

  @override
  String get obsAbiyTsom => 'Abiy Tsom (Lent)';

  @override
  String get obsHawaryat => 'Fast of the Apostles';

  @override
  String get obsFilseta => 'Filseta fast';

  @override
  String get obsNebiyat => 'Advent fast (Tsome Nebiyat)';

  @override
  String get obsGahad => 'Gahad (Timket eve)';

  @override
  String get obsWedFri => 'Fasting day';

  @override
  String get obsRamadan => 'Ramadan';

  @override
  String get obsHijriNewYear => 'Islamic New Year';

  @override
  String get obsAshura => 'Ashura';

  @override
  String get obsArafah => 'Day of Arafah';

  @override
  String obsDayNumber(String name, int day) {
    return '$name · day $day';
  }

  @override
  String obsApproximate(String name) {
    return '$name (approx.)';
  }

  @override
  String get prayerFajr => 'Fajr';

  @override
  String get prayerSunrise => 'Sunrise';

  @override
  String get prayerDhuhr => 'Dhuhr';

  @override
  String get prayerAsr => 'Asr';

  @override
  String get prayerMaghrib => 'Maghrib';

  @override
  String get prayerIsha => 'Isha';

  @override
  String get sectionCalendarLayers => 'Calendar layers';

  @override
  String get layerHolidays => 'Public holidays';

  @override
  String get layerHolidaysBody =>
      'Ethiopian national, Orthodox and Muslim holidays';

  @override
  String get layerOrthodox => 'Orthodox fasts and feasts';

  @override
  String get layerOrthodoxBody =>
      'Wednesday and Friday fasts, Lent, Filseta and church feasts';

  @override
  String get layerIslamic => 'Islamic calendar';

  @override
  String get layerIslamicBody =>
      'Ramadan, Eids and other days. Dates can differ by a day with the moon sighting.';

  @override
  String get layerPrayer => 'Prayer times';

  @override
  String layerPrayerBody(String city) {
    return 'Calculated on the phone for $city';
  }

  @override
  String get prayerCityTitle => 'City for prayer times';

  @override
  String get routinesTitle => 'Routines';

  @override
  String get routinesBody => 'Sets of tasks you add to your day in one go';

  @override
  String get routinesEmpty =>
      'No routines yet. Start from a template below or create your own.';

  @override
  String get routineTemplates => 'Templates';

  @override
  String get routineUseTemplate => 'Use';

  @override
  String get routineNew => 'New routine';

  @override
  String get routineEdit => 'Edit routine';

  @override
  String get routineNameHint => 'Routine name';

  @override
  String get routineSteps => 'Steps';

  @override
  String get routineAddStep => 'Add step';

  @override
  String get routineStepHint => 'What to do';

  @override
  String routineStepsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count steps',
      one: '1 step',
    );
    return '$_temp0';
  }

  @override
  String get routineApply => 'Add to calendar';

  @override
  String get routineStartDate => 'Starting';

  @override
  String get routineOnce => 'Just once';

  @override
  String routineApplied(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Added $count tasks',
      one: 'Added 1 task',
    );
    return '$_temp0';
  }

  @override
  String get routineDeleteConfirm =>
      'Delete this routine? Tasks already added stay on your calendar.';

  @override
  String get routineNeedsStep => 'Add at least one step';

  @override
  String get routineNameRequired => 'Enter a name';

  @override
  String get backupCreate => 'Back up to a file';

  @override
  String get backupCreateBody =>
      'Password-protected. Keep it on Google Drive, Telegram or a memory card.';

  @override
  String get backupRestore => 'Restore from a backup';

  @override
  String get backupRestoreBody => 'Replaces everything on this phone';

  @override
  String get backupPassword => 'Password';

  @override
  String get backupPasswordRepeat => 'Repeat password';

  @override
  String get backupPasswordShort => 'Use at least 6 characters';

  @override
  String get backupPasswordMismatch => 'The passwords don\'t match';

  @override
  String get backupPasswordWarning =>
      'Nobody can open the backup without this password, not even Trackie. Write it down.';

  @override
  String get backupContinue => 'Continue';

  @override
  String get backupWorking => 'Working…';

  @override
  String get backupShareSubject => 'Trackie backup';

  @override
  String backupRestoreConfirm(String date, int count) {
    return 'Backup from $date with $count tasks. Replace everything on this phone with it?';
  }

  @override
  String get backupReplace => 'Replace';

  @override
  String get backupRestored => 'Backup restored';

  @override
  String get backupErrorNotBackup => 'This file is not a Trackie backup';

  @override
  String get backupErrorPassword => 'Wrong password, or the file is damaged';

  @override
  String get backupErrorTooNew =>
      'This backup was made by a newer Trackie. Update the app first.';

  @override
  String get caregiverTitle => 'Caregivers';

  @override
  String get caregiverBody =>
      'Get family told on Telegram when you miss an important task';

  @override
  String get caregiverExplain =>
      'Mark a task with “Tell my caregivers” and, if it is missed, the people you add here get a Telegram message. They only need Telegram, not Trackie.';

  @override
  String get caregiverUnavailable =>
      'Caregiver alerts need the Trackie relay server, and this build has none configured.';

  @override
  String get caregiverYourName => 'Your name in messages';

  @override
  String get caregiverAdd => 'Add caregiver';

  @override
  String get caregiverNameHint => 'Their name, e.g. Abebe';

  @override
  String get caregiverWaiting => 'Waiting for them to open the link';

  @override
  String get caregiverConnected => 'Connected on Telegram';

  @override
  String get caregiverSendLink => 'Send link';

  @override
  String get caregiverRemove => 'Remove';

  @override
  String caregiverInvite(String name, String link) {
    return 'Hi $name, I use Trackie for my daily tasks. Open this link in Telegram and you\'ll get a message if I miss an important one: $link';
  }

  @override
  String get caregiverOffline =>
      'Couldn\'t reach the relay. Check your internet connection.';

  @override
  String get caregiverTaskToggle => 'Tell my caregivers if I miss this';

  @override
  String caregiverTaskToggleBody(String names) {
    return 'Telegram message to $names';
  }

  @override
  String get tabTeam => 'Team';

  @override
  String get teamTitle => 'Team';

  @override
  String get teamBody => 'Assign tasks to staff and see when they finish';

  @override
  String get teamExplain =>
      'An admin assigns tasks. Each person gets them on their phone as normal Trackie tasks, with reminders. When they finish, they send a short report and an admin approves it.';

  @override
  String get teamUnavailable =>
      'Team mode needs a Trackie server, and this build has none configured. See server/caregiver_relay/README.md.';

  @override
  String get teamCreate => 'Create a team';

  @override
  String get teamCreateBody =>
      'You\'ll be the owner and invite staff with a code.';

  @override
  String get teamJoin => 'Join a team';

  @override
  String get teamJoinBody => 'Enter the invite code from your manager.';

  @override
  String get teamName => 'Team name';

  @override
  String get teamYourName => 'Your name (shown to the team)';

  @override
  String get teamCode => 'Invite code';

  @override
  String get teamOffline =>
      'Couldn\'t reach the server. Check your connection and try again.';

  @override
  String get teamBadCode =>
      'That code didn\'t work. Ask your manager for a new one.';

  @override
  String get teamShareInvite => 'Share';

  @override
  String get teamNewCode => 'New code';

  @override
  String teamInviteMessage(String team, String code) {
    return 'Join $team on Trackie. In the app go to Settings → Team → Join a team and enter the code $code';
  }

  @override
  String get teamMembers => 'Members';

  @override
  String get teamManager => 'Manager';

  @override
  String get teamMember => 'Member';

  @override
  String get teamRemove => 'Remove';

  @override
  String teamRemoveConfirm(String name) {
    return 'Remove $name from the team? Their open tasks will be cancelled.';
  }

  @override
  String get teamNoMembers =>
      'Nobody has joined yet. Share the invite code with your staff.';

  @override
  String get teamAssign => 'Assign task';

  @override
  String get teamAssignTo => 'Assign to';

  @override
  String get teamSend => 'Send';

  @override
  String teamSent(String name) {
    return 'Sent to $name';
  }

  @override
  String get teamWhat => 'What needs doing?';

  @override
  String get teamAnyTime => 'Any time';

  @override
  String get teamOpen => 'Open';

  @override
  String get teamFinished => 'Finished';

  @override
  String get teamStatusAssigned => 'To do';

  @override
  String get teamStatusDone => 'Done';

  @override
  String get teamStatusDeclined => 'Declined';

  @override
  String get teamStatusCancelled => 'Cancelled';

  @override
  String get teamOverdue => 'Overdue';

  @override
  String get teamMyTasks => 'My tasks';

  @override
  String get teamMarkDone => 'Mark done';

  @override
  String get teamDecline => 'Decline';

  @override
  String get teamReopen => 'Reopen';

  @override
  String get teamCancelTask => 'Cancel task';

  @override
  String get teamNoteHint => 'Note for your manager (optional)';

  @override
  String get teamEmptyManager =>
      'No tasks yet. Tap Assign task to give someone work.';

  @override
  String get teamEmptyMember => 'Nothing is assigned to you right now.';

  @override
  String get teamEmptyFinished => 'Nothing finished yet.';

  @override
  String get teamTelegram => 'Instant updates on Telegram';

  @override
  String get teamTelegramBody =>
      'Get a Telegram message the moment a task is assigned or finished.';

  @override
  String get teamTelegramLinked => 'Telegram connected';

  @override
  String get teamLeave => 'Leave team';

  @override
  String get teamDelete => 'Delete team';

  @override
  String teamLeaveConfirm(String team) {
    return 'Leave $team? Tasks already on your phone stay.';
  }

  @override
  String teamDeleteConfirm(String team) {
    return 'Delete $team for everyone? Members keep the tasks already on their phones.';
  }

  @override
  String get teamTaskPill => 'Team task';

  @override
  String get teamWaitingToSend => 'Waiting to send';

  @override
  String teamTo(String name) {
    return 'To $name';
  }

  @override
  String teamFrom(String name) {
    return 'From $name';
  }

  @override
  String teamProgress(int done, int total) {
    return '$done of $total done';
  }

  @override
  String get teamSignInTitle => 'Sign in with your email';

  @override
  String get teamSignInBody =>
      'Teams are tied to your email, so your tasks and record follow you to a new phone. We\'ll email you a 6-digit code; no password needed.';

  @override
  String get teamEmail => 'Email';

  @override
  String get teamSendCode => 'Send code';

  @override
  String teamCodeSent(String email) {
    return 'We sent a code to $email. It works for 10 minutes.';
  }

  @override
  String get teamLoginCode => '6-digit code';

  @override
  String get teamVerify => 'Sign in';

  @override
  String get teamResend => 'Send a new code';

  @override
  String get teamChangeEmail => 'Use a different email';

  @override
  String get teamBadEmail => 'That doesn\'t look like an email address.';

  @override
  String get teamWrongCode =>
      'That code is not right. Check the email and try again.';

  @override
  String get teamCodeExpired => 'That code has expired. Send a new one.';

  @override
  String get teamTooManyCodes => 'Too many codes sent. Try again in an hour.';

  @override
  String teamSignedInAs(String email) {
    return 'Signed in as $email';
  }

  @override
  String get teamSignOut => 'Sign out';

  @override
  String teamSignOutConfirm(String email) {
    return 'Sign out of $email on this phone? Your tasks stay here; sign in again to get team updates.';
  }

  @override
  String get teamDeleteAccount => 'Delete account';

  @override
  String teamDeleteAccountConfirm(String email) {
    return 'Delete the account $email? You leave your team and your record is erased. If you own a team, ownership passes to another signed-in admin, or the team is closed if there is none. This cannot be undone.';
  }

  @override
  String get teamPerformance => 'Performance';

  @override
  String get teamMyRecord => 'My record';

  @override
  String get teamPeriodWeek => '7 days';

  @override
  String get teamPeriodMonth => '30 days';

  @override
  String get teamPeriodYear => '12 months';

  @override
  String get teamStatDone => 'Done';

  @override
  String get teamStatOnTime => 'On time';

  @override
  String get teamStatCompletion => 'Completion';

  @override
  String get teamStatOverdue => 'Overdue';

  @override
  String get teamStatDeclined => 'Declined';

  @override
  String get teamStatUpcoming => 'Upcoming';

  @override
  String get teamNoRecord => 'Nothing due in this period.';

  @override
  String get privacyPolicy => 'Privacy policy';

  @override
  String get privacyPolicyBody =>
      'What leaves your phone, and how to delete it';

  @override
  String get teamPrivacyNotice =>
      'Your email, team name and assigned tasks are stored on the Trackie server, and your manager can see your task record.';

  @override
  String get caregiverPrivacyNotice =>
      'Caregiver names, and the task title and time of a missed task, go through the Trackie server and Telegram.';

  @override
  String get teamStatusInProgress => 'Working on it';

  @override
  String get teamStatusSubmitted => 'Waiting for approval';

  @override
  String get teamStatusApproved => 'Approved';

  @override
  String get teamStatusReturned => 'Sent back';

  @override
  String get teamNeedsReport => 'Report needed';

  @override
  String get teamSubmit => 'Send report';

  @override
  String get teamReport => 'Report';

  @override
  String get teamReportHint => 'What did you do? Anything to flag?';

  @override
  String get teamApprove => 'Approve';

  @override
  String get teamApproveHint => 'Comment (optional)';

  @override
  String get teamSendBack => 'Send back';

  @override
  String get teamSendBackHint => 'What needs fixing?';

  @override
  String get teamToReview => 'To review';

  @override
  String get teamWithdraw => 'Take back';

  @override
  String get teamUndoDecline => 'Accept after all';

  @override
  String get teamChecklist => 'Checklist';

  @override
  String get teamChecklistHint => 'Steps, one per line (optional)';

  @override
  String get teamPhotos => 'Photos';

  @override
  String get teamAddPhoto => 'Add photo';

  @override
  String get teamCamera => 'Camera';

  @override
  String get teamGallery => 'Gallery';

  @override
  String get teamPhotoFailed =>
      'Couldn\'t upload the photo. Check your connection and try again.';

  @override
  String get teamPhotoNeedsServer => 'Photos need a connection to the server.';

  @override
  String get teamRoleOwner => 'Owner';

  @override
  String get teamRoleAdmin => 'Admin';

  @override
  String get teamInvited => 'Invited';

  @override
  String get teamStatInReview => 'In review';

  @override
  String get teamConsole => 'Web console';

  @override
  String get teamConsoleBody =>
      'Add people by email, set roles and departments, plan work in the task pool and see the audit log.';

  @override
  String teamChecklistProgress(int done, int total) {
    return '$done/$total steps';
  }

  @override
  String teamReturnedBy(String name) {
    return 'Sent back by $name';
  }

  @override
  String teamApprovedBy(String name) {
    return 'Approved by $name';
  }

  @override
  String teamSentMany(int count) {
    return 'Sent to $count people';
  }

  @override
  String get teamNotAllowed => 'You can\'t do that in this team.';

  @override
  String get teamChanged =>
      'This task changed meanwhile. Pull down to refresh.';

  @override
  String get plansTitle => 'Goals & special days';

  @override
  String get plansSummaryTitle => 'Weekly, monthly & special days';

  @override
  String get plansSummaryBody =>
      'Check off week and month goals, and remember birthdays or anniversaries.';

  @override
  String get plansTabWeek => 'Week';

  @override
  String get plansTabMonth => 'Month';

  @override
  String get plansTabSpecialDays => 'Special days';

  @override
  String get goalsWeekTitle => 'This week';

  @override
  String get goalsMonthTitle => 'This month';

  @override
  String get goalsAddHint => 'Add something to achieve…';

  @override
  String get goalsAdd => 'Add goal';

  @override
  String get goalsEdit => 'Edit goal';

  @override
  String get goalsTitleLabel => 'Goal';

  @override
  String get goalsEmptyWeekTitle => 'No goals for this week';

  @override
  String get goalsEmptyWeekBody =>
      'List the key things you want to achieve this week and check them off anytime.';

  @override
  String get goalsEmptyMonthTitle => 'No goals for this month';

  @override
  String get goalsEmptyMonthBody =>
      'Set bigger monthly milestones separate from your daily tasks.';

  @override
  String goalsProgress(int done, int total) {
    return '$done of $total achieved';
  }

  @override
  String get goalsOpenSection => 'To achieve';

  @override
  String get goalsDoneSection => 'Achieved';

  @override
  String get specialDayNew => 'Add special day';

  @override
  String get specialDayEdit => 'Edit special day';

  @override
  String get specialDayTitleLabel => 'Title (e.g. Mom\'s birthday)';

  @override
  String get specialDayKindBirthday => 'Birthday';

  @override
  String get specialDayKindAnniversary => 'Anniversary';

  @override
  String get specialDayKindOther => 'Other';

  @override
  String get specialDayDate => 'Date';

  @override
  String get specialDayMonth => 'Month';

  @override
  String get specialDayDay => 'Day';

  @override
  String get specialDayYearOptional => 'Year (optional, for age/years)';

  @override
  String get specialDayRemindLabel => 'Remind me';

  @override
  String get specialDayRemindOnDay => 'On the day';

  @override
  String specialDayRemindBefore(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days before',
      one: '1 day before',
    );
    return '$_temp0';
  }

  @override
  String get specialDayRemindTime => 'Reminder time';

  @override
  String get specialDayEmptyTitle => 'No special days yet';

  @override
  String get specialDayEmptyBody =>
      'Save birthdays, anniversaries and yearly dates so you never forget them.';

  @override
  String get specialDayToday => 'Today!';

  @override
  String get specialDayTomorrow => 'Tomorrow';

  @override
  String specialDayInDays(int days) {
    return 'In $days days';
  }

  @override
  String specialDayTurns(int years) {
    return 'Turns $years';
  }

  @override
  String specialDayAnniversaryYear(int years) {
    return '$years yr anniversary';
  }

  @override
  String specialDayOtherYear(int years) {
    return 'Year $years';
  }

  @override
  String get recapTitle => 'Monthly achievements';

  @override
  String get recapMonthlyLabel => 'Monthly wrap';

  @override
  String recapCardTitle(String month) {
    return '$month achievements';
  }

  @override
  String recapEndOfMonthTitle(String month) {
    return '$month wrap is ready!';
  }

  @override
  String recapCardSummary(int done, int streak) {
    return '$done tasks done · $streak-day best streak';
  }

  @override
  String get recapCardEmpty => 'Preview and share your monthly story card.';

  @override
  String get recapShareShort => 'Share';

  @override
  String get recapShare => 'Share story';

  @override
  String get recapDownload => 'Download PNG';

  @override
  String get recapSaved => 'Image saved';

  @override
  String get recapShareCaption =>
      'My monthly achievements tracked with Trackie.';

  @override
  String recapTasksDone(int count) {
    return '$count tasks completed';
  }

  @override
  String recapActiveDays(int days) {
    return '$days active days';
  }

  @override
  String get recapFocusTime => 'Focus time';

  @override
  String get recapMonthlyGoals => 'Monthly goals';

  @override
  String get recapTopCategory => 'Top category';

  @override
  String get recapBadgeStrong => 'Strong finish';

  @override
  String get recapBadgeStreak => '7-day streak';

  @override
  String get recapBadgeGoals => 'Goal crusher';

  @override
  String get recapBadgeFocus => 'Deep focus';

  @override
  String get recapBadgeConsistent => 'Consistent';

  @override
  String get recapFooterTitle => 'Made with Trackie';

  @override
  String get recapFooterSubtitle => 'Daily tasks · Goals · Reminders';

  @override
  String get settingDualCalendar => 'Show both calendars';

  @override
  String get settingDualCalendarBody =>
      'Display Ethiopian and Gregorian dates together in Calendar.';
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_am.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('am'),
    Locale('en'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Trackie'**
  String get appTitle;

  /// No description provided for @tabToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get tabToday;

  /// No description provided for @tabCalendar.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get tabCalendar;

  /// No description provided for @tabInsights.
  ///
  /// In en, this message translates to:
  /// **'Insights'**
  String get tabInsights;

  /// No description provided for @tabSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get tabSettings;

  /// No description provided for @newTask.
  ///
  /// In en, this message translates to:
  /// **'New task'**
  String get newTask;

  /// No description provided for @editTask.
  ///
  /// In en, this message translates to:
  /// **'Edit task'**
  String get editTask;

  /// No description provided for @fieldTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get fieldTitle;

  /// No description provided for @fieldDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get fieldDate;

  /// No description provided for @fieldTime.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get fieldTime;

  /// No description provided for @fieldDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get fieldDuration;

  /// No description provided for @fieldNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get fieldNotes;

  /// No description provided for @fieldPriority.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get fieldPriority;

  /// No description provided for @fieldRepeat.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get fieldRepeat;

  /// No description provided for @fieldReminders.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get fieldReminders;

  /// No description provided for @priorityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get priorityLow;

  /// No description provided for @priorityNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get priorityNormal;

  /// No description provided for @priorityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get priorityHigh;

  /// No description provided for @repeatNone.
  ///
  /// In en, this message translates to:
  /// **'Does not repeat'**
  String get repeatNone;

  /// No description provided for @repeatDaily.
  ///
  /// In en, this message translates to:
  /// **'Every day'**
  String get repeatDaily;

  /// No description provided for @repeatWeekdays.
  ///
  /// In en, this message translates to:
  /// **'Weekdays (Mon–Fri)'**
  String get repeatWeekdays;

  /// No description provided for @repeatWeekly.
  ///
  /// In en, this message translates to:
  /// **'Every week'**
  String get repeatWeekly;

  /// No description provided for @repeatMonthly.
  ///
  /// In en, this message translates to:
  /// **'Every month'**
  String get repeatMonthly;

  /// No description provided for @reminderAtStart.
  ///
  /// In en, this message translates to:
  /// **'At start'**
  String get reminderAtStart;

  /// No description provided for @reminderBefore.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min before'**
  String reminderBefore(int minutes);

  /// No description provided for @durationMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String durationMinutes(int minutes);

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @titleRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a title'**
  String get titleRequired;

  /// No description provided for @applyToWhich.
  ///
  /// In en, this message translates to:
  /// **'Apply to which events?'**
  String get applyToWhich;

  /// No description provided for @onlyThisOne.
  ///
  /// In en, this message translates to:
  /// **'Only this one'**
  String get onlyThisOne;

  /// No description provided for @wholeSeries.
  ///
  /// In en, this message translates to:
  /// **'All events in the series'**
  String get wholeSeries;

  /// No description provided for @actionDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get actionDone;

  /// No description provided for @actionSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get actionSkip;

  /// No description provided for @statusDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get statusDone;

  /// No description provided for @statusSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get statusSkipped;

  /// No description provided for @statusMissed.
  ///
  /// In en, this message translates to:
  /// **'Missed'**
  String get statusMissed;

  /// No description provided for @markedDone.
  ///
  /// In en, this message translates to:
  /// **'Marked done'**
  String get markedDone;

  /// No description provided for @markedSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get markedSkipped;

  /// No description provided for @emptyTodayTitle.
  ///
  /// In en, this message translates to:
  /// **'Nothing planned today'**
  String get emptyTodayTitle;

  /// No description provided for @emptyTodayBody.
  ///
  /// In en, this message translates to:
  /// **'Add a task and Trackie will remind you on time.'**
  String get emptyTodayBody;

  /// No description provided for @nextUp.
  ///
  /// In en, this message translates to:
  /// **'Next up'**
  String get nextUp;

  /// No description provided for @settingLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingLanguage;

  /// No description provided for @settingCalendar.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get settingCalendar;

  /// No description provided for @calendarGregorian.
  ///
  /// In en, this message translates to:
  /// **'Gregorian'**
  String get calendarGregorian;

  /// No description provided for @calendarEthiopian.
  ///
  /// In en, this message translates to:
  /// **'Ethiopian'**
  String get calendarEthiopian;

  /// No description provided for @enableNotifications.
  ///
  /// In en, this message translates to:
  /// **'Allow reminders'**
  String get enableNotifications;

  /// No description provided for @enableNotificationsBody.
  ///
  /// In en, this message translates to:
  /// **'Trackie needs permission to alert you at the exact time of each task.'**
  String get enableNotificationsBody;

  /// No description provided for @statusPending.
  ///
  /// In en, this message translates to:
  /// **'Planned'**
  String get statusPending;

  /// No description provided for @actionSnooze.
  ///
  /// In en, this message translates to:
  /// **'Snooze'**
  String get actionSnooze;

  /// No description provided for @snoozeMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String snoozeMinutes(int minutes);

  /// No description provided for @snoozedFor.
  ///
  /// In en, this message translates to:
  /// **'Reminder snoozed for {minutes} min'**
  String snoozedFor(int minutes);

  /// No description provided for @actionReschedule.
  ///
  /// In en, this message translates to:
  /// **'Reschedule'**
  String get actionReschedule;

  /// No description provided for @actionEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get actionEdit;

  /// No description provided for @actionReset.
  ///
  /// In en, this message translates to:
  /// **'Mark as not done'**
  String get actionReset;

  /// No description provided for @rescheduled.
  ///
  /// In en, this message translates to:
  /// **'Moved to {time}'**
  String rescheduled(String time);

  /// No description provided for @projectedNote.
  ///
  /// In en, this message translates to:
  /// **'This is a future repeat of the series. Edit the series to change it.'**
  String get projectedNote;

  /// No description provided for @editSeries.
  ///
  /// In en, this message translates to:
  /// **'Edit series'**
  String get editSeries;

  /// No description provided for @timeRange.
  ///
  /// In en, this message translates to:
  /// **'{start} – {end}'**
  String timeRange(String start, String end);

  /// No description provided for @fieldCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get fieldCategory;

  /// No description provided for @categoryNone.
  ///
  /// In en, this message translates to:
  /// **'No category'**
  String get categoryNone;

  /// No description provided for @viewWeek.
  ///
  /// In en, this message translates to:
  /// **'Week'**
  String get viewWeek;

  /// No description provided for @viewMonth.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get viewMonth;

  /// No description provided for @previous.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get previous;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get next;

  /// No description provided for @goToToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get goToToday;

  /// No description provided for @noTasks.
  ///
  /// In en, this message translates to:
  /// **'No tasks'**
  String get noTasks;

  /// No description provided for @moreCount.
  ///
  /// In en, this message translates to:
  /// **'+{count} more'**
  String moreCount(int count);

  /// No description provided for @categoriesTitle.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get categoriesTitle;

  /// No description provided for @newCategory.
  ///
  /// In en, this message translates to:
  /// **'New category'**
  String get newCategory;

  /// No description provided for @editCategory.
  ///
  /// In en, this message translates to:
  /// **'Edit category'**
  String get editCategory;

  /// No description provided for @fieldName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get fieldName;

  /// No description provided for @fieldColor.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get fieldColor;

  /// No description provided for @fieldIcon.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get fieldIcon;

  /// No description provided for @nameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a name'**
  String get nameRequired;

  /// No description provided for @noCategories.
  ///
  /// In en, this message translates to:
  /// **'No categories yet. Tap + to add one.'**
  String get noCategories;

  /// No description provided for @deleteCategoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"?'**
  String deleteCategoryTitle(String name);

  /// No description provided for @deleteCategoryBody.
  ///
  /// In en, this message translates to:
  /// **'Its tasks will be kept without a category.'**
  String get deleteCategoryBody;

  /// No description provided for @sectionReminders.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get sectionReminders;

  /// No description provided for @sectionPeople.
  ///
  /// In en, this message translates to:
  /// **'People & teams'**
  String get sectionPeople;

  /// No description provided for @sectionPlanning.
  ///
  /// In en, this message translates to:
  /// **'Tasks & planning'**
  String get sectionPlanning;

  /// No description provided for @sectionAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance & region'**
  String get sectionAppearance;

  /// No description provided for @sectionData.
  ///
  /// In en, this message translates to:
  /// **'Data & privacy'**
  String get sectionData;

  /// No description provided for @permNotificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get permNotificationsTitle;

  /// No description provided for @permNotificationsBody.
  ///
  /// In en, this message translates to:
  /// **'Needed to show reminders.'**
  String get permNotificationsBody;

  /// No description provided for @permExactTitle.
  ///
  /// In en, this message translates to:
  /// **'Alarms & reminders'**
  String get permExactTitle;

  /// No description provided for @permExactBody.
  ///
  /// In en, this message translates to:
  /// **'Lets reminders arrive on the exact minute.'**
  String get permExactBody;

  /// No description provided for @permBatteryTitle.
  ///
  /// In en, this message translates to:
  /// **'Battery: unrestricted'**
  String get permBatteryTitle;

  /// No description provided for @permBatteryBody.
  ///
  /// In en, this message translates to:
  /// **'Some phones stop reminders to save battery. In the list, set Trackie to \"Unrestricted\" or \"Don\'t optimise\".'**
  String get permBatteryBody;

  /// No description provided for @autostartTitle.
  ///
  /// In en, this message translates to:
  /// **'Auto-start'**
  String get autostartTitle;

  /// No description provided for @autostartBody.
  ///
  /// In en, this message translates to:
  /// **'On {maker} phones, also open the app settings and allow Trackie to auto-start and run in the background.'**
  String autostartBody(String maker);

  /// No description provided for @permAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get permAllow;

  /// No description provided for @permOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get permOpenSettings;

  /// No description provided for @permGranted.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get permGranted;

  /// No description provided for @settingDefaultReminder.
  ///
  /// In en, this message translates to:
  /// **'Default reminder'**
  String get settingDefaultReminder;

  /// No description provided for @settingTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingTheme;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @deleteAllData.
  ///
  /// In en, this message translates to:
  /// **'Delete all data'**
  String get deleteAllData;

  /// No description provided for @deleteAllDataBody.
  ///
  /// In en, this message translates to:
  /// **'Removes every task, its history and your settings from this phone. This can\'t be undone.'**
  String get deleteAllDataBody;

  /// No description provided for @deleteEverything.
  ///
  /// In en, this message translates to:
  /// **'Delete everything'**
  String get deleteEverything;

  /// No description provided for @onboardingWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Plan your day. Get reminded on time.'**
  String get onboardingWelcomeTitle;

  /// No description provided for @onboardingWelcomeBody.
  ///
  /// In en, this message translates to:
  /// **'Choose your language and calendar. You can change them later in Settings.'**
  String get onboardingWelcomeBody;

  /// No description provided for @onboardingRemindersTitle.
  ///
  /// In en, this message translates to:
  /// **'Make reminders reliable'**
  String get onboardingRemindersTitle;

  /// No description provided for @onboardingRemindersBody.
  ///
  /// In en, this message translates to:
  /// **'Trackie hands each reminder to your phone so it fires even when the app is closed. Allow these so nothing is missed.'**
  String get onboardingRemindersBody;

  /// No description provided for @continueButton.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueButton;

  /// No description provided for @getStarted.
  ///
  /// In en, this message translates to:
  /// **'Get started'**
  String get getStarted;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @semanticsOccurrence.
  ///
  /// In en, this message translates to:
  /// **'{title}, {time}, {status}'**
  String semanticsOccurrence(String title, String time, String status);

  /// No description provided for @settingQuietHours.
  ///
  /// In en, this message translates to:
  /// **'Quiet hours'**
  String get settingQuietHours;

  /// No description provided for @quietHoursOff.
  ///
  /// In en, this message translates to:
  /// **'Off. Reminders can sound at any time.'**
  String get quietHoursOff;

  /// No description provided for @quietHoursOn.
  ///
  /// In en, this message translates to:
  /// **'No reminders from {start} to {end}. High-priority tasks still alert.'**
  String quietHoursOn(String start, String end);

  /// No description provided for @quietHoursFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get quietHoursFrom;

  /// No description provided for @quietHoursUntil.
  ///
  /// In en, this message translates to:
  /// **'Until'**
  String get quietHoursUntil;

  /// No description provided for @priorityHighLabel.
  ///
  /// In en, this message translates to:
  /// **'High priority'**
  String get priorityHighLabel;

  /// No description provided for @insightsWeek.
  ///
  /// In en, this message translates to:
  /// **'7 days'**
  String get insightsWeek;

  /// No description provided for @insightsMonth.
  ///
  /// In en, this message translates to:
  /// **'30 days'**
  String get insightsMonth;

  /// No description provided for @insightsCompletion.
  ///
  /// In en, this message translates to:
  /// **'Completion rate'**
  String get insightsCompletion;

  /// No description provided for @insightsCounts.
  ///
  /// In en, this message translates to:
  /// **'{done} done · {skipped} skipped · {missed} missed'**
  String insightsCounts(int done, int skipped, int missed);

  /// No description provided for @insightsCompletionHint.
  ///
  /// In en, this message translates to:
  /// **'Skipped tasks don\'t count against you.'**
  String get insightsCompletionHint;

  /// No description provided for @insightsStreak.
  ///
  /// In en, this message translates to:
  /// **'Streak'**
  String get insightsStreak;

  /// No description provided for @insightsDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String insightsDays(int count);

  /// No description provided for @insightsBestStreak.
  ///
  /// In en, this message translates to:
  /// **'Best: {days}'**
  String insightsBestStreak(String days);

  /// No description provided for @insightsStreakHint.
  ///
  /// In en, this message translates to:
  /// **'Days in a row with tasks done and none missed.'**
  String get insightsStreakHint;

  /// No description provided for @insightsLast7Days.
  ///
  /// In en, this message translates to:
  /// **'Last 7 days'**
  String get insightsLast7Days;

  /// No description provided for @insightsDaySummary.
  ///
  /// In en, this message translates to:
  /// **'{day}: {done} of {total} done'**
  String insightsDaySummary(String day, int done, int total);

  /// No description provided for @insightsTimeByCategory.
  ///
  /// In en, this message translates to:
  /// **'Time on completed tasks'**
  String get insightsTimeByCategory;

  /// No description provided for @insightsNoCategory.
  ///
  /// In en, this message translates to:
  /// **'No category'**
  String get insightsNoCategory;

  /// No description provided for @insightsDuration.
  ///
  /// In en, this message translates to:
  /// **'{hours} h {minutes} min'**
  String insightsDuration(int hours, int minutes);

  /// No description provided for @insightsMostMissed.
  ///
  /// In en, this message translates to:
  /// **'Most missed'**
  String get insightsMostMissed;

  /// No description provided for @insightsMissedTimes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Missed once} other{Missed {count} times}}'**
  String insightsMissedTimes(int count);

  /// No description provided for @insightsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing tracked yet. Mark tasks done or skipped and your progress shows up here.'**
  String get insightsEmpty;

  /// No description provided for @durationHours.
  ///
  /// In en, this message translates to:
  /// **'{hours} h'**
  String durationHours(int hours);

  /// No description provided for @tomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get tomorrow;

  /// No description provided for @yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// No description provided for @freeTime.
  ///
  /// In en, this message translates to:
  /// **'{duration} free'**
  String freeTime(String duration);

  /// No description provided for @nowLabel.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get nowLabel;

  /// No description provided for @tasksDoneOf.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} done'**
  String tasksDoneOf(int done, int total);

  /// No description provided for @startsIn.
  ///
  /// In en, this message translates to:
  /// **'Starts in {duration}'**
  String startsIn(String duration);

  /// No description provided for @inProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get inProgress;

  /// No description provided for @allDay.
  ///
  /// In en, this message translates to:
  /// **'All day'**
  String get allDay;

  /// No description provided for @titleHint.
  ///
  /// In en, this message translates to:
  /// **'What do you need to do?'**
  String get titleHint;

  /// No description provided for @notesHint.
  ///
  /// In en, this message translates to:
  /// **'Add notes'**
  String get notesHint;

  /// No description provided for @sectionWhen.
  ///
  /// In en, this message translates to:
  /// **'When'**
  String get sectionWhen;

  /// No description provided for @openDay.
  ///
  /// In en, this message translates to:
  /// **'Open day'**
  String get openDay;

  /// No description provided for @emptyDayBody.
  ///
  /// In en, this message translates to:
  /// **'Nothing planned for this day.'**
  String get emptyDayBody;

  /// No description provided for @planDay.
  ///
  /// In en, this message translates to:
  /// **'Plan your day'**
  String get planDay;

  /// No description provided for @insightsBestLabel.
  ///
  /// In en, this message translates to:
  /// **'Best streak'**
  String get insightsBestLabel;

  /// No description provided for @ethiopianHour.
  ///
  /// In en, this message translates to:
  /// **'Hour'**
  String get ethiopianHour;

  /// No description provided for @ethiopianMinute.
  ///
  /// In en, this message translates to:
  /// **'Minute'**
  String get ethiopianMinute;

  /// No description provided for @settingClock.
  ///
  /// In en, this message translates to:
  /// **'Clock'**
  String get settingClock;

  /// No description provided for @clockStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get clockStandard;

  /// No description provided for @clockEthiopian.
  ///
  /// In en, this message translates to:
  /// **'Ethiopian'**
  String get clockEthiopian;

  /// No description provided for @repeatEveryNDays.
  ///
  /// In en, this message translates to:
  /// **'Every {count} days'**
  String repeatEveryNDays(int count);

  /// No description provided for @repeatEveryNWeeks.
  ///
  /// In en, this message translates to:
  /// **'Every {count} weeks'**
  String repeatEveryNWeeks(int count);

  /// No description provided for @repeatEveryNMonths.
  ///
  /// In en, this message translates to:
  /// **'Every {count} months'**
  String repeatEveryNMonths(int count);

  /// No description provided for @repeatOnDays.
  ///
  /// In en, this message translates to:
  /// **'Every {days}'**
  String repeatOnDays(String days);

  /// No description provided for @quickAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick add'**
  String get quickAddTitle;

  /// No description provided for @quickAddHint.
  ///
  /// In en, this message translates to:
  /// **'Gym tomorrow 7pm for 1h'**
  String get quickAddHint;

  /// No description provided for @quickAddHelp.
  ///
  /// In en, this message translates to:
  /// **'Write the task with when it happens, in English or Amharic: “call mom friday 6pm”, “ጸሎት በየቀኑ ጠዋት 12 ሰዓት”.'**
  String get quickAddHelp;

  /// No description provided for @quickAddMoreOptions.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get quickAddMoreOptions;

  /// No description provided for @quickAddAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get quickAddAdd;

  /// No description provided for @quickAddAdded.
  ///
  /// In en, this message translates to:
  /// **'Added “{title}”'**
  String quickAddAdded(String title);

  /// No description provided for @quickAddNoTime.
  ///
  /// In en, this message translates to:
  /// **'No time given: {time}'**
  String quickAddNoTime(String time);

  /// No description provided for @obsEnkutatash.
  ///
  /// In en, this message translates to:
  /// **'Enkutatash (New Year)'**
  String get obsEnkutatash;

  /// No description provided for @obsMeskel.
  ///
  /// In en, this message translates to:
  /// **'Meskel'**
  String get obsMeskel;

  /// No description provided for @obsGenna.
  ///
  /// In en, this message translates to:
  /// **'Genna (Christmas)'**
  String get obsGenna;

  /// No description provided for @obsTimket.
  ///
  /// In en, this message translates to:
  /// **'Timket (Epiphany)'**
  String get obsTimket;

  /// No description provided for @obsAdwa.
  ///
  /// In en, this message translates to:
  /// **'Adwa Victory Day'**
  String get obsAdwa;

  /// No description provided for @obsLabour.
  ///
  /// In en, this message translates to:
  /// **'Labour Day'**
  String get obsLabour;

  /// No description provided for @obsPatriots.
  ///
  /// In en, this message translates to:
  /// **'Patriots\' Victory Day'**
  String get obsPatriots;

  /// No description provided for @obsDerg.
  ///
  /// In en, this message translates to:
  /// **'Downfall of the Derg'**
  String get obsDerg;

  /// No description provided for @obsSiklet.
  ///
  /// In en, this message translates to:
  /// **'Siklet (Good Friday)'**
  String get obsSiklet;

  /// No description provided for @obsFasika.
  ///
  /// In en, this message translates to:
  /// **'Fasika (Easter)'**
  String get obsFasika;

  /// No description provided for @obsEidFitr.
  ///
  /// In en, this message translates to:
  /// **'Eid al-Fitr'**
  String get obsEidFitr;

  /// No description provided for @obsEidAdha.
  ///
  /// In en, this message translates to:
  /// **'Eid al-Adha (Arefa)'**
  String get obsEidAdha;

  /// No description provided for @obsMawlid.
  ///
  /// In en, this message translates to:
  /// **'Mawlid'**
  String get obsMawlid;

  /// No description provided for @obsHosanna.
  ///
  /// In en, this message translates to:
  /// **'Hosanna'**
  String get obsHosanna;

  /// No description provided for @obsDebreZeit.
  ///
  /// In en, this message translates to:
  /// **'Debre Zeit'**
  String get obsDebreZeit;

  /// No description provided for @obsErget.
  ///
  /// In en, this message translates to:
  /// **'Erget (Ascension)'**
  String get obsErget;

  /// No description provided for @obsPeraklitos.
  ///
  /// In en, this message translates to:
  /// **'Peraklitos (Pentecost)'**
  String get obsPeraklitos;

  /// No description provided for @obsBuhe.
  ///
  /// In en, this message translates to:
  /// **'Buhe'**
  String get obsBuhe;

  /// No description provided for @obsFilsetaFeast.
  ///
  /// In en, this message translates to:
  /// **'Filseta (Assumption)'**
  String get obsFilsetaFeast;

  /// No description provided for @obsNenewe.
  ///
  /// In en, this message translates to:
  /// **'Fast of Nineveh'**
  String get obsNenewe;

  /// No description provided for @obsAbiyTsom.
  ///
  /// In en, this message translates to:
  /// **'Abiy Tsom (Lent)'**
  String get obsAbiyTsom;

  /// No description provided for @obsHawaryat.
  ///
  /// In en, this message translates to:
  /// **'Fast of the Apostles'**
  String get obsHawaryat;

  /// No description provided for @obsFilseta.
  ///
  /// In en, this message translates to:
  /// **'Filseta fast'**
  String get obsFilseta;

  /// No description provided for @obsNebiyat.
  ///
  /// In en, this message translates to:
  /// **'Advent fast (Tsome Nebiyat)'**
  String get obsNebiyat;

  /// No description provided for @obsGahad.
  ///
  /// In en, this message translates to:
  /// **'Gahad (Timket eve)'**
  String get obsGahad;

  /// No description provided for @obsWedFri.
  ///
  /// In en, this message translates to:
  /// **'Fasting day'**
  String get obsWedFri;

  /// No description provided for @obsRamadan.
  ///
  /// In en, this message translates to:
  /// **'Ramadan'**
  String get obsRamadan;

  /// No description provided for @obsHijriNewYear.
  ///
  /// In en, this message translates to:
  /// **'Islamic New Year'**
  String get obsHijriNewYear;

  /// No description provided for @obsAshura.
  ///
  /// In en, this message translates to:
  /// **'Ashura'**
  String get obsAshura;

  /// No description provided for @obsArafah.
  ///
  /// In en, this message translates to:
  /// **'Day of Arafah'**
  String get obsArafah;

  /// No description provided for @obsDayNumber.
  ///
  /// In en, this message translates to:
  /// **'{name} · day {day}'**
  String obsDayNumber(String name, int day);

  /// No description provided for @obsApproximate.
  ///
  /// In en, this message translates to:
  /// **'{name} (approx.)'**
  String obsApproximate(String name);

  /// No description provided for @prayerFajr.
  ///
  /// In en, this message translates to:
  /// **'Fajr'**
  String get prayerFajr;

  /// No description provided for @prayerSunrise.
  ///
  /// In en, this message translates to:
  /// **'Sunrise'**
  String get prayerSunrise;

  /// No description provided for @prayerDhuhr.
  ///
  /// In en, this message translates to:
  /// **'Dhuhr'**
  String get prayerDhuhr;

  /// No description provided for @prayerAsr.
  ///
  /// In en, this message translates to:
  /// **'Asr'**
  String get prayerAsr;

  /// No description provided for @prayerMaghrib.
  ///
  /// In en, this message translates to:
  /// **'Maghrib'**
  String get prayerMaghrib;

  /// No description provided for @prayerIsha.
  ///
  /// In en, this message translates to:
  /// **'Isha'**
  String get prayerIsha;

  /// No description provided for @sectionCalendarLayers.
  ///
  /// In en, this message translates to:
  /// **'Calendar layers'**
  String get sectionCalendarLayers;

  /// No description provided for @layerHolidays.
  ///
  /// In en, this message translates to:
  /// **'Public holidays'**
  String get layerHolidays;

  /// No description provided for @layerHolidaysBody.
  ///
  /// In en, this message translates to:
  /// **'Ethiopian national, Orthodox and Muslim holidays'**
  String get layerHolidaysBody;

  /// No description provided for @layerOrthodox.
  ///
  /// In en, this message translates to:
  /// **'Orthodox fasts and feasts'**
  String get layerOrthodox;

  /// No description provided for @layerOrthodoxBody.
  ///
  /// In en, this message translates to:
  /// **'Wednesday and Friday fasts, Lent, Filseta and church feasts'**
  String get layerOrthodoxBody;

  /// No description provided for @layerIslamic.
  ///
  /// In en, this message translates to:
  /// **'Islamic calendar'**
  String get layerIslamic;

  /// No description provided for @layerIslamicBody.
  ///
  /// In en, this message translates to:
  /// **'Ramadan, Eids and other days. Dates can differ by a day with the moon sighting.'**
  String get layerIslamicBody;

  /// No description provided for @layerPrayer.
  ///
  /// In en, this message translates to:
  /// **'Prayer times'**
  String get layerPrayer;

  /// No description provided for @layerPrayerBody.
  ///
  /// In en, this message translates to:
  /// **'Calculated on the phone for {city}'**
  String layerPrayerBody(String city);

  /// No description provided for @prayerCityTitle.
  ///
  /// In en, this message translates to:
  /// **'City for prayer times'**
  String get prayerCityTitle;

  /// No description provided for @routinesTitle.
  ///
  /// In en, this message translates to:
  /// **'Routines'**
  String get routinesTitle;

  /// No description provided for @routinesBody.
  ///
  /// In en, this message translates to:
  /// **'Sets of tasks you add to your day in one go'**
  String get routinesBody;

  /// No description provided for @routinesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No routines yet. Start from a template below or create your own.'**
  String get routinesEmpty;

  /// No description provided for @routineTemplates.
  ///
  /// In en, this message translates to:
  /// **'Templates'**
  String get routineTemplates;

  /// No description provided for @routineUseTemplate.
  ///
  /// In en, this message translates to:
  /// **'Use'**
  String get routineUseTemplate;

  /// No description provided for @routineNew.
  ///
  /// In en, this message translates to:
  /// **'New routine'**
  String get routineNew;

  /// No description provided for @routineEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit routine'**
  String get routineEdit;

  /// No description provided for @routineNameHint.
  ///
  /// In en, this message translates to:
  /// **'Routine name'**
  String get routineNameHint;

  /// No description provided for @routineSteps.
  ///
  /// In en, this message translates to:
  /// **'Steps'**
  String get routineSteps;

  /// No description provided for @routineAddStep.
  ///
  /// In en, this message translates to:
  /// **'Add step'**
  String get routineAddStep;

  /// No description provided for @routineStepHint.
  ///
  /// In en, this message translates to:
  /// **'What to do'**
  String get routineStepHint;

  /// No description provided for @routineStepsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 step} other{{count} steps}}'**
  String routineStepsCount(int count);

  /// No description provided for @routineApply.
  ///
  /// In en, this message translates to:
  /// **'Add to calendar'**
  String get routineApply;

  /// No description provided for @routineStartDate.
  ///
  /// In en, this message translates to:
  /// **'Starting'**
  String get routineStartDate;

  /// No description provided for @routineOnce.
  ///
  /// In en, this message translates to:
  /// **'Just once'**
  String get routineOnce;

  /// No description provided for @routineApplied.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Added 1 task} other{Added {count} tasks}}'**
  String routineApplied(int count);

  /// No description provided for @routineDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this routine? Tasks already added stay on your calendar.'**
  String get routineDeleteConfirm;

  /// No description provided for @routineNeedsStep.
  ///
  /// In en, this message translates to:
  /// **'Add at least one step'**
  String get routineNeedsStep;

  /// No description provided for @routineNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a name'**
  String get routineNameRequired;

  /// No description provided for @backupCreate.
  ///
  /// In en, this message translates to:
  /// **'Back up to a file'**
  String get backupCreate;

  /// No description provided for @backupCreateBody.
  ///
  /// In en, this message translates to:
  /// **'Password-protected. Keep it on Google Drive, Telegram or a memory card.'**
  String get backupCreateBody;

  /// No description provided for @backupRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore from a backup'**
  String get backupRestore;

  /// No description provided for @backupRestoreBody.
  ///
  /// In en, this message translates to:
  /// **'Replaces everything on this phone'**
  String get backupRestoreBody;

  /// No description provided for @backupPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get backupPassword;

  /// No description provided for @backupPasswordRepeat.
  ///
  /// In en, this message translates to:
  /// **'Repeat password'**
  String get backupPasswordRepeat;

  /// No description provided for @backupPasswordShort.
  ///
  /// In en, this message translates to:
  /// **'Use at least 6 characters'**
  String get backupPasswordShort;

  /// No description provided for @backupPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'The passwords don\'t match'**
  String get backupPasswordMismatch;

  /// No description provided for @backupPasswordWarning.
  ///
  /// In en, this message translates to:
  /// **'Nobody can open the backup without this password, not even Trackie. Write it down.'**
  String get backupPasswordWarning;

  /// No description provided for @backupContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get backupContinue;

  /// No description provided for @backupWorking.
  ///
  /// In en, this message translates to:
  /// **'Working…'**
  String get backupWorking;

  /// No description provided for @backupShareSubject.
  ///
  /// In en, this message translates to:
  /// **'Trackie backup'**
  String get backupShareSubject;

  /// No description provided for @backupRestoreConfirm.
  ///
  /// In en, this message translates to:
  /// **'Backup from {date} with {count} tasks. Replace everything on this phone with it?'**
  String backupRestoreConfirm(String date, int count);

  /// No description provided for @backupReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get backupReplace;

  /// No description provided for @backupRestored.
  ///
  /// In en, this message translates to:
  /// **'Backup restored'**
  String get backupRestored;

  /// No description provided for @backupErrorNotBackup.
  ///
  /// In en, this message translates to:
  /// **'This file is not a Trackie backup'**
  String get backupErrorNotBackup;

  /// No description provided for @backupErrorPassword.
  ///
  /// In en, this message translates to:
  /// **'Wrong password, or the file is damaged'**
  String get backupErrorPassword;

  /// No description provided for @backupErrorTooNew.
  ///
  /// In en, this message translates to:
  /// **'This backup was made by a newer Trackie. Update the app first.'**
  String get backupErrorTooNew;

  /// No description provided for @caregiverTitle.
  ///
  /// In en, this message translates to:
  /// **'Caregivers'**
  String get caregiverTitle;

  /// No description provided for @caregiverBody.
  ///
  /// In en, this message translates to:
  /// **'Get family told on Telegram when you miss an important task'**
  String get caregiverBody;

  /// No description provided for @caregiverExplain.
  ///
  /// In en, this message translates to:
  /// **'Mark a task with “Tell my caregivers” and, if it is missed, the people you add here get a Telegram message. They only need Telegram, not Trackie.'**
  String get caregiverExplain;

  /// No description provided for @caregiverUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Caregiver alerts need the Trackie relay server, and this build has none configured.'**
  String get caregiverUnavailable;

  /// No description provided for @caregiverYourName.
  ///
  /// In en, this message translates to:
  /// **'Your name in messages'**
  String get caregiverYourName;

  /// No description provided for @caregiverAdd.
  ///
  /// In en, this message translates to:
  /// **'Add caregiver'**
  String get caregiverAdd;

  /// No description provided for @caregiverNameHint.
  ///
  /// In en, this message translates to:
  /// **'Their name, e.g. Abebe'**
  String get caregiverNameHint;

  /// No description provided for @caregiverWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for them to open the link'**
  String get caregiverWaiting;

  /// No description provided for @caregiverConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected on Telegram'**
  String get caregiverConnected;

  /// No description provided for @caregiverSendLink.
  ///
  /// In en, this message translates to:
  /// **'Send link'**
  String get caregiverSendLink;

  /// No description provided for @caregiverRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get caregiverRemove;

  /// No description provided for @caregiverInvite.
  ///
  /// In en, this message translates to:
  /// **'Hi {name}, I use Trackie for my daily tasks. Open this link in Telegram and you\'ll get a message if I miss an important one: {link}'**
  String caregiverInvite(String name, String link);

  /// No description provided for @caregiverOffline.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the relay. Check your internet connection.'**
  String get caregiverOffline;

  /// No description provided for @caregiverTaskToggle.
  ///
  /// In en, this message translates to:
  /// **'Tell my caregivers if I miss this'**
  String get caregiverTaskToggle;

  /// No description provided for @caregiverTaskToggleBody.
  ///
  /// In en, this message translates to:
  /// **'Telegram message to {names}'**
  String caregiverTaskToggleBody(String names);

  /// No description provided for @tabTeam.
  ///
  /// In en, this message translates to:
  /// **'Team'**
  String get tabTeam;

  /// No description provided for @teamTitle.
  ///
  /// In en, this message translates to:
  /// **'Team'**
  String get teamTitle;

  /// No description provided for @teamBody.
  ///
  /// In en, this message translates to:
  /// **'Assign tasks to staff and see when they finish'**
  String get teamBody;

  /// No description provided for @teamExplain.
  ///
  /// In en, this message translates to:
  /// **'An admin assigns tasks. Each person gets them on their phone as normal Trackie tasks, with reminders. When they finish, they send a short report and an admin approves it.'**
  String get teamExplain;

  /// No description provided for @teamUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Team mode needs a Trackie server, and this build has none configured. See server/caregiver_relay/README.md.'**
  String get teamUnavailable;

  /// No description provided for @teamCreate.
  ///
  /// In en, this message translates to:
  /// **'Create a team'**
  String get teamCreate;

  /// No description provided for @teamCreateBody.
  ///
  /// In en, this message translates to:
  /// **'You\'ll be the owner and invite staff with a code.'**
  String get teamCreateBody;

  /// No description provided for @teamJoin.
  ///
  /// In en, this message translates to:
  /// **'Join a team'**
  String get teamJoin;

  /// No description provided for @teamJoinBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the invite code from your manager.'**
  String get teamJoinBody;

  /// No description provided for @teamName.
  ///
  /// In en, this message translates to:
  /// **'Team name'**
  String get teamName;

  /// No description provided for @teamYourName.
  ///
  /// In en, this message translates to:
  /// **'Your name (shown to the team)'**
  String get teamYourName;

  /// No description provided for @teamCode.
  ///
  /// In en, this message translates to:
  /// **'Invite code'**
  String get teamCode;

  /// No description provided for @teamOffline.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the server. Check your connection and try again.'**
  String get teamOffline;

  /// No description provided for @teamBadCode.
  ///
  /// In en, this message translates to:
  /// **'That code didn\'t work. Ask your manager for a new one.'**
  String get teamBadCode;

  /// No description provided for @teamShareInvite.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get teamShareInvite;

  /// No description provided for @teamNewCode.
  ///
  /// In en, this message translates to:
  /// **'New code'**
  String get teamNewCode;

  /// No description provided for @teamInviteMessage.
  ///
  /// In en, this message translates to:
  /// **'Join {team} on Trackie. In the app go to Settings → Team → Join a team and enter the code {code}'**
  String teamInviteMessage(String team, String code);

  /// No description provided for @teamMembers.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get teamMembers;

  /// No description provided for @teamManager.
  ///
  /// In en, this message translates to:
  /// **'Manager'**
  String get teamManager;

  /// No description provided for @teamMember.
  ///
  /// In en, this message translates to:
  /// **'Member'**
  String get teamMember;

  /// No description provided for @teamRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get teamRemove;

  /// No description provided for @teamRemoveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} from the team? Their open tasks will be cancelled.'**
  String teamRemoveConfirm(String name);

  /// No description provided for @teamNoMembers.
  ///
  /// In en, this message translates to:
  /// **'Nobody has joined yet. Share the invite code with your staff.'**
  String get teamNoMembers;

  /// No description provided for @teamAssign.
  ///
  /// In en, this message translates to:
  /// **'Assign task'**
  String get teamAssign;

  /// No description provided for @teamAssignTo.
  ///
  /// In en, this message translates to:
  /// **'Assign to'**
  String get teamAssignTo;

  /// No description provided for @teamSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get teamSend;

  /// No description provided for @teamSent.
  ///
  /// In en, this message translates to:
  /// **'Sent to {name}'**
  String teamSent(String name);

  /// No description provided for @teamWhat.
  ///
  /// In en, this message translates to:
  /// **'What needs doing?'**
  String get teamWhat;

  /// No description provided for @teamAnyTime.
  ///
  /// In en, this message translates to:
  /// **'Any time'**
  String get teamAnyTime;

  /// No description provided for @teamOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get teamOpen;

  /// No description provided for @teamFinished.
  ///
  /// In en, this message translates to:
  /// **'Finished'**
  String get teamFinished;

  /// No description provided for @teamStatusAssigned.
  ///
  /// In en, this message translates to:
  /// **'To do'**
  String get teamStatusAssigned;

  /// No description provided for @teamStatusDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get teamStatusDone;

  /// No description provided for @teamStatusDeclined.
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get teamStatusDeclined;

  /// No description provided for @teamStatusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get teamStatusCancelled;

  /// No description provided for @teamOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get teamOverdue;

  /// No description provided for @teamMyTasks.
  ///
  /// In en, this message translates to:
  /// **'My tasks'**
  String get teamMyTasks;

  /// No description provided for @teamMarkDone.
  ///
  /// In en, this message translates to:
  /// **'Mark done'**
  String get teamMarkDone;

  /// No description provided for @teamDecline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get teamDecline;

  /// No description provided for @teamReopen.
  ///
  /// In en, this message translates to:
  /// **'Reopen'**
  String get teamReopen;

  /// No description provided for @teamCancelTask.
  ///
  /// In en, this message translates to:
  /// **'Cancel task'**
  String get teamCancelTask;

  /// No description provided for @teamNoteHint.
  ///
  /// In en, this message translates to:
  /// **'Note for your manager (optional)'**
  String get teamNoteHint;

  /// No description provided for @teamEmptyManager.
  ///
  /// In en, this message translates to:
  /// **'No tasks yet. Tap Assign task to give someone work.'**
  String get teamEmptyManager;

  /// No description provided for @teamEmptyMember.
  ///
  /// In en, this message translates to:
  /// **'Nothing is assigned to you right now.'**
  String get teamEmptyMember;

  /// No description provided for @teamEmptyFinished.
  ///
  /// In en, this message translates to:
  /// **'Nothing finished yet.'**
  String get teamEmptyFinished;

  /// No description provided for @teamTelegram.
  ///
  /// In en, this message translates to:
  /// **'Instant updates on Telegram'**
  String get teamTelegram;

  /// No description provided for @teamTelegramBody.
  ///
  /// In en, this message translates to:
  /// **'Get a Telegram message the moment a task is assigned or finished.'**
  String get teamTelegramBody;

  /// No description provided for @teamTelegramLinked.
  ///
  /// In en, this message translates to:
  /// **'Telegram connected'**
  String get teamTelegramLinked;

  /// No description provided for @teamLeave.
  ///
  /// In en, this message translates to:
  /// **'Leave team'**
  String get teamLeave;

  /// No description provided for @teamDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete team'**
  String get teamDelete;

  /// No description provided for @teamLeaveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Leave {team}? Tasks already on your phone stay.'**
  String teamLeaveConfirm(String team);

  /// No description provided for @teamDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete {team} for everyone? Members keep the tasks already on their phones.'**
  String teamDeleteConfirm(String team);

  /// No description provided for @teamTaskPill.
  ///
  /// In en, this message translates to:
  /// **'Team task'**
  String get teamTaskPill;

  /// No description provided for @teamWaitingToSend.
  ///
  /// In en, this message translates to:
  /// **'Waiting to send'**
  String get teamWaitingToSend;

  /// No description provided for @teamTo.
  ///
  /// In en, this message translates to:
  /// **'To {name}'**
  String teamTo(String name);

  /// No description provided for @teamFrom.
  ///
  /// In en, this message translates to:
  /// **'From {name}'**
  String teamFrom(String name);

  /// No description provided for @teamProgress.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} done'**
  String teamProgress(int done, int total);

  /// No description provided for @teamSignInTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in with your email'**
  String get teamSignInTitle;

  /// No description provided for @teamSignInBody.
  ///
  /// In en, this message translates to:
  /// **'Teams are tied to your email, so your tasks and record follow you to a new phone. We\'ll email you a 6-digit code; no password needed.'**
  String get teamSignInBody;

  /// No description provided for @teamEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get teamEmail;

  /// No description provided for @teamSendCode.
  ///
  /// In en, this message translates to:
  /// **'Send code'**
  String get teamSendCode;

  /// No description provided for @teamCodeSent.
  ///
  /// In en, this message translates to:
  /// **'We sent a code to {email}. It works for 10 minutes.'**
  String teamCodeSent(String email);

  /// No description provided for @teamLoginCode.
  ///
  /// In en, this message translates to:
  /// **'6-digit code'**
  String get teamLoginCode;

  /// No description provided for @teamVerify.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get teamVerify;

  /// No description provided for @teamResend.
  ///
  /// In en, this message translates to:
  /// **'Send a new code'**
  String get teamResend;

  /// No description provided for @teamChangeEmail.
  ///
  /// In en, this message translates to:
  /// **'Use a different email'**
  String get teamChangeEmail;

  /// No description provided for @teamBadEmail.
  ///
  /// In en, this message translates to:
  /// **'That doesn\'t look like an email address.'**
  String get teamBadEmail;

  /// No description provided for @teamWrongCode.
  ///
  /// In en, this message translates to:
  /// **'That code is not right. Check the email and try again.'**
  String get teamWrongCode;

  /// No description provided for @teamCodeExpired.
  ///
  /// In en, this message translates to:
  /// **'That code has expired. Send a new one.'**
  String get teamCodeExpired;

  /// No description provided for @teamTooManyCodes.
  ///
  /// In en, this message translates to:
  /// **'Too many codes sent. Try again in an hour.'**
  String get teamTooManyCodes;

  /// No description provided for @teamSignedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {email}'**
  String teamSignedInAs(String email);

  /// No description provided for @teamSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get teamSignOut;

  /// No description provided for @teamSignOutConfirm.
  ///
  /// In en, this message translates to:
  /// **'Sign out of {email} on this phone? Your tasks stay here; sign in again to get team updates.'**
  String teamSignOutConfirm(String email);

  /// No description provided for @teamDeleteAccount.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get teamDeleteAccount;

  /// No description provided for @teamDeleteAccountConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete the account {email}? You leave your team and your record is erased. If you own a team, ownership passes to another signed-in admin, or the team is closed if there is none. This cannot be undone.'**
  String teamDeleteAccountConfirm(String email);

  /// No description provided for @teamPerformance.
  ///
  /// In en, this message translates to:
  /// **'Performance'**
  String get teamPerformance;

  /// No description provided for @teamMyRecord.
  ///
  /// In en, this message translates to:
  /// **'My record'**
  String get teamMyRecord;

  /// No description provided for @teamPeriodWeek.
  ///
  /// In en, this message translates to:
  /// **'7 days'**
  String get teamPeriodWeek;

  /// No description provided for @teamPeriodMonth.
  ///
  /// In en, this message translates to:
  /// **'30 days'**
  String get teamPeriodMonth;

  /// No description provided for @teamPeriodYear.
  ///
  /// In en, this message translates to:
  /// **'12 months'**
  String get teamPeriodYear;

  /// No description provided for @teamStatDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get teamStatDone;

  /// No description provided for @teamStatOnTime.
  ///
  /// In en, this message translates to:
  /// **'On time'**
  String get teamStatOnTime;

  /// No description provided for @teamStatCompletion.
  ///
  /// In en, this message translates to:
  /// **'Completion'**
  String get teamStatCompletion;

  /// No description provided for @teamStatOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get teamStatOverdue;

  /// No description provided for @teamStatDeclined.
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get teamStatDeclined;

  /// No description provided for @teamStatUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get teamStatUpcoming;

  /// No description provided for @teamNoRecord.
  ///
  /// In en, this message translates to:
  /// **'Nothing due in this period.'**
  String get teamNoRecord;

  /// No description provided for @privacyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get privacyPolicy;

  /// No description provided for @privacyPolicyBody.
  ///
  /// In en, this message translates to:
  /// **'What leaves your phone, and how to delete it'**
  String get privacyPolicyBody;

  /// No description provided for @teamPrivacyNotice.
  ///
  /// In en, this message translates to:
  /// **'Your email, team name and assigned tasks are stored on the Trackie server, and your manager can see your task record.'**
  String get teamPrivacyNotice;

  /// No description provided for @caregiverPrivacyNotice.
  ///
  /// In en, this message translates to:
  /// **'Caregiver names, and the task title and time of a missed task, go through the Trackie server and Telegram.'**
  String get caregiverPrivacyNotice;

  /// No description provided for @teamStatusInProgress.
  ///
  /// In en, this message translates to:
  /// **'Working on it'**
  String get teamStatusInProgress;

  /// No description provided for @teamStatusSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Waiting for approval'**
  String get teamStatusSubmitted;

  /// No description provided for @teamStatusApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get teamStatusApproved;

  /// No description provided for @teamStatusReturned.
  ///
  /// In en, this message translates to:
  /// **'Sent back'**
  String get teamStatusReturned;

  /// No description provided for @teamNeedsReport.
  ///
  /// In en, this message translates to:
  /// **'Report needed'**
  String get teamNeedsReport;

  /// No description provided for @teamSubmit.
  ///
  /// In en, this message translates to:
  /// **'Send report'**
  String get teamSubmit;

  /// No description provided for @teamReport.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get teamReport;

  /// No description provided for @teamReportHint.
  ///
  /// In en, this message translates to:
  /// **'What did you do? Anything to flag?'**
  String get teamReportHint;

  /// No description provided for @teamApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get teamApprove;

  /// No description provided for @teamApproveHint.
  ///
  /// In en, this message translates to:
  /// **'Comment (optional)'**
  String get teamApproveHint;

  /// No description provided for @teamSendBack.
  ///
  /// In en, this message translates to:
  /// **'Send back'**
  String get teamSendBack;

  /// No description provided for @teamSendBackHint.
  ///
  /// In en, this message translates to:
  /// **'What needs fixing?'**
  String get teamSendBackHint;

  /// No description provided for @teamToReview.
  ///
  /// In en, this message translates to:
  /// **'To review'**
  String get teamToReview;

  /// No description provided for @teamWithdraw.
  ///
  /// In en, this message translates to:
  /// **'Take back'**
  String get teamWithdraw;

  /// No description provided for @teamUndoDecline.
  ///
  /// In en, this message translates to:
  /// **'Accept after all'**
  String get teamUndoDecline;

  /// No description provided for @teamChecklist.
  ///
  /// In en, this message translates to:
  /// **'Checklist'**
  String get teamChecklist;

  /// No description provided for @teamChecklistHint.
  ///
  /// In en, this message translates to:
  /// **'Steps, one per line (optional)'**
  String get teamChecklistHint;

  /// No description provided for @teamPhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get teamPhotos;

  /// No description provided for @teamAddPhoto.
  ///
  /// In en, this message translates to:
  /// **'Add photo'**
  String get teamAddPhoto;

  /// No description provided for @teamCamera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get teamCamera;

  /// No description provided for @teamGallery.
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get teamGallery;

  /// No description provided for @teamPhotoFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t upload the photo. Check your connection and try again.'**
  String get teamPhotoFailed;

  /// No description provided for @teamPhotoNeedsServer.
  ///
  /// In en, this message translates to:
  /// **'Photos need a connection to the server.'**
  String get teamPhotoNeedsServer;

  /// No description provided for @teamRoleOwner.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get teamRoleOwner;

  /// No description provided for @teamRoleAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get teamRoleAdmin;

  /// No description provided for @teamInvited.
  ///
  /// In en, this message translates to:
  /// **'Invited'**
  String get teamInvited;

  /// No description provided for @teamStatInReview.
  ///
  /// In en, this message translates to:
  /// **'In review'**
  String get teamStatInReview;

  /// No description provided for @teamConsole.
  ///
  /// In en, this message translates to:
  /// **'Web console'**
  String get teamConsole;

  /// No description provided for @teamConsoleBody.
  ///
  /// In en, this message translates to:
  /// **'Add people by email, set roles and departments, plan work in the task pool and see the audit log.'**
  String get teamConsoleBody;

  /// No description provided for @teamChecklistProgress.
  ///
  /// In en, this message translates to:
  /// **'{done}/{total} steps'**
  String teamChecklistProgress(int done, int total);

  /// No description provided for @teamReturnedBy.
  ///
  /// In en, this message translates to:
  /// **'Sent back by {name}'**
  String teamReturnedBy(String name);

  /// No description provided for @teamApprovedBy.
  ///
  /// In en, this message translates to:
  /// **'Approved by {name}'**
  String teamApprovedBy(String name);

  /// No description provided for @teamSentMany.
  ///
  /// In en, this message translates to:
  /// **'Sent to {count} people'**
  String teamSentMany(int count);

  /// No description provided for @teamNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'You can\'t do that in this team.'**
  String get teamNotAllowed;

  /// No description provided for @teamChanged.
  ///
  /// In en, this message translates to:
  /// **'This task changed meanwhile. Pull down to refresh.'**
  String get teamChanged;

  /// No description provided for @plansTitle.
  ///
  /// In en, this message translates to:
  /// **'Goals & special days'**
  String get plansTitle;

  /// No description provided for @plansSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Weekly, monthly & special days'**
  String get plansSummaryTitle;

  /// No description provided for @plansSummaryBody.
  ///
  /// In en, this message translates to:
  /// **'Check off week and month goals, and remember birthdays or anniversaries.'**
  String get plansSummaryBody;

  /// No description provided for @plansTabWeek.
  ///
  /// In en, this message translates to:
  /// **'Week'**
  String get plansTabWeek;

  /// No description provided for @plansTabMonth.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get plansTabMonth;

  /// No description provided for @plansTabSpecialDays.
  ///
  /// In en, this message translates to:
  /// **'Special days'**
  String get plansTabSpecialDays;

  /// No description provided for @goalsWeekTitle.
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get goalsWeekTitle;

  /// No description provided for @goalsMonthTitle.
  ///
  /// In en, this message translates to:
  /// **'This month'**
  String get goalsMonthTitle;

  /// No description provided for @goalsAddHint.
  ///
  /// In en, this message translates to:
  /// **'Add something to achieve…'**
  String get goalsAddHint;

  /// No description provided for @goalsAdd.
  ///
  /// In en, this message translates to:
  /// **'Add goal'**
  String get goalsAdd;

  /// No description provided for @goalsEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit goal'**
  String get goalsEdit;

  /// No description provided for @goalsTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Goal'**
  String get goalsTitleLabel;

  /// No description provided for @goalsEmptyWeekTitle.
  ///
  /// In en, this message translates to:
  /// **'No goals for this week'**
  String get goalsEmptyWeekTitle;

  /// No description provided for @goalsEmptyWeekBody.
  ///
  /// In en, this message translates to:
  /// **'List the key things you want to achieve this week and check them off anytime.'**
  String get goalsEmptyWeekBody;

  /// No description provided for @goalsEmptyMonthTitle.
  ///
  /// In en, this message translates to:
  /// **'No goals for this month'**
  String get goalsEmptyMonthTitle;

  /// No description provided for @goalsEmptyMonthBody.
  ///
  /// In en, this message translates to:
  /// **'Set bigger monthly milestones separate from your daily tasks.'**
  String get goalsEmptyMonthBody;

  /// No description provided for @goalsProgress.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} achieved'**
  String goalsProgress(int done, int total);

  /// No description provided for @goalsOpenSection.
  ///
  /// In en, this message translates to:
  /// **'To achieve'**
  String get goalsOpenSection;

  /// No description provided for @goalsDoneSection.
  ///
  /// In en, this message translates to:
  /// **'Achieved'**
  String get goalsDoneSection;

  /// No description provided for @specialDayNew.
  ///
  /// In en, this message translates to:
  /// **'Add special day'**
  String get specialDayNew;

  /// No description provided for @specialDayEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit special day'**
  String get specialDayEdit;

  /// No description provided for @specialDayTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Title (e.g. Mom\'s birthday)'**
  String get specialDayTitleLabel;

  /// No description provided for @specialDayKindBirthday.
  ///
  /// In en, this message translates to:
  /// **'Birthday'**
  String get specialDayKindBirthday;

  /// No description provided for @specialDayKindAnniversary.
  ///
  /// In en, this message translates to:
  /// **'Anniversary'**
  String get specialDayKindAnniversary;

  /// No description provided for @specialDayKindOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get specialDayKindOther;

  /// No description provided for @specialDayDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get specialDayDate;

  /// No description provided for @specialDayMonth.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get specialDayMonth;

  /// No description provided for @specialDayDay.
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get specialDayDay;

  /// No description provided for @specialDayYearOptional.
  ///
  /// In en, this message translates to:
  /// **'Year (optional, for age/years)'**
  String get specialDayYearOptional;

  /// No description provided for @specialDayRemindLabel.
  ///
  /// In en, this message translates to:
  /// **'Remind me'**
  String get specialDayRemindLabel;

  /// No description provided for @specialDayRemindOnDay.
  ///
  /// In en, this message translates to:
  /// **'On the day'**
  String get specialDayRemindOnDay;

  /// No description provided for @specialDayRemindBefore.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day before} other{{days} days before}}'**
  String specialDayRemindBefore(int days);

  /// No description provided for @specialDayRemindTime.
  ///
  /// In en, this message translates to:
  /// **'Reminder time'**
  String get specialDayRemindTime;

  /// No description provided for @specialDayEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No special days yet'**
  String get specialDayEmptyTitle;

  /// No description provided for @specialDayEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Save birthdays, anniversaries and yearly dates so you never forget them.'**
  String get specialDayEmptyBody;

  /// No description provided for @specialDayToday.
  ///
  /// In en, this message translates to:
  /// **'Today!'**
  String get specialDayToday;

  /// No description provided for @specialDayTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get specialDayTomorrow;

  /// No description provided for @specialDayInDays.
  ///
  /// In en, this message translates to:
  /// **'In {days} days'**
  String specialDayInDays(int days);

  /// No description provided for @specialDayTurns.
  ///
  /// In en, this message translates to:
  /// **'Turns {years}'**
  String specialDayTurns(int years);

  /// No description provided for @specialDayAnniversaryYear.
  ///
  /// In en, this message translates to:
  /// **'{years} yr anniversary'**
  String specialDayAnniversaryYear(int years);

  /// No description provided for @specialDayOtherYear.
  ///
  /// In en, this message translates to:
  /// **'Year {years}'**
  String specialDayOtherYear(int years);

  /// No description provided for @recapTitle.
  ///
  /// In en, this message translates to:
  /// **'Monthly achievements'**
  String get recapTitle;

  /// No description provided for @recapMonthlyLabel.
  ///
  /// In en, this message translates to:
  /// **'Monthly wrap'**
  String get recapMonthlyLabel;

  /// No description provided for @recapCardTitle.
  ///
  /// In en, this message translates to:
  /// **'{month} achievements'**
  String recapCardTitle(String month);

  /// No description provided for @recapEndOfMonthTitle.
  ///
  /// In en, this message translates to:
  /// **'{month} wrap is ready!'**
  String recapEndOfMonthTitle(String month);

  /// No description provided for @recapCardSummary.
  ///
  /// In en, this message translates to:
  /// **'{done} tasks done · {streak}-day best streak'**
  String recapCardSummary(int done, int streak);

  /// No description provided for @recapCardEmpty.
  ///
  /// In en, this message translates to:
  /// **'Preview and share your monthly story card.'**
  String get recapCardEmpty;

  /// No description provided for @recapShareShort.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get recapShareShort;

  /// No description provided for @recapShare.
  ///
  /// In en, this message translates to:
  /// **'Share story'**
  String get recapShare;

  /// No description provided for @recapDownload.
  ///
  /// In en, this message translates to:
  /// **'Download PNG'**
  String get recapDownload;

  /// No description provided for @recapSaved.
  ///
  /// In en, this message translates to:
  /// **'Image saved'**
  String get recapSaved;

  /// No description provided for @recapShareCaption.
  ///
  /// In en, this message translates to:
  /// **'My monthly achievements tracked with Trackie.'**
  String get recapShareCaption;

  /// No description provided for @recapTasksDone.
  ///
  /// In en, this message translates to:
  /// **'{count} tasks completed'**
  String recapTasksDone(int count);

  /// No description provided for @recapActiveDays.
  ///
  /// In en, this message translates to:
  /// **'{days} active days'**
  String recapActiveDays(int days);

  /// No description provided for @recapFocusTime.
  ///
  /// In en, this message translates to:
  /// **'Focus time'**
  String get recapFocusTime;

  /// No description provided for @recapMonthlyGoals.
  ///
  /// In en, this message translates to:
  /// **'Monthly goals'**
  String get recapMonthlyGoals;

  /// No description provided for @recapTopCategory.
  ///
  /// In en, this message translates to:
  /// **'Top category'**
  String get recapTopCategory;

  /// No description provided for @recapBadgeStrong.
  ///
  /// In en, this message translates to:
  /// **'Strong finish'**
  String get recapBadgeStrong;

  /// No description provided for @recapBadgeStreak.
  ///
  /// In en, this message translates to:
  /// **'7-day streak'**
  String get recapBadgeStreak;

  /// No description provided for @recapBadgeGoals.
  ///
  /// In en, this message translates to:
  /// **'Goal crusher'**
  String get recapBadgeGoals;

  /// No description provided for @recapBadgeFocus.
  ///
  /// In en, this message translates to:
  /// **'Deep focus'**
  String get recapBadgeFocus;

  /// No description provided for @recapBadgeConsistent.
  ///
  /// In en, this message translates to:
  /// **'Consistent'**
  String get recapBadgeConsistent;

  /// No description provided for @recapFooterTitle.
  ///
  /// In en, this message translates to:
  /// **'Made with Trackie'**
  String get recapFooterTitle;

  /// No description provided for @recapFooterSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Daily tasks · Goals · Reminders'**
  String get recapFooterSubtitle;

  /// No description provided for @settingDualCalendar.
  ///
  /// In en, this message translates to:
  /// **'Show both calendars'**
  String get settingDualCalendar;

  /// No description provided for @settingDualCalendarBody.
  ///
  /// In en, this message translates to:
  /// **'Display Ethiopian and Gregorian dates together in Calendar.'**
  String get settingDualCalendarBody;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['am', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'am':
      return AppLocalizationsAm();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

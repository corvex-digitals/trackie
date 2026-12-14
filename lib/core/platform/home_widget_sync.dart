import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../features/tasks/data/task_repository.dart';
import '../../features/tasks/domain/scheduling.dart';
import '../database/app_database.dart';
import '../utils/ethiopian_time.dart';

/// What the "Today" home-screen widget shows.
class TodayWidgetData {
  const TodayWidgetData({
    required this.header,
    required this.done,
    required this.total,
    required this.next,
    required this.emptyText,
  });

  final String header;
  final int done;
  final int total;

  /// Up to three upcoming pending tasks: (occurrence id, time, title).
  final List<(String, String, String)> next;
  final String emptyText;

  static const maxRows = 3;

  /// Widget keys, read by `TodayWidgetProvider.kt` and the iOS widget.
  Map<String, String> toMap() => {
        'header': header,
        'progress': total == 0 ? '' : '$done/$total',
        'empty': next.isEmpty ? emptyText : '',
        for (var i = 0; i < maxRows; i++) ...{
          'row${i}_id': i < next.length ? next[i].$1 : '',
          'row${i}_time': i < next.length ? next[i].$2 : '',
          'row${i}_title': i < next.length ? next[i].$3 : '',
        },
      };
}

/// Builds the widget's content from the database. Pure, for tests.
TodayWidgetData buildTodayWidgetData(
  List<OccurrenceView> today, {
  required User? user,
  required DateTime nowUtc,
  required tz.Location location,
}) {
  final amharic = user?.language == 'am';
  final ethiopianClock = user?.clockStyle == 'ethiopian';
  String time(DateTime utc) {
    final local = tz.TZDateTime.from(utc, location);
    if (ethiopianClock) {
      return EthiopianTime.fromMinuteOfDay(local.hour * 60 + local.minute)
          .format(amharic: amharic);
    }
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  final tracked = today.where((o) => !o.isProjected).toList();
  final next = tracked
      .where((o) =>
          o.status == OccurrenceStatus.pending &&
          o.occurrence.scheduledEnd.isAfter(nowUtc))
      .take(TodayWidgetData.maxRows)
      .map((o) => (
            o.occurrence.id,
            o.task.isAllDay ? '' : time(o.occurrence.scheduledStart),
            o.task.title,
          ))
      .toList();
  return TodayWidgetData(
    header: amharic ? 'ዛሬ' : 'Today',
    done: tracked.where((o) => o.status == OccurrenceStatus.done).length,
    total: tracked.length,
    next: next,
    emptyText: amharic ? 'ሌላ የታቀደ ነገር የለም' : 'Nothing else planned',
  );
}

/// Pushes today's progress and next tasks to the home-screen widget after
/// every change, from whichever isolate made it (the app, a notification
/// button, or the background job).
class HomeWidgetSync {
  HomeWidgetSync(this._db, this._tasks);

  final AppDatabase _db;
  final TaskRepository _tasks;

  static const androidProvider = 'com.trackie.trackie.TodayWidgetProvider';
  static const iosKind = 'TrackieTodayWidget';
  static const iosAppGroup = 'group.com.trackie.trackie';

  /// Prefix of the link a tapped widget row opens: `trackie://occurrence/<id>`.
  static const linkHost = 'occurrence';

  static bool get _supported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> refresh() async {
    if (!_supported) return;
    try {
      final user = await (_db.select(_db.users)..limit(1)).getSingleOrNull();
      if (user == null) return;
      final location = tz.getLocation(user.timezone);
      final nowUtc = DateTime.now().toUtc();
      final today = localDateOf(nowUtc, location);
      final items = await _tasks.watchDay(today, location).first;
      final data = buildTodayWidgetData(items,
          user: user, nowUtc: nowUtc, location: location);
      if (Platform.isIOS) await HomeWidget.setAppGroupId(iosAppGroup);
      for (final e in data.toMap().entries) {
        await HomeWidget.saveWidgetData<String>(e.key, e.value);
      }
      await HomeWidget.saveWidgetData<String>('day', today.toIso());
      await HomeWidget.updateWidget(
          qualifiedAndroidName: androidProvider, iOSName: iosKind);
    } catch (e) {
      // No widget placed, or no App Group on iOS: nothing to update.
      debugPrint('Home widget not updated: $e');
    }
  }

  /// The occurrence id in a link opened from the widget, if any.
  static String? occurrenceIdFrom(Uri? uri) {
    if (uri == null || uri.host != linkHost) return null;
    final id = uri.pathSegments.firstOrNull;
    return id == null || id.isEmpty ? null : id;
  }
}

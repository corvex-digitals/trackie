import 'dart:convert';

import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:trackie/app/providers.dart';
import 'package:trackie/core/database/app_database.dart';
import 'package:trackie/core/notifications/reminder_scheduler.dart';
import 'package:trackie/core/server/trackie_server.dart';
import 'package:trackie/features/tasks/data/task_repository.dart';
import 'package:trackie/features/team/data/team_client.dart';
import 'package:trackie/features/team/data/team_service.dart';
import 'package:trackie/features/team/presentation/assignment_sheet.dart';
import 'package:trackie/l10n/app_localizations.dart';

import '../../support/fake_notification_gateway.dart';

const zone = 'Africa/Addis_Ababa';

/// A server that is never reachable: changes stay queued on the phone.
class _Offline implements TeamClient {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      Future<Never>.error(const RelayException('offline'));
}

void main() {
  setUpAll(tzdata.initializeTimeZones);

  late AppDatabase db;
  late TeamService service;

  Future<void> seed({required String role, required String status, String? report}) async {
    await db.into(db.teams).insert(TeamsCompanion.insert(
        id: 'org', name: 'Bole', role: role, memberId: role == 'member' ? 'm2' : 'm1',
        joinedAt: DateTime.utc(2026, 11, 1)));
    await db.into(db.assignments).insert(AssignmentsCompanion.insert(
          id: 'a1',
          teamId: 'org',
          assigneeId: 'm2',
          assigneeName: 'Bekele',
          creatorName: 'Hana',
          title: 'Count the stock',
          dueDate: '2026-11-03',
          dueMinute: const Value(9 * 60),
          status: status,
          report: Value(report),
          updatedAt: DateTime.utc(2026, 11, 3),
          checklist: Value(jsonEncode([
            {'id': 's1', 'text': 'Shelf A', 'done': true},
            {'id': 's2', 'text': 'Shelf B', 'done': false},
          ])),
        ));
  }

  setUp(() async {
    db = AppDatabase(DatabaseConnection(NativeDatabase.memory(),
        closeStreamsSynchronously: true));
    final gateway = FakeNotificationGateway();
    final tasks = TaskRepository(db, ReminderScheduler(db, gateway));
    await tasks.ensureLocalUser(zone);
    service = TeamService(db, _Offline(), tasks, gateway);
  });

  tearDown(() => db.close());

  Widget host() => ProviderScope(
        overrides: [
          teamServiceProvider.overrideWithValue(service),
          taskRepositoryProvider.overrideWithValue(
              TaskRepository(db, ReminderScheduler(db, FakeNotificationGateway()))),
          timezoneProvider.overrideWithValue(zone),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Scaffold(body: AssignmentSheet(assignmentId: 'a1')),
        ),
      );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
  }

  testWidgets('member: checklist, then a report is required to send', (tester) async {
    await tester.runAsync(() => seed(role: 'member', status: 'in_progress'));
    await tester.pumpWidget(host());
    await settle(tester);

    expect(find.text('Count the stock'), findsOneWidget);
    expect(find.text('Working on it'), findsOneWidget);
    expect(find.text('1/2 steps'), findsOneWidget);
    expect(find.text('Add photo'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);

    await tester.tap(find.byKey(const Key('assignment-submit')));
    await settle(tester);
    final send = find.byKey(const Key('team-note-send'));
    expect(tester.widget<FilledButton>(send).onPressed, isNull); // empty report
    await tester.enterText(find.byKey(const Key('team-note-field')), 'Counted 140');
    await tester.pump();
    await tester.tap(send);
    await settle(tester);

    expect(find.text('Waiting for approval'), findsOneWidget);
    expect(find.text('Counted 140'), findsOneWidget);
    expect(find.text('Waiting to send'), findsOneWidget); // offline: queued
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
  });

  testWidgets('admin: a submitted report can be approved or sent back', (tester) async {
    await tester.runAsync(
        () => seed(role: 'admin', status: 'submitted', report: 'Counted 140'));
    await tester.pumpWidget(host());
    await settle(tester);

    expect(find.text('To Bekele'), findsOneWidget);
    expect(find.text('Counted 140'), findsOneWidget);
    expect(find.byKey(const Key('assignment-approve')), findsOneWidget);
    expect(find.byKey(const Key('assignment-send-back')), findsOneWidget);
    expect(find.text('Add photo'), findsNothing); // not theirs to work on

    // Sending back needs a reason.
    await tester.tap(find.byKey(const Key('assignment-send-back')));
    await settle(tester);
    expect(tester.widget<FilledButton>(find.byKey(const Key('team-note-send'))).onPressed,
        isNull);
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
  });
}

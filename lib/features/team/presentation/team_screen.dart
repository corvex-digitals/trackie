import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:url_launcher/url_launcher.dart';

import '../../../app/providers.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/database/app_database.dart';
import '../../../core/server/trackie_server.dart';
import '../../../core/utils/date_display.dart';
import '../../../core/utils/local_date.dart';
import '../../../l10n/app_localizations.dart';
import '../data/team_service.dart';
import 'assign_task_sheet.dart';
import 'assignment_sheet.dart';
import 'team_performance.dart';
import 'team_sign_in.dart';
import 'team_ui.dart';

/// Team mode: set up (create or join), then the admins' board or the
/// member's own list. Used as a tab once in a team, and from Settings.
class TeamScreen extends ConsumerStatefulWidget {
  const TeamScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const TeamScreen()));

  @override
  ConsumerState<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends ConsumerState<TeamScreen>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _busy = false;
  bool _showFinished = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sync();
    // While the screen is open, pick up changes about once a minute.
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _sync());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _sync();
  }

  Future<void> _sync() async {
    final service = ref.read(teamServiceProvider);
    if (!service.available) return;
    try {
      await service.sync();
    } catch (_) {
      // Offline: the screen shows what this phone knows.
    }
  }

  /// Runs a server action with a spinner and a friendly error.
  Future<T?> _run<T>(Future<T> Function() action, {bool joining = false}) async {
    setState(() => _busy = true);
    try {
      return await runTeamAction(context, action, joining: joining);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final service = ref.watch(teamServiceProvider);
    final team = ref.watch(teamProvider).value;
    final account = ref.watch(teamAccountProvider).value;

    final Widget body;
    if (!service.available) {
      body = _Unavailable();
    } else if (account == null) {
      body = TeamSignIn(header: _Explain());
    } else if (team == null) {
      body = _Setup(
        run: _run,
        busy: _busy,
        onCreate: (name, you) =>
            _run(() => service.createTeam(name, displayName: you)),
        onJoin: (code, you) => _run(
            () => service.joinTeam(code, displayName: you),
            joining: true),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: () => _run(service.sync),
        child: team.isAdmin
            ? _AdminView(
                team: team,
                showFinished: _showFinished,
                onShowFinished: (v) => setState(() => _showFinished = v),
                run: _run,
              )
            : _MemberView(team: team, run: _run),
      );
    }

    final manager = team?.isAdmin ?? false;
    return Scaffold(
      appBar: AppBar(
        title: Text(team?.name ?? l.teamTitle),
        actions: [
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2)),
            ),
        ],
      ),
      floatingActionButton: manager
          ? FloatingActionButton.extended(
              heroTag: 'team-assign',
              onPressed: () => AssignTaskSheet.show(context),
              icon: const Icon(Icons.assignment_add),
              label: Text(l.teamAssign),
            )
          : null,
      body: body,
    );
  }
}

// ------------------------------------------------------------------- setup

class _Unavailable extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        _Explain(),
        const SizedBox(height: 12),
        SurfaceCard(
          color: scheme.errorContainer,
          child: Text(l.teamUnavailable,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onErrorContainer)),
        ),
      ],
    );
  }
}

class _Explain extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SurfaceCard(
      color: scheme.secondaryContainer,
      child: Text(AppLocalizations.of(context).teamExplain,
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: scheme.onSecondaryContainer)),
    );
  }
}

class _Setup extends ConsumerWidget {
  const _Setup({
    required this.run,
    required this.busy,
    required this.onCreate,
    required this.onJoin,
  });

  final _Run run;
  final bool busy;
  final Future<void> Function(String name, String you) onCreate;
  final Future<void> Function(String code, String you) onJoin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final you = ref.watch(userProvider).value?.displayName ?? '';

    Future<void> ask({required bool create}) async {
      final result = await showDialog<(String, String)>(
        context: context,
        builder: (_) => _SetupDialog(create: create, initialName: you),
      );
      if (result == null) return;
      if (create) {
        await onCreate(result.$1, result.$2);
      } else {
        await onJoin(result.$1, result.$2);
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        _Explain(),
        const SizedBox(height: 16),
        _ChoiceCard(
          icon: Icons.group_add_rounded,
          title: l.teamCreate,
          body: l.teamCreateBody,
          onTap: busy ? null : () => ask(create: true),
        ),
        const SizedBox(height: 10),
        _ChoiceCard(
          icon: Icons.login_rounded,
          title: l.teamJoin,
          body: l.teamJoinBody,
          onTap: busy ? null : () => ask(create: false),
        ),
        const SizedBox(height: 24),
        _AccountFooter(run: run),
      ],
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Icon(icon, color: theme.colorScheme.primary),
        title: Text(title, style: theme.textTheme.titleMedium),
        subtitle: Text(body),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}

class _SetupDialog extends StatefulWidget {
  const _SetupDialog({required this.create, required this.initialName});

  final bool create;
  final String initialName;

  @override
  State<_SetupDialog> createState() => _SetupDialogState();
}

class _SetupDialogState extends State<_SetupDialog> {
  final _first = TextEditingController();
  late final _you = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _first.dispose();
    _you.dispose();
    super.dispose();
  }

  bool get _valid =>
      _first.text.trim().isNotEmpty && _you.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.create ? l.teamCreate : l.teamJoin),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('team-first-field'),
            controller: _first,
            autofocus: true,
            textCapitalization: widget.create
                ? TextCapitalization.words
                : TextCapitalization.characters,
            decoration: InputDecoration(
                labelText: widget.create ? l.teamName : l.teamCode),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('team-name-field'),
            controller: _you,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: l.teamYourName),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(
          onPressed: _valid
              ? () => Navigator.pop(context, (_first.text, _you.text))
              : null,
          child: Text(widget.create ? l.teamCreate : l.teamJoin),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------- admin

typedef _Run = Future<T?> Function<T>(Future<T> Function() action, {bool joining});

class _AdminView extends ConsumerWidget {
  const _AdminView({
    required this.team,
    required this.showFinished,
    required this.onShowFinished,
    required this.run,
  });

  final TeamRow team;
  final bool showFinished;
  final ValueChanged<bool> onShowFinished;
  final _Run run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final service = ref.read(teamServiceProvider);
    final all = ref.watch(teamAssignmentsProvider).value ?? const [];
    final toReview = [
      for (final a in all)
        if (a.state == AssignmentStatus.submitted) a
    ];
    final open = [for (final a in all) if (a.state.isOpen) a];
    final finished = [for (final a in all) if (a.state.isClosed) a];
    final shown = showFinished ? finished : open;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
      children: [
        _InviteCard(team: team, run: run),
        if (!team.telegramLinked) ...[
          const SizedBox(height: 10),
          _TelegramCard(run: run),
        ],
        if (trackieServerUrl.isNotEmpty) ...[
          const SizedBox(height: 10),
          const _ConsoleCard(),
        ],
        if (toReview.isNotEmpty) ...[
          SectionLabel('${l.teamToReview} · ${toReview.length}'),
          for (final a in toReview)
            _AssignmentCard(
              assignment: a,
              showAssignee: true,
              actions: [
                TextButton(
                  onPressed: () => sendBackWork(context, service, a),
                  child: Text(l.teamSendBack),
                ),
                FilledButton.icon(
                  key: Key('team-approve-${a.id}'),
                  onPressed: () => approveWork(context, service, a),
                  icon: const Icon(Icons.verified_rounded, size: 18),
                  label: Text(l.teamApprove),
                ),
              ],
            ),
        ],
        SectionLabel(l.tabTeam),
        PillToggle<bool>(
          expand: true,
          options: {
            false: '${l.teamOpen} · ${open.length}',
            true: '${l.teamFinished} · ${finished.length}',
          },
          value: showFinished,
          onChanged: onShowFinished,
        ),
        const SizedBox(height: 12),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: EmptyState(
              icon: showFinished
                  ? Icons.task_alt_rounded
                  : Icons.assignment_outlined,
              body: showFinished ? l.teamEmptyFinished : l.teamEmptyManager,
            ),
          ),
        for (final a in shown)
          _AssignmentCard(assignment: a, showAssignee: true, actions: const []),
        TeamPerformance(
          onRemove: (id, name) async {
            final ok = await confirmTeamAction(
                context, l.teamRemoveConfirm(name), l.teamRemove);
            if (ok) await run(() => service.removeMember(id));
          },
        ),
        const SizedBox(height: 24),
        _LeaveButton(team: team, run: run),
        _AccountFooter(run: run),
      ],
    );
  }
}

/// Company-wide management lives in the web console.
class _ConsoleCard extends StatelessWidget {
  const _ConsoleCard();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return GroupedSection(children: [
      SettingRow(
        icon: Icons.dashboard_customize_outlined,
        title: l.teamConsole,
        subtitle: l.teamConsoleBody,
        onTap: () => launchUrl(Uri.parse('$trackieServerUrl/console'),
            mode: LaunchMode.externalApplication),
      ),
    ]);
  }
}

class _InviteCard extends ConsumerWidget {
  const _InviteCard({required this.team, required this.run});

  final TeamRow team;
  final _Run run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final code = team.inviteCode ?? '—';
    return SurfaceCard(
      color: scheme.primaryContainer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.teamCode,
              style: theme.textTheme.labelLarge
                  ?.copyWith(color: scheme.onPrimaryContainer)),
          const SizedBox(height: 4),
          GestureDetector(
            onLongPress: () => Clipboard.setData(ClipboardData(text: code)),
            child: SelectableText(
              code,
              key: const Key('team-invite-code'),
              style: theme.textTheme.headlineMedium?.copyWith(
                color: scheme.onPrimaryContainer,
                fontWeight: FontWeight.w700,
                letterSpacing: 4,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            FilledButton.icon(
              onPressed: team.inviteCode == null
                  ? null
                  : () => SharePlus.instance.share(ShareParams(
                      text: l.teamInviteMessage(team.name, code))),
              icon: const Icon(Icons.share_rounded, size: 18),
              label: Text(l.teamShareInvite),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: () =>
                  run(() => ref.read(teamServiceProvider).rotateInvite()),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(l.teamNewCode),
            ),
          ]),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ member

class _MemberView extends ConsumerWidget {
  const _MemberView({required this.team, required this.run});

  final TeamRow team;
  final _Run run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final service = ref.read(teamServiceProvider);
    final all = ref.watch(teamAssignmentsProvider).value ?? const [];
    final mine = [
      for (final a in all)
        if (a.assigneeId == team.memberId && a.state != AssignmentStatus.cancelled) a
    ];

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        if (!team.telegramLinked) _TelegramCard(run: run),
        SectionLabel(l.teamMyTasks),
        if (mine.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: EmptyState(
                icon: Icons.inbox_outlined, body: l.teamEmptyMember),
          ),
        for (final a in mine)
          _AssignmentCard(
            assignment: a,
            showAssignee: false,
            actions: [
              if (a.state.isOpen)
                FilledButton.icon(
                  key: Key('team-done-${a.id}'),
                  onPressed: () => submitWithReport(context, service, a),
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: Text(l.teamSubmit),
                ),
            ],
          ),
        TeamPerformance(onlyMemberId: team.memberId),
        const SizedBox(height: 24),
        _LeaveButton(team: team, run: run),
        _AccountFooter(run: run),
      ],
    );
  }
}

// ------------------------------------------------------------------ shared

class _AssignmentCard extends ConsumerWidget {
  const _AssignmentCard({
    required this.assignment,
    required this.showAssignee,
    required this.actions,
  });

  final AssignmentRow assignment;
  final bool showAssignee;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final a = assignment;
    final state = a.state;
    final ethiopian =
        ref.watch(userProvider).value?.calendarType == 'ethiopian';
    final location = ref.watch(locationProvider);
    final now = tz.TZDateTime.now(location);
    final due = LocalDate.parse(a.dueDate);
    final today = LocalDate.fromDateTime(now);
    final nowMinute = now.hour * 60 + now.minute;
    final overdue = state.isOpen &&
        (due.compareTo(today) < 0 ||
            (due == today &&
                a.dueMinute != null &&
                a.dueMinute! + a.durationMin < nowMinute));

    final (statusText, statusColor, statusIcon) =
        statusLook(context, state, overdue: overdue);
    final when = [
      formatShortDate(context, due, ethiopian: ethiopian),
      a.dueMinute == null
          ? l.teamAnyTime
          : formatMinuteOfDay(context, a.dueMinute!),
    ].join(' · ');
    final checklist = a.checklistItems;
    final photos = a.photoRefs.length;
    final quote = switch (state) {
      AssignmentStatus.submitted || AssignmentStatus.approved => a.report,
      AssignmentStatus.returned => a.reviewNote,
      AssignmentStatus.declined => a.note,
      _ => null,
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SurfaceCard(
        key: Key('team-card-${a.id}'),
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
        onTap: () => AssignmentSheet.show(context, a.id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Text(a.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      decoration: state == AssignmentStatus.approved
                          ? TextDecoration.lineThrough
                          : null,
                    )),
              ),
              if (a.priority == 'high')
                Padding(
                  padding: const EdgeInsets.only(left: 6, right: 6),
                  child: Icon(Icons.flag_rounded, size: 18, color: scheme.error),
                ),
            ]),
            const SizedBox(height: 4),
            Text(
              showAssignee ? l.teamTo(a.assigneeName) : l.teamFrom(a.creatorName),
              style: theme.textTheme.bodySmall,
            ),
            if (quote != null && quote.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('“$quote”',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(fontStyle: FontStyle.italic)),
            ],
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              Pill(label: statusText, icon: statusIcon, color: statusColor),
              Pill(label: when, icon: Icons.event_rounded),
              if (checklist.isNotEmpty)
                Pill(
                    label: l.teamChecklistProgress(
                        checklist.where((i) => i.done).length, checklist.length),
                    icon: Icons.checklist_rounded),
              if (photos > 0)
                Pill(label: '$photos', icon: Icons.photo_outlined),
              if (a.needsReport && state.isOpen)
                Pill(
                    label: l.teamNeedsReport,
                    icon: Icons.edit_note_rounded,
                    color: scheme.tertiary),
              if (a.hasPendingChanges)
                Pill(
                    label: l.teamWaitingToSend,
                    icon: Icons.cloud_upload_outlined),
            ]),
            if (actions.isNotEmpty)
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                for (final action in actions) ...[
                  const SizedBox(width: 4),
                  action,
                ],
              ])
            else
              const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}

class _TelegramCard extends ConsumerWidget {
  const _TelegramCard({required this.run});

  final _Run run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    return SettingRowCard(
      icon: Icons.send_rounded,
      title: l.teamTelegram,
      subtitle: l.teamTelegramBody,
      onTap: () async {
        final link =
            await run(() => ref.read(teamServiceProvider).telegramLink());
        if (link == null) return;
        await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
      },
    );
  }
}

/// A [SettingRow] on its own card.
class SettingRowCard extends StatelessWidget {
  const SettingRowCard({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GroupedSection(children: [
        SettingRow(
          icon: icon,
          iconColor: const Color(0xFF229ED9),
          title: title,
          subtitle: subtitle,
          onTap: onTap,
        ),
      ]);
}

class _LeaveButton extends ConsumerWidget {
  const _LeaveButton({required this.team, required this.run});

  final TeamRow team;
  final _Run run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    // The owner closes the team; everyone else leaves it.
    final owner = team.isOwner;
    final label = owner ? l.teamDelete : l.teamLeave;
    return Center(
      child: TextButton.icon(
        style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error),
        icon: Icon(owner ? Icons.delete_outline : Icons.logout_rounded),
        label: Text(label),
        onPressed: () async {
          final ok = await confirmTeamAction(
              context,
              owner
                  ? l.teamDeleteConfirm(team.name)
                  : l.teamLeaveConfirm(team.name),
              label);
          if (ok) await run(ref.read(teamServiceProvider).leave);
        },
      ),
    );
  }
}

/// Who is signed in, with sign-out and account deletion.
class _AccountFooter extends ConsumerWidget {
  const _AccountFooter({required this.run});

  final _Run run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final account = ref.watch(teamAccountProvider).value;
    if (account == null) return const SizedBox.shrink();
    final service = ref.read(teamServiceProvider);
    return Column(children: [
      const SizedBox(height: 8),
      Text(l.teamSignedInAs(account.email),
          textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
      Wrap(alignment: WrapAlignment.center, children: [
        TextButton(
          onPressed: () async {
            final ok = await confirmTeamAction(context,
                l.teamSignOutConfirm(account.email), l.teamSignOut);
            if (ok) await run(service.signOut);
          },
          child: Text(l.teamSignOut),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
          onPressed: () async {
            final ok = await confirmTeamAction(context,
                l.teamDeleteAccountConfirm(account.email), l.teamDeleteAccount);
            if (ok) await run(service.deleteAccount);
          },
          child: Text(l.teamDeleteAccount),
        ),
      ]),
    ]);
  }
}

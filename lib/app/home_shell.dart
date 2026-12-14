import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/calendar/presentation/calendar_screen.dart';
import '../features/insights/presentation/insights_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/team/presentation/team_screen.dart';
import '../features/today/presentation/today_screen.dart';
import '../l10n/app_localizations.dart';
import 'providers.dart';

/// Bottom navigation with four tabs (section 8), plus Team while this
/// phone is in a team. Today and Calendar carry their own add button, so
/// it creates the task on the day being viewed.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final inTeam = ref.watch(teamProvider).value != null;
    // Joining or leaving adds or removes the Team tab before Settings;
    // stay on the tab the user was looking at.
    ref.listen(teamProvider.select((t) => t.value != null), (was, now) {
      if (was == now) return;
      final settingsWas = was == true ? 4 : 3;
      if (_index == settingsWas) setState(() => _index = now ? 4 : 3);
      if (!now && _index > 3) setState(() => _index = 3);
    });
    final tabs = [
      const TodayScreen(),
      const CalendarScreen(),
      const InsightsScreen(),
      if (inTeam) const TeamScreen(),
      const SettingsScreen(),
    ];
    final index = _index.clamp(0, tabs.length - 1);
    return Scaffold(
      body: IndexedStack(index: index, children: tabs),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
        child: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (i) {
            HapticFeedback.selectionClick();
            setState(() => _index = i);
          },
          destinations: [
            NavigationDestination(
                icon: const Icon(Icons.wb_sunny_outlined),
                selectedIcon: const Icon(Icons.wb_sunny_rounded),
                label: l.tabToday),
            NavigationDestination(
                icon: const Icon(Icons.calendar_month_outlined),
                selectedIcon: const Icon(Icons.calendar_month_rounded),
                label: l.tabCalendar),
            NavigationDestination(
                icon: const Icon(Icons.insights_outlined),
                selectedIcon: const Icon(Icons.insights_rounded),
                label: l.tabInsights),
            if (inTeam)
              NavigationDestination(
                  icon: const Icon(Icons.groups_outlined),
                  selectedIcon: const Icon(Icons.groups_rounded),
                  label: l.tabTeam),
            NavigationDestination(
                icon: const Icon(Icons.tune_outlined),
                selectedIcon: const Icon(Icons.tune_rounded),
                label: l.tabSettings),
          ],
        ),
      ),
    );
  }
}

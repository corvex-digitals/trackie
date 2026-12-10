import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/ui/widgets.dart';
import '../../../l10n/app_localizations.dart';
import '../../settings/presentation/reminder_health_panel.dart';

/// First launch (section 8): language and calendar, then the permissions
/// reminders depend on, with battery guidance on Android. Sign-in is a
/// version 2 feature (FR-02).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pages = PageController();
  int _page = 0;
  bool _finishing = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int page) {
    setState(() => _page = page);
    _pages.animateToPage(page,
        duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  Future<void> _finish() async {
    setState(() => _finishing = true);
    final user = ref.read(userProvider).value;
    await ref.read(categoryRepositoryProvider).seedDefaults(user?.language ?? 'en');
    await ref.read(settingsRepositoryProvider).completeOnboarding();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final user = ref.watch(userProvider).value;
    final settings = ref.read(settingsRepositoryProvider);
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    Widget hero(IconData icon) => Center(
          child: Container(
            width: 132,
            height: 132,
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.5),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: scheme.primary.withValues(alpha: 0.35),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Icon(icon, size: 44, color: scheme.onPrimary),
            ),
          ),
        );

    final welcome = ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      children: [
        hero(Icons.wb_sunny_rounded),
        const SizedBox(height: 28),
        Text(l.onboardingWelcomeTitle, style: theme.textTheme.headlineLarge),
        const SizedBox(height: 10),
        Text(l.onboardingWelcomeBody,
            style: theme.textTheme.bodyLarge
                ?.copyWith(color: scheme.onSurfaceVariant)),
        SectionLabel(l.settingLanguage, padding: const EdgeInsets.fromLTRB(2, 28, 2, 10)),
        Row(children: [
          Expanded(
            child: _ChoiceCard(
              label: 'English',
              selected: user.language == 'en',
              onTap: () => settings.setLanguage('en'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _ChoiceCard(
              label: 'አማርኛ',
              selected: user.language == 'am',
              onTap: () => settings.setLanguage('am'),
            ),
          ),
        ]),
        SectionLabel(l.settingCalendar, padding: const EdgeInsets.fromLTRB(2, 22, 2, 10)),
        Row(children: [
          Expanded(
            child: _ChoiceCard(
              label: l.calendarGregorian,
              selected: user.calendarType == 'gregorian',
              onTap: () => settings.setCalendarType('gregorian'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _ChoiceCard(
              label: l.calendarEthiopian,
              selected: user.calendarType == 'ethiopian',
              onTap: () => settings.setCalendarType('ethiopian'),
            ),
          ),
        ]),
      ],
    );

    final reminders = ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      children: [
        hero(Icons.notifications_active_rounded),
        const SizedBox(height: 28),
        Text(l.onboardingRemindersTitle, style: theme.textTheme.headlineLarge),
        const SizedBox(height: 10),
        Text(l.onboardingRemindersBody,
            style: theme.textTheme.bodyLarge
                ?.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 20),
        const ReminderHealthPanel(),
      ],
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Row(children: [
                for (var i = 0; i < 2; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.only(right: 6),
                    width: i == _page ? 28 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _page ? scheme.primary : scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ]),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                physics: const NeverScrollableScrollPhysics(),
                children: [welcome, reminders],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: Row(
                children: [
                  if (_page > 0) ...[
                    OutlinedButton(onPressed: () => _go(0), child: Text(l.back)),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: _finishing
                          ? null
                          : _page == 0
                              ? () => _go(1)
                              : _finish,
                      child: Text(_page == 0 ? l.continueButton : l.getStarted),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A large selectable option with a check when chosen.
class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
            child: Row(children: [
              Expanded(
                child: Text(label,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: selected ? scheme.onPrimaryContainer : null,
                    )),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: selected
                    ? Icon(Icons.check_circle_rounded,
                        key: const ValueKey(true), color: scheme.primary)
                    : Icon(Icons.circle_outlined,
                        key: const ValueKey(false), color: scheme.outline),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

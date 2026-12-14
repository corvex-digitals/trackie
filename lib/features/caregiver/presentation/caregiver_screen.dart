import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/providers.dart';
import '../../../app/ui/privacy_link.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/database/app_database.dart';
import '../../../l10n/app_localizations.dart';
import '../data/caregiver_relay.dart';

/// Caregivers who get a Telegram message when a flagged task is missed.
class CaregiverScreen extends ConsumerStatefulWidget {
  const CaregiverScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const CaregiverScreen()));

  @override
  ConsumerState<CaregiverScreen> createState() => _CaregiverScreenState();
}

class _CaregiverScreenState extends ConsumerState<CaregiverScreen>
    with WidgetsBindingObserver {
  late final _name = TextEditingController(
      text: ref.read(userProvider).value?.displayName ?? '');
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _name.dispose();
    super.dispose();
  }

  // Back from Telegram after sharing the link: see if they connected.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() => ref.read(caregiverServiceProvider).refreshLinks();

  Future<void> _share(CaregiverContact contact) async {
    final link = contact.pairingLink;
    if (link == null) return;
    final l = AppLocalizations.of(context);
    await SharePlus.instance.share(
        ShareParams(text: l.caregiverInvite(contact.name, link)));
  }

  Future<void> _add() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.caregiverAdd),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: l.caregiverNameHint),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: Text(l.caregiverAdd)),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final contact =
          await ref.read(caregiverServiceProvider).addContact(name);
      if (mounted) await _share(contact);
    } on RelayException {
      messenger.showSnackBar(SnackBar(content: Text(l.caregiverOffline)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final service = ref.watch(caregiverServiceProvider);
    final contacts = ref.watch(caregiverContactsProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(title: Text(l.caregiverTitle)),
      floatingActionButton: service.available
          ? FloatingActionButton.extended(
              heroTag: 'caregiver-fab',
              onPressed: _busy ? null : _add,
              icon: _busy
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.person_add_alt_1_rounded),
              label: Text(l.caregiverAdd),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
        children: [
          SurfaceCard(
            color: scheme.secondaryContainer,
            child: Text(l.caregiverExplain,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSecondaryContainer)),
          ),
          if (!service.available) ...[
            const SizedBox(height: 12),
            SurfaceCard(
              color: scheme.errorContainer,
              child: Text(l.caregiverUnavailable,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: scheme.onErrorContainer)),
            ),
          ] else ...[
            PrivacyNotice(l.caregiverPrivacyNotice),
            SectionLabel(l.caregiverYourName),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              onChanged: (v) =>
                  ref.read(caregiverServiceProvider).setDisplayName(v),
            ),
            SectionLabel(l.caregiverTitle),
            for (final c in contacts)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SurfaceCard(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(
                          c.linked
                              ? Icons.check_circle_rounded
                              : Icons.hourglass_top_rounded,
                          color: c.linked ? scheme.secondary : scheme.outline,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.name, style: theme.textTheme.titleMedium),
                              Text(
                                c.linked
                                    ? l.caregiverConnected
                                    : l.caregiverWaiting,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ]),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (!c.linked && c.pairingLink != null)
                            TextButton.icon(
                              onPressed: () => _share(c),
                              icon: const Icon(Icons.send_rounded, size: 18),
                              label: Text(l.caregiverSendLink),
                            ),
                          TextButton(
                            style: TextButton.styleFrom(
                                foregroundColor: scheme.error),
                            onPressed: () => ref
                                .read(caregiverServiceProvider)
                                .removeContact(c),
                            child: Text(l.caregiverRemove),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

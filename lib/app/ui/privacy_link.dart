import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/server/trackie_server.dart';
import '../../l10n/app_localizations.dart';

/// Opens the privacy policy in the browser.
Future<void> openPrivacyPolicy() => launchUrl(Uri.parse(trackiePrivacyUrl),
    mode: LaunchMode.externalApplication);

/// A short note on what an online feature sends, with a link to the policy.
class PrivacyNotice extends StatelessWidget {
  const PrivacyNotice(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.privacy_tip_outlined, size: 16, color: style?.color),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(text, style: style),
              if (trackiePrivacyUrl.isNotEmpty)
                InkWell(
                  onTap: openPrivacyPolicy,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(AppLocalizations.of(context).privacyPolicy,
                        style: style?.copyWith(
                            color: theme.colorScheme.primary,
                            decoration: TextDecoration.underline)),
                  ),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../l10n/generated/app_localizations.dart';

/// Opaque privacy screen shown when Kitsu transitions to inactive/background
/// (Recent Apps switcher) so feed artwork and viewer media are hidden.
class PrivacyRecentsCurtain extends StatelessWidget {
  const PrivacyRecentsCurtain({
    super.key,
    required this.appLockEnabled,
  });

  final bool appLockEnabled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    return ColoredBox(
      key: const Key('privacy-recents-curtain'),
      color: colors.surface,
      child: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 34,
                backgroundColor: colors.primaryContainer,
                child: Icon(
                  appLockEnabled
                      ? Icons.lock_rounded
                      : Icons.visibility_off_rounded,
                  size: 34,
                  color: colors.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                appLockEnabled ? l.privacyLockTitle : l.appTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../search/search.dart';
import '../models/kitsu_settings_models.dart';
import '../providers/settings_providers.dart';

/// The global editor shows only conflicts. In the feed, also explain
/// inherited values before the user creates a profile override.
class FeedSettingSource extends ConsumerWidget {
  const FeedSettingSource(this.field,
      {super.key, required this.profile, this.globalEditor = false});

  final FeedSettingField field;
  final ProfileWithServer? profile;
  final bool globalEditor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = profile;
    if (active == null) return const SizedBox.shrink();
    final id = active.profile.id;
    final layers = ref.watch(settingsLayersProvider(id)).valueOrNull;
    final global =
        ref.watch(kitsuSettingsControllerProvider).valueOrNull?.feedConfig;
    if (layers == null || global == null) return const SizedBox.shrink();
    const resolver = SettingsInheritanceResolver();
    final source = resolver.feedSource(field,
        profile: layers.profile, server: layers.server);
    if (globalEditor && source == SettingsValueSource.global) {
      return const SizedBox.shrink();
    }
    final l = AppLocalizations.of(context);
    String display(FeedViewConfig config) => switch (field) {
          FeedSettingField.layoutType =>
            config.layoutType == FeedLayoutType.grid
                ? l.settingsGrid
                : l.settingsMasonry,
          FeedSettingField.columnCount => config.columnCount.toString(),
          FeedSettingField.hideBookmarked =>
            config.hideBookmarked ? l.settingOn : l.settingOff,
          FeedSettingField.hideViewed =>
            config.hideViewed ? l.settingOn : l.settingOff,
          _ => throw ArgumentError.value(field),
        };
    final site = resolver.resolveFeed(global: global, server: layers.server);
    final value = display(layers.profile.feed.applyTo(site));
    final resetLabel = source == SettingsValueSource.server
        ? l.feedResetServer(display(global))
        : layers.server.feed.isOverridden(field)
            ? l.feedUseSite(display(site))
            : l.feedUseGlobal(display(global));
    final label = switch (source) {
      SettingsValueSource.profile => l.feedProfileValue(value),
      SettingsValueSource.server => l.feedServerValue(value),
      SettingsValueSource.global => l.feedDefaultValue(value),
    };
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(globalEditor ? 68 : 4, 2, 8, 6),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(label,
                  style: theme.textTheme.labelMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              if (source != SettingsValueSource.global)
                TextButton.icon(
                  key: ValueKey('inherit-${field.name}'),
                  icon: const Icon(Icons.undo_rounded, size: 18),
                  label: Text(resetLabel),
                  onPressed: () async {
                    final store = ref.read(settingsOverrideStoreProvider);
                    try {
                      if (source == SettingsValueSource.profile) {
                        await store.updateProfile(
                            id, (layer) => layer.resetFeed(field));
                      } else {
                        final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                                    content: Text(l.feedResetServerConfirm(
                                        display(global))),
                                    actions: [
                                      TextButton(
                                          onPressed: () =>
                                              Navigator.pop(context, false),
                                          child: Text(l.actionCancel)),
                                      FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(context, true),
                                          child: Text(resetLabel)),
                                    ]));
                        if (confirmed == true && context.mounted) {
                          await store.updateServer(active.server.id,
                              (layer) => layer.resetFeed(field));
                        }
                      }
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l.errorStorage)));
                      }
                    }
                  },
                ),
            ]),
      ),
    );
  }
}

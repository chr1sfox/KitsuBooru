import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/dynamic_color_service.dart';
import '../../../app/theme/kitsu_theme.dart';
import '../../../core/security/site_verification_service.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../privacy/privacy.dart';
import '../../downloads/presentation/filename_template_editor.dart';
import '../../downloads/providers/download_queue_provider.dart';
import 'device_qa_labels.dart';
import 'feed_setting_source.dart';
import '../../search/models/search_models.dart' show ProfileWithServer;
import '../models/kitsu_settings_models.dart';
import '../providers/settings_providers.dart';

/// Route-boundary localization contract. Wave 2 maps every value to en/ru
/// AppLocalizations; enum names are identifiers, never display fallbacks.
enum SettingsText {
  title,
  appearance,
  theme,
  system,
  light,
  dark,
  amoled,
  palette,
  foxOrange,
  sunsetCoral,
  amberGold,
  crimsonFox,
  language,
  russian,
  english,
  reduceAnimations,
  feed,
  layout,
  masonry,
  grid,
  columns,
  hideBookmarked,
  hideViewed,
  showMediaBadges,
  viewer,
  defaultQuality,
  sample,
  original,
  swipeDirection,
  horizontal,
  vertical,
  autoplayVideo,
  muteVideoByDefault,
  showOverlayInitially,
  downloads,
  subfolder,
  separateFolderPerProfile,
  filenameTemplate,
  skipExisting,
  wifiOnly,
  sidecarMetadata,
  none,
  json,
  txt,
  dataAndStorage,
  diskCacheSize,
  diskCacheLimit,
  clearImageCache,
  ramCacheLimit,
  quickLinks,
  manageSitesAndProfiles,
  blacklists,
  backupImport,
  about,
  applicationName,
  save,
  cancel,
  retry,
  loadError,
  saveError,
  cacheError,
  cacheCleared,
}

class SettingsLabels {
  const SettingsLabels({required this.text, required this.formatBytes});
  final String Function(SettingsText key) text;
  final String Function(int bytes) formatBytes;
  String operator [](SettingsText key) => text(key);
}

/// Global settings only. Effective per-profile values and override/reset
/// helpers are exported separately for the server/profile editors.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({
    super.key,
    required this.labels,
    this.activeProfile,
    this.onManageSitesAndProfiles,
    this.onBlacklists,
    this.onBackupImport,
    this.onKitsuBackup,
    this.onAbout,
  });
  final SettingsLabels labels;
  final ProfileWithServer? activeProfile;
  final VoidCallback? onManageSitesAndProfiles;
  final VoidCallback? onBlacklists;
  final VoidCallback? onBackupImport;
  final VoidCallback? onKitsuBackup;
  final VoidCallback? onAbout;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  static const _tilePadding = EdgeInsets.symmetric(horizontal: 16, vertical: 6);

  late Future<int?> _cacheBytes;
  bool _clearing = false;
  bool _choosingFolder = false;
  final _swatchColors = <(KitsuColorPalette, Brightness), Color>{};
  SettingsLabels get l => widget.labels;
  AppLocalizations get strings => AppLocalizations.of(context);
  KitsuSettingsController get controller =>
      ref.read(kitsuSettingsControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    _cacheBytes = _readCacheBytes();
  }

  Future<int?> _readCacheBytes() async {
    try {
      return await ref
          .read(storageCacheServiceProvider)
          .approximateDiskCacheBytes();
    } catch (_) {
      return null;
    }
  }

  Future<void> _save(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted) _message(SettingsText.saveError);
    }
  }

  void _message(SettingsText text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(l[text])));

  bool _privacyBusy = false;
  Future<bool> Function()? _settingsBiometricVerifier() {
    final prefs = ref.read(kitsuSettingsControllerProvider).valueOrNull;
    final available = ref.read(biometricsAvailableProvider).valueOrNull == true;
    if (prefs?.biometricUnlockEnabled != true || !available) return null;
    final l = AppLocalizations.of(context);
    final cancelLabel = MaterialLocalizations.of(context).cancelButtonLabel;
    return () =>
        ref.read(appLockControllerProvider.notifier).authenticateWithBiometrics(
              title: l.privacyLockTitle,
              subtitle: l.privacyBiometricReason,
              negativeText: cancelLabel,
            );
  }

  Future<void> _toggleLock(bool enabled) async {
    if (_privacyBusy) return;
    _privacyBusy = true;
    try {
      final service = ref.read(appLockServiceProvider);
      if (enabled) {
        if (!await service.hasPin()) {
          if (!mounted) return;
          final pin = await showPinSetupDialog(context);
          if (pin == null) return;
          await service.setPin(pin);
        }
        await controller.setAppLockEnabled(true);
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(strings.privacyPinSaved)));
        }
      } else {
        if (await service.hasPin()) {
          if (!mounted) return;
          final verified = await showPinVerifyDialog(
            context,
            verifyPin: service.verifyPin,
            verifyPinAttempt: service.verifyPinAttempt,
            verifyBiometric: _settingsBiometricVerifier(),
          );
          if (!verified) return;
        }
        await controller.setAppLockEnabled(false);
        await controller.setBiometricUnlockEnabled(false);
        await controller.setPinRecoveryEnabled(false);
        await service.clearPin();
        ref.read(appLockControllerProvider.notifier).unlockDirect();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(strings.privacyPinDisabled)));
        }
      }
    } catch (_) {
      if (mounted) _message(SettingsText.saveError);
    } finally {
      _privacyBusy = false;
    }
  }

  Future<void> _togglePinRecovery(bool enabled) async {
    if (_privacyBusy) return;
    _privacyBusy = true;
    try {
      final service = ref.read(appLockServiceProvider);
      if (enabled) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(strings.privacyRecoveryWarningDialogTitle),
            content: Text(strings.privacyRecoveryWarningDialogBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child:
                    Text(MaterialLocalizations.of(context).cancelButtonLabel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(MaterialLocalizations.of(context).okButtonLabel),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
      }
      if (await service.hasPin()) {
        if (!mounted) return;
        final verified = await showPinVerifyDialog(
          context,
          verifyPin: service.verifyPin,
          verifyPinAttempt: service.verifyPinAttempt,
          verifyBiometric: _settingsBiometricVerifier(),
        );
        if (!mounted || !verified) return;
      }
      await controller.setPinRecoveryEnabled(enabled);
    } catch (_) {
      if (mounted) _message(SettingsText.saveError);
    } finally {
      _privacyBusy = false;
    }
  }

  Future<void> _changePin() async {
    if (_privacyBusy) return;
    _privacyBusy = true;
    try {
      final service = ref.read(appLockServiceProvider);
      if (await service.hasPin()) {
        if (!mounted) return;
        final verified = await showPinVerifyDialog(
          context,
          verifyPin: service.verifyPin,
          verifyPinAttempt: service.verifyPinAttempt,
          verifyBiometric: _settingsBiometricVerifier(),
        );
        if (!mounted || !verified) return;
      }
      if (!mounted) return;
      final pin = await showPinSetupDialog(context, isChanging: true);
      if (pin == null) return;
      await service.setPin(pin);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(strings.privacyPinSaved)));
      }
    } catch (_) {
      if (mounted) _message(SettingsText.saveError);
    } finally {
      _privacyBusy = false;
    }
  }

  Future<void> _clearCache() async {
    if (_clearing) return;
    setState(() => _clearing = true);
    try {
      await ref.read(storageCacheServiceProvider).clearImageCaches();
      if (!mounted) return;
      setState(() {
        _cacheBytes = _readCacheBytes();
      });
      _message(SettingsText.cacheCleared);
    } catch (_) {
      if (mounted) _message(SettingsText.cacheError);
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Future<void> _clearWebSessions() async {
    if (_clearing) return;
    setState(() => _clearing = true);
    final l = AppLocalizations.of(context);
    try {
      await ref.read(siteVerificationServiceProvider).clearWebCookies();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l.settingsSiteSessionsCleared)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l.settingsSiteSessionsClearError)));
      }
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(l[SettingsText.title])),
        body: SafeArea(
          bottom: false,
          child: ref.watch(kitsuSettingsControllerProvider).when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => Center(
                    child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l[SettingsText.loadError]),
                    TextButton(
                        onPressed: () =>
                            ref.invalidate(kitsuSettingsControllerProvider),
                        child: Text(l[SettingsText.retry])),
                  ],
                )),
                data: _content,
              ),
        ),
      );

  String _bilingual(String en, String ru) =>
      Localizations.localeOf(context).languageCode == 'ru' ? ru : en;

  IconData _icon(SettingsText text) => switch (text) {
        SettingsText.appearance ||
        SettingsText.theme =>
          Icons.dark_mode_outlined,
        SettingsText.palette => Icons.palette_outlined,
        SettingsText.language => Icons.translate_rounded,
        SettingsText.reduceAnimations => Icons.animation_rounded,
        SettingsText.feed || SettingsText.layout => Icons.grid_view_rounded,
        SettingsText.columns => Icons.view_column_outlined,
        SettingsText.hideBookmarked => Icons.bookmark_border_rounded,
        SettingsText.hideViewed => Icons.visibility_off_outlined,
        SettingsText.showMediaBadges => Icons.label_outline_rounded,
        SettingsText.viewer ||
        SettingsText.defaultQuality =>
          Icons.image_outlined,
        SettingsText.swipeDirection => Icons.swipe_rounded,
        SettingsText.autoplayVideo => Icons.play_circle_outline_rounded,
        SettingsText.muteVideoByDefault => Icons.volume_off_outlined,
        SettingsText.showOverlayInitially => Icons.layers_outlined,
        SettingsText.downloads => Icons.download_outlined,
        SettingsText.subfolder ||
        SettingsText.separateFolderPerProfile =>
          Icons.folder_outlined,
        SettingsText.filenameTemplate => Icons.text_fields_rounded,
        SettingsText.skipExisting => Icons.file_copy_outlined,
        SettingsText.wifiOnly => Icons.wifi_rounded,
        SettingsText.sidecarMetadata => Icons.description_outlined,
        SettingsText.dataAndStorage ||
        SettingsText.diskCacheSize =>
          Icons.storage_rounded,
        SettingsText.diskCacheLimit => Icons.sd_storage_outlined,
        SettingsText.ramCacheLimit => Icons.memory_rounded,
        SettingsText.quickLinks => Icons.link_rounded,
        _ => Icons.tune_rounded,
      };

  Widget _badge(IconData icon) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: colors.secondaryContainer.withOpacity(0.75),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 20, color: colors.onSecondaryContainer),
    );
  }

  Widget _section(SettingsText title, List<Widget> children) =>
      _sectionCard(l[title], _icon(title), children);

  Widget _sectionCard(String title, IconData icon, List<Widget> children) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: Row(children: [
            Icon(icon, size: 18, color: colors.primary),
            const SizedBox(width: 8),
            Text(title,
                style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.primary, fontWeight: FontWeight.w700)),
          ]),
        ),
        Card(
          margin: EdgeInsets.zero,
          color: colors.surfaceContainerLow,
          surfaceTintColor: colors.surfaceContainerLow,
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: colors.outlineVariant.withOpacity(0.4)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                Divider(
                    height: 1,
                    thickness: 0.5,
                    indent: 68,
                    endIndent: 16,
                    color: colors.outlineVariant.withOpacity(0.4)),
              children[i],
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _choice<T>(SettingsText title, String key, T value,
          Map<T, String> options, Future<void> Function(T) onChanged) =>
      _choiceTile(l[title], _icon(title), key, value, options, onChanged);

  Widget _choiceTile<T>(String title, IconData icon, String key, T value,
      Map<T, String> options, Future<void> Function(T) onChanged) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      key: ValueKey(key),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: _badge(icon),
      title: Text(title),
      subtitle: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: colors.secondaryContainer.withOpacity(0.55),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(options[value] ?? '',
              style: Theme.of(context)
                  .textTheme
                  .labelMedium
                  ?.copyWith(color: colors.onSecondaryContainer)),
        ),
      ),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () async {
        final next = await showDialog<T>(
          context: context,
          builder: (context) => SimpleDialog(
            title: Text(title),
            children: [
              for (final entry in options.entries)
                RadioListTile<T>(
                  title: Text(entry.value),
                  value: entry.key,
                  groupValue: value,
                  onChanged: (next) => Navigator.pop(context, next),
                ),
            ],
          ),
        );
        if (mounted && next != null) await _save(() => onChanged(next));
      },
    );
  }

  Widget _toggle(SettingsText title, String key, bool value,
          Future<void> Function(bool) onChanged) =>
      SwitchListTile(
        key: ValueKey(key),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        secondary: _badge(_icon(title)),
        title: Text(l[title]),
        value: value,
        onChanged: (next) => _save(() => onChanged(next)),
      );

  Widget _dynamicColorToggle(KitsuAppPreferences p) {
    final colors = Theme.of(context).colorScheme;
    final palette = ref.watch(dynamicColorPaletteProvider);
    return SwitchListTile(
      key: const ValueKey('useDynamicColor'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      secondary: _badge(Icons.wallpaper_rounded),
      title: const Text('Material You'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(palette.isLoading || palette.valueOrNull != null
              ? _bilingual('Colors from your wallpaper · Android 12+',
                  'Цвета обоев · Android 12+')
              : _bilingual('Unavailable on this device · using Kitsu colors',
                  'Недоступно на устройстве · используются цвета Kitsu')),
          const SizedBox(height: 8),
          Row(children: [
            for (final color in [
              colors.primary,
              colors.secondary,
              colors.tertiary
            ])
              Container(
                width: 16,
                height: 16,
                margin: const EdgeInsetsDirectional.only(end: 5),
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
          ]),
        ],
      ),
      value: p.useDynamicColor,
      onChanged: (next) => _save(() => controller.setUseDynamicColor(next)),
    );
  }

  Map<KitsuColorPalette, String> get _paletteLabels => {
        KitsuColorPalette.foxOrange: l[SettingsText.foxOrange],
        KitsuColorPalette.sunsetCoral: l[SettingsText.sunsetCoral],
        KitsuColorPalette.amberGold: l[SettingsText.amberGold],
        KitsuColorPalette.crimsonFox: l[SettingsText.crimsonFox],
        KitsuColorPalette.indigo: _bilingual('Indigo', 'Индиго'),
        KitsuColorPalette.emerald: _bilingual('Emerald', 'Изумруд'),
      };

  Future<void> _selectPalette(KitsuColorPalette palette) =>
      controller.updatePreferences(
          (p) => p.copyWith(colorPalette: palette, useDynamicColor: false));

  Widget _nsfwBlurChoice(KitsuAppPreferences p) {
    final copy = DeviceQaLabels.of(context);
    final options = {
      NsfwBlurMode.off: copy.settingsNsfwBlurOff,
      NsfwBlurMode.explicitOnly: copy.settingsNsfwBlurExplicit,
      NsfwBlurMode.questionableAndExplicit: copy.settingsNsfwBlurQuestionable,
    };
    return ListTile(
      key: const ValueKey('nsfwBlurMode'),
      contentPadding: _tilePadding,
      leading: _badge(Icons.blur_on_rounded),
      title: Text(copy.settingsNsfwBlur),
      subtitle: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: Theme.of(context)
                .colorScheme
                .secondaryContainer
                .withOpacity(0.55),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(options[p.nsfwBlurMode]!,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSecondaryContainer)),
        ),
      ),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () async {
        final next = await showDialog<NsfwBlurMode>(
          context: context,
          builder: (context) => SimpleDialog(
            title: Text(copy.settingsNsfwBlur),
            children: [
              for (final entry in options.entries)
                RadioListTile<NsfwBlurMode>(
                  title: Text(entry.value),
                  value: entry.key,
                  groupValue: p.nsfwBlurMode,
                  onChanged: (value) => Navigator.pop(context, value),
                ),
            ],
          ),
        );
        if (mounted && next != null) {
          await _save(() => controller.setNsfwBlurMode(next));
        }
      },
    );
  }

  Widget _downloadFolder(DownloadSettings settings) {
    final copy = DeviceQaLabels.of(context);
    final custom = settings.customDownloadTreeUri?.isNotEmpty ?? false;
    final label = settings.customDownloadTreeLabel;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ListTile(
        key: const ValueKey('customDownloadFolder'),
        contentPadding: _tilePadding,
        enabled: !_choosingFolder,
        leading: _badge(Icons.create_new_folder_outlined),
        title: Text(copy.downloadsChooseFolder),
        subtitle: Text(custom
            ? '${label == null || label.isEmpty ? copy.downloadsSelectedFolder : label}\n${copy.downloadsCustomFolderHint}'
            : copy.downloadsDefaultFolder),
        trailing: _choosingFolder
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.chevron_right_rounded),
        onTap: () async {
          setState(() => _choosingFolder = true);
          try {
            final folder =
                await ref.read(mediaStoreBridgeProvider).pickDownloadFolder();
            if (!mounted || folder == null) return;
            await _save(() => controller.updateDownloads((v) => v.copyWith(
                  customDownloadTreeUri: folder.uri,
                  customDownloadTreeLabel: folder.displayName,
                )));
          } catch (_) {
            if (mounted) _message(SettingsText.saveError);
          } finally {
            if (mounted) setState(() => _choosingFolder = false);
          }
        },
      ),
      if (custom)
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            key: const ValueKey('resetDownloadFolder'),
            onPressed: () => _save(() => controller.updateDownloads(
                (v) => v.copyWith(clearCustomDownloadTree: true))),
            child: Text(copy.downloadsResetFolder),
          ),
        ),
    ]);
  }

  Widget _paletteSwatches(KitsuAppPreferences p) {
    final dynamicActive = p.useDynamicColor;
    final brightness = Theme.of(context).brightness;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (dynamicActive)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
                _bilingual('Choose a palette to use Kitsu colors',
                    'Выберите палитру для цветов Kitsu'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final entry in _paletteLabels.entries)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Opacity(
                  opacity: dynamicActive ? 0.6 : 1,
                  child: ChoiceChip(
                    key: ValueKey('palette-swatch-${entry.key.storageKey}'),
                    avatar: CircleAvatar(
                      backgroundColor: _swatchColors.putIfAbsent(
                          (entry.key, brightness),
                          () => (brightness == Brightness.dark
                                  ? KitsuTheme.dark(
                                      seedColor: entry.key.seedColor)
                                  : KitsuTheme.light(
                                      seedColor: entry.key.seedColor))
                              .colorScheme
                              .primary),
                      radius: 10,
                    ),
                    label: Text(entry.value),
                    selected: !dynamicActive && p.colorPalette == entry.key,
                    onSelected: (_) => _save(() => _selectPalette(entry.key)),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _edit(SettingsText title, String key, String value,
          Future<void> Function(String) onChanged) =>
      ListTile(
        key: ValueKey(key),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: _badge(_icon(title)),
        title: Text(l[title]),
        subtitle: Text(value),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () async {
          final next = await showDialog<String>(
            context: context,
            builder: (context) =>
                _SettingsTextDialog(labels: l, title: title, value: value),
          );
          if (mounted && next != null && next.isNotEmpty) {
            await _save(() => onChanged(next));
          }
        },
      );

  Widget _content(KitsuAppPreferences p) => ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 108),
        children: [
          _section(SettingsText.appearance, [
            Column(children: [
              _dynamicColorToggle(p),
              _paletteSwatches(p),
            ]),
            _choice(
                SettingsText.theme,
                'theme',
                p.themeMode,
                {
                  KitsuThemeMode.system: l[SettingsText.system],
                  KitsuThemeMode.light: l[SettingsText.light],
                  KitsuThemeMode.dark: l[SettingsText.dark],
                  KitsuThemeMode.amoled: l[SettingsText.amoled],
                },
                controller.setThemeMode),
            _choice(
                SettingsText.language,
                'language',
                p.localeCode ?? '',
                {
                  '': l[SettingsText.system],
                  'ru': l[SettingsText.russian],
                  'en': l[SettingsText.english],
                },
                (value) =>
                    controller.setLocaleCode(value.isEmpty ? null : value)),
            _toggle(SettingsText.reduceAnimations, 'reduceAnimations',
                p.reduceAnimations, controller.setReduceAnimations),
          ]),
          _section(SettingsText.feed, [
            _nsfwBlurChoice(p),
            Column(children: [
              _choice(
                  SettingsText.layout,
                  'layout',
                  p.feedConfig.layoutType,
                  {
                    FeedLayoutType.masonry: l[SettingsText.masonry],
                    FeedLayoutType.grid: l[SettingsText.grid],
                  },
                  (value) => controller.updateFeed((v) =>
                      FeedSettingsOverrides(layoutType: value).applyTo(v))),
              FeedSettingSource(FeedSettingField.layoutType,
                  profile: widget.activeProfile, globalEditor: true),
            ]),
            Column(children: [
              _choice(
                  SettingsText.columns,
                  'columns',
                  p.feedConfig.columnCount,
                  {
                    for (final n in [2, 3, 4]) n: n.toString()
                  },
                  (value) => controller.updateFeed((v) =>
                      FeedSettingsOverrides(columnCount: value).applyTo(v))),
              FeedSettingSource(FeedSettingField.columnCount,
                  profile: widget.activeProfile, globalEditor: true),
            ]),
            Column(children: [
              _toggle(
                  SettingsText.hideBookmarked,
                  'hideBookmarked',
                  p.feedConfig.hideBookmarked,
                  (value) => controller.updateFeed((v) =>
                      FeedSettingsOverrides(hideBookmarked: value).applyTo(v))),
              FeedSettingSource(FeedSettingField.hideBookmarked,
                  profile: widget.activeProfile, globalEditor: true),
            ]),
            Column(children: [
              _toggle(
                  SettingsText.hideViewed,
                  'hideViewed',
                  p.feedConfig.hideViewed,
                  (value) => controller.updateFeed((v) =>
                      FeedSettingsOverrides(hideViewed: value).applyTo(v))),
              FeedSettingSource(FeedSettingField.hideViewed,
                  profile: widget.activeProfile, globalEditor: true),
            ]),
            _toggle(
                SettingsText.showMediaBadges,
                'showMediaBadges',
                p.feedConfig.showMediaBadges,
                (value) => controller.updateFeed((v) =>
                    FeedSettingsOverrides(showMediaBadges: value).applyTo(v))),
          ]),
          _sectionCard(strings.settingsGestures, Icons.touch_app_outlined, [
            _choiceTile(
                strings.settingsFeedLongPress,
                Icons.touch_app_outlined,
                'feedLongPressAction',
                p.feedLongPressAction,
                {
                  FeedLongPressAction.menu: strings.settingsGestureMenu,
                  FeedLongPressAction.select: strings.settingsGestureSelect,
                  FeedLongPressAction.bookmark: strings.settingsGestureBookmark,
                  FeedLongPressAction.download: strings.settingsGestureDownload,
                  FeedLongPressAction.info: strings.settingsGestureInfo,
                },
                controller.setFeedLongPressAction),
            _choiceTile(
                strings.settingsBookmarkButton,
                Icons.bookmark_border_rounded,
                'feedBookmarkButtonMode',
                p.feedBookmarkButtonMode,
                {
                  FeedBookmarkButtonMode.always:
                      strings.settingsBookmarkButtonAlways,
                  FeedBookmarkButtonMode.bookmarkedOnly:
                      strings.settingsBookmarkButtonSavedOnly,
                  FeedBookmarkButtonMode.hidden:
                      strings.settingsBookmarkButtonHidden,
                },
                controller.setFeedBookmarkButtonMode),
            _choiceTile(
                strings.settingsViewerLongPress,
                Icons.touch_app_outlined,
                'viewerLongPressAction',
                p.viewerLongPressAction,
                {
                  ViewerLongPressAction.none: strings.settingsGestureNone,
                  ViewerLongPressAction.bookmark:
                      strings.settingsGestureBookmark,
                  ViewerLongPressAction.download:
                      strings.settingsGestureDownload,
                  ViewerLongPressAction.info: strings.settingsGestureInfo,
                },
                controller.setViewerLongPressAction),
          ]),
          _section(SettingsText.viewer, [
            _choice(
                SettingsText.defaultQuality,
                'defaultQuality',
                p.viewerSettings.defaultQuality,
                {
                  ViewerQuality.sample: l[SettingsText.sample],
                  ViewerQuality.original: l[SettingsText.original],
                },
                (value) => controller
                    .updateViewer((v) => v.copyWith(defaultQuality: value))),
            _choice(
                SettingsText.swipeDirection,
                'swipeDirection',
                p.viewerSettings.swipeDirection,
                {
                  ViewerSwipeDirection.horizontal: l[SettingsText.horizontal],
                  ViewerSwipeDirection.vertical: l[SettingsText.vertical],
                },
                (value) => controller
                    .updateViewer((v) => v.copyWith(swipeDirection: value))),
            _toggle(
                SettingsText.autoplayVideo,
                'autoplayVideo',
                p.viewerSettings.autoplayVideo,
                (value) => controller
                    .updateViewer((v) => v.copyWith(autoplayVideo: value))),
            _toggle(
                SettingsText.muteVideoByDefault,
                'muteVideoByDefault',
                p.viewerSettings.muteVideoByDefault,
                (value) => controller.updateViewer(
                    (v) => v.copyWith(muteVideoByDefault: value))),
            _toggle(
                SettingsText.showOverlayInitially,
                'showOverlayInitially',
                p.viewerSettings.showOverlayInitially,
                (value) => controller.updateViewer(
                    (v) => v.copyWith(showOverlayInitially: value))),
          ]),
          _section(SettingsText.downloads, [
            _downloadFolder(p.downloadSettings),
            _edit(
                SettingsText.subfolder,
                'subfolder',
                p.downloadSettings.baseSubfolder,
                (value) => controller
                    .updateDownloads((v) => v.copyWith(baseSubfolder: value))),
            _toggle(
                SettingsText.separateFolderPerProfile,
                'separateFolderPerProfile',
                p.downloadSettings.separateFolderPerProfile,
                (value) => controller.updateDownloads(
                    (v) => v.copyWith(separateFolderPerProfile: value))),
            _edit(
                SettingsText.filenameTemplate,
                'filenameTemplate',
                p.downloadSettings.filenameTemplate,
                (value) => controller.updateDownloads(
                    (v) => v.copyWith(filenameTemplate: value))),
            _toggle(
                SettingsText.skipExisting,
                'skipExisting',
                p.downloadSettings.skipExisting,
                (value) => controller
                    .updateDownloads((v) => v.copyWith(skipExisting: value))),
            _toggle(
                SettingsText.wifiOnly,
                'wifiOnly',
                p.downloadSettings.wifiOnly,
                (value) => controller
                    .updateDownloads((v) => v.copyWith(wifiOnly: value))),
            _choice(
                SettingsText.sidecarMetadata,
                'sidecarMetadata',
                p.downloadSettings.sidecarFormat,
                {
                  SidecarMetadataFormat.none: l[SettingsText.none],
                  SidecarMetadataFormat.json: l[SettingsText.json],
                  SidecarMetadataFormat.txt: l[SettingsText.txt],
                },
                (value) => controller
                    .updateDownloads((v) => v.copyWith(sidecarFormat: value))),
          ]),
          _sectionCard(strings.settingsPrivacy, Icons.shield_outlined, [
            SwitchListTile(
                key: const Key('settings-flag-secure'),
                contentPadding: _tilePadding,
                secondary: _badge(Icons.visibility_off_rounded),
                title: Text(strings.privacyFlagSecureTitle),
                subtitle: Text(strings.privacyFlagSecureSubtitle),
                value: p.flagSecureEnabled,
                onChanged: (value) =>
                    _save(() => controller.setFlagSecureEnabled(value))),
            SwitchListTile(
                key: const Key('settings-hide-recents'),
                contentPadding: _tilePadding,
                secondary: _badge(Icons.layers_clear_rounded),
                title: Text(strings.privacyHideInRecentsTitle),
                subtitle: Text(strings.privacyHideInRecentsSubtitle),
                value: p.hideInRecentsEnabled,
                onChanged: (value) =>
                    _save(() => controller.setHideInRecentsEnabled(value))),
            SwitchListTile(
                key: const Key('settings-app-lock'),
                contentPadding: _tilePadding,
                secondary: _badge(Icons.lock_outline_rounded),
                title: Text(strings.privacyAppLockTitle),
                subtitle: Text(strings.privacyAppLockSubtitle),
                value: p.appLockEnabled,
                onChanged: _toggleLock),
            if (p.appLockEnabled) ...[
              ListTile(
                  key: const Key('settings-change-pin'),
                  contentPadding: _tilePadding,
                  leading: _badge(Icons.password_rounded),
                  title: Text(strings.privacyChangePinTitle),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _changePin),
              if (ref.watch(biometricsAvailableProvider).valueOrNull == true)
                SwitchListTile(
                    key: const Key('settings-biometric-unlock'),
                    contentPadding: _tilePadding,
                    secondary: _badge(Icons.fingerprint_rounded),
                    title: Text(strings.privacyBiometricTitle),
                    subtitle: Text(strings.privacyBiometricSubtitle),
                    value: p.biometricUnlockEnabled,
                    onChanged: (value) => _save(
                        () => controller.setBiometricUnlockEnabled(value))),
              Builder(builder: (context) {
                final deviceCredAvailable =
                    ref.watch(deviceCredentialAvailableProvider).valueOrNull ==
                        true;
                return SwitchListTile(
                  key: const Key('settings-pin-recovery'),
                  contentPadding: _tilePadding,
                  secondary: _badge(Icons.verified_user_outlined),
                  title: Text(strings.privacyPinRecoveryTitle),
                  subtitle: Text(deviceCredAvailable
                      ? strings.privacyPinRecoverySubtitle
                      : strings.privacyPinRecoveryUnavailableSubtitle),
                  value: p.pinRecoveryEnabled && deviceCredAvailable,
                  onChanged: deviceCredAvailable ? _togglePinRecovery : null,
                );
              }),
              _choiceTile<int>(
                  strings.privacyAutoLockTimeoutTitle,
                  Icons.timer_outlined,
                  'settings-app-lock-timeout',
                  p.appLockTimeoutSeconds,
                  {
                    0: strings.privacyTimeoutImmediate,
                    30: strings.privacyTimeout30s,
                    60: strings.privacyTimeout1m,
                    300: strings.privacyTimeout5m
                  },
                  controller.setAppLockTimeoutSeconds),
              if (!p.pinRecoveryEnabled)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .secondaryContainer
                          .withOpacity(0.45),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: Theme.of(context)
                              .colorScheme
                              .onSecondaryContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            strings.privacyPinLossWarning,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSecondaryContainer,
                                    ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ]),
          _section(SettingsText.dataAndStorage, [
            FutureBuilder<int?>(
                future: _cacheBytes,
                builder: (context, snapshot) => ListTile(
                      key: const ValueKey('diskCacheSize'),
                      contentPadding: _tilePadding,
                      leading: _badge(_icon(SettingsText.diskCacheSize)),
                      title: Text(l[SettingsText.diskCacheSize]),
                      subtitle:
                          snapshot.connectionState == ConnectionState.done &&
                                  !snapshot.hasData
                              ? Text(l[SettingsText.cacheError])
                              : snapshot.hasData
                                  ? Text(l.formatBytes(snapshot.data!))
                                  : const LinearProgressIndicator(),
                      trailing: const Icon(Icons.refresh_rounded),
                      onTap: () => setState(() {
                        _cacheBytes = _readCacheBytes();
                      }),
                    )),
            _choice(SettingsText.diskCacheLimit, 'diskCacheLimit',
                p.maxDiskCacheBytes, {
              for (final bytes in ({
                256 * 1024 * 1024,
                512 * 1024 * 1024,
                1024 * 1024 * 1024,
                2 * 1024 * 1024 * 1024,
                4 * 1024 * 1024 * 1024,
                p.maxDiskCacheBytes,
              }.toList()
                ..sort()))
                bytes: l.formatBytes(bytes)
            }, (value) async {
              await controller.setMaxDiskCacheBytes(value);
              try {
                await ref
                    .read(storageCacheServiceProvider)
                    .enforceDiskCacheLimit(value);
              } catch (_) {
                // Best-effort trim; preference is already persisted.
              }
              if (mounted) {
                setState(() {
                  _cacheBytes = _readCacheBytes();
                });
              }
            }),
            ListTile(
                contentPadding: _tilePadding,
                title: Text(l[SettingsText.clearImageCache]),
                leading: _badge(Icons.cleaning_services_outlined),
                trailing: const Icon(Icons.chevron_right_rounded),
                key: const ValueKey('clearImageCache'),
                enabled: !_clearing,
                onTap: _clearCache),
            ListTile(
                contentPadding: _tilePadding,
                title: Text(
                    AppLocalizations.of(context).settingsClearSiteSessions),
                leading: _badge(Icons.cookie_outlined),
                trailing: const Icon(Icons.chevron_right_rounded),
                key: const ValueKey('clearSiteSessions'),
                enabled: !_clearing,
                onTap: _clearWebSessions),
            _choice(
                SettingsText.ramCacheLimit,
                'ramCacheLimit',
                p.ramBudgetConfig.maxImageCacheBytes,
                {
                  for (final bytes in ({
                    32 * 1024 * 1024,
                    80 * 1024 * 1024,
                    160 * 1024 * 1024,
                    256 * 1024 * 1024,
                    512 * 1024 * 1024,
                    p.ramBudgetConfig.maxImageCacheBytes,
                  }.toList()
                    ..sort()))
                    bytes: l.formatBytes(bytes)
                },
                (value) => controller.setRamBudgetConfig(RamBudgetConfig(
                    maxImageCacheEntries:
                        p.ramBudgetConfig.maxImageCacheEntries,
                    maxImageCacheBytes: value,
                    maxThumbnailDecodePx:
                        p.ramBudgetConfig.maxThumbnailDecodePx,
                    maxRetainedFeedPosts:
                        p.ramBudgetConfig.maxRetainedFeedPosts,
                    maxSessionSnapshotPosts:
                        p.ramBudgetConfig.maxSessionSnapshotPosts))),
          ]),
          _section(SettingsText.quickLinks, [
            ListTile(
                key: const ValueKey('manageSitesAndProfiles'),
                contentPadding: _tilePadding,
                title: Text(l[SettingsText.manageSitesAndProfiles]),
                leading: _badge(Icons.manage_accounts_outlined),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: widget.onManageSitesAndProfiles),
            ListTile(
                key: const ValueKey('blacklists'),
                contentPadding: _tilePadding,
                title: Text(l[SettingsText.blacklists]),
                leading: _badge(Icons.block_outlined),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: widget.onBlacklists),
            ListTile(
                key: const ValueKey('kitsuBackup'),
                contentPadding: _tilePadding,
                title: Text(strings.settingsBackupAndImport),
                subtitle: Text(strings.settingsBackupAndImportSubtitle),
                leading: _badge(Icons.cloud_sync_outlined),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: widget.onKitsuBackup ?? widget.onBackupImport),
            ListTile(
                key: const ValueKey('about'),
                contentPadding: _tilePadding,
                title: Text(l[SettingsText.about]),
                subtitle: const Text('1.0.0-rc.4+4'),
                leading: _badge(Icons.info_outline),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: widget.onAbout ??
                    () => showAboutDialog(
                        context: context,
                        applicationName: l[SettingsText.applicationName],
                        applicationVersion: '1.0.0-rc.4+4')),
          ]),
        ],
      );
}

class _SettingsTextDialog extends StatefulWidget {
  const _SettingsTextDialog(
      {required this.labels, required this.title, required this.value});
  final SettingsLabels labels;
  final SettingsText title;
  final String value;
  @override
  State<_SettingsTextDialog> createState() => _SettingsTextDialogState();
}

class _SettingsTextDialogState extends State<_SettingsTextDialog> {
  late final TextEditingController input =
      TextEditingController(text: widget.value);
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.labels[widget.title]),
        scrollable: true,
        content: SizedBox(
          width: 420,
          child: widget.title == SettingsText.filenameTemplate
              ? FilenameTemplateEditor(
                  controller: input,
                  label: widget.labels[widget.title],
                  autofocus: true,
                )
              : TextField(
                  controller: input,
                  autofocus: true,
                  maxLength: 512,
                  decoration:
                      InputDecoration(labelText: widget.labels[widget.title])),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(widget.labels[SettingsText.cancel])),
          TextButton(
              onPressed: () => Navigator.pop(context, input.text.trim()),
              child: Text(widget.labels[SettingsText.save])),
        ],
      );
}

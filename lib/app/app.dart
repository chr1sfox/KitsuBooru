import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/generated/app_localizations.dart';
import '../features/feed/feed.dart';
import '../features/privacy/privacy.dart';
import '../features/settings/settings.dart';
import 'router/app_router.dart';
import 'theme/dynamic_color_service.dart';
import 'theme/kitsu_theme.dart';

class KitsuApp extends ConsumerStatefulWidget {
  const KitsuApp({super.key, this.locale});

  final Locale? locale;

  @override
  ConsumerState<KitsuApp> createState() => _KitsuAppState();
}

class _KitsuAppState extends ConsumerState<KitsuApp>
    with WidgetsBindingObserver {
  (KitsuColorPalette, DynamicColorPalette?, bool)? _themeKey;
  bool _lockInitialized = false;
  bool _hasUnlockedOnce = Platform.environment.containsKey('FLUTTER_TEST');
  bool _backgroundPrivacyCurtain = false;
  late final _PrivacyBackDispatcher _backDispatcher;
  GoRouter? _configuredRouter;
  RouterConfig<Object>? _routerConfig;
  late ThemeData _lightTheme;
  late ThemeData _darkTheme;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _backDispatcher = _PrivacyBackDispatcher(() {
      final settings = ref.read(kitsuSettingsControllerProvider);
      final lock = ref.read(appLockControllerProvider);
      return (!Platform.environment.containsKey('FLUTTER_TEST') &&
              settings.isLoading &&
              settings.valueOrNull == null) ||
          lock.isLocked ||
          ((settings.valueOrNull?.appLockEnabled ?? false) &&
              !lock.initialized);
    });
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    // Records compare by value; JSON decoding creates new RamBudgetConfig
    // instances even when only an unrelated setting changes.
    ref.listenManual(
      kitsuSettingsControllerProvider.select((settings) {
        final budget = (settings.valueOrNull ?? const KitsuAppPreferences())
            .ramBudgetConfig;
        return (
          budget.maxImageCacheEntries,
          budget.maxImageCacheBytes,
          budget.maxThumbnailDecodePx,
          budget.maxRetainedFeedPosts,
          budget.maxSessionSnapshotPosts,
        );
      }),
      (_, next) => applyImageCacheLimits(
        ref.read(settingsImageCacheProvider),
        RamBudgetConfig(
          maxImageCacheEntries: next.$1,
          maxImageCacheBytes: next.$2,
          maxThumbnailDecodePx: next.$3,
          maxRetainedFeedPosts: next.$4,
          maxSessionSnapshotPosts: next.$5,
        ),
      ),
      fireImmediately: true,
    );
    ref.listenManual(
        kitsuSettingsControllerProvider
            .select((s) => s.valueOrNull?.flagSecureEnabled), (_, enabled) {
      if (enabled != null) {
        unawaited(
            ref.read(privacyPlatformServiceProvider).setFlagSecure(enabled));
      }
    }, fireImmediately: true);
    ref.listenManual(kitsuSettingsControllerProvider.select((s) {
      final p = s.valueOrNull;
      if (p == null) return null;
      return p.hideInRecentsEnabled || p.appLockEnabled || p.flagSecureEnabled;
    }), (_, recentsProtected) {
      if (recentsProtected != null) {
        unawaited(ref
            .read(privacyPlatformServiceProvider)
            .setRecentsPrivacy(recentsProtected));
      }
    }, fireImmediately: true);
    ref.listenManual(
        kitsuSettingsControllerProvider
            .select((s) => s.valueOrNull?.appLockEnabled), (_, enabled) {
      if (enabled == null) return;
      if (!_lockInitialized) {
        _lockInitialized = true;
        Future.microtask(() {
          if (!mounted) return;
          unawaited(ref
              .read(appLockControllerProvider.notifier)
              .initializeLockState(appLockEnabled: enabled));
        });
      } else if (!enabled) {
        Future.microtask(() {
          if (!mounted) return;
          ref.read(appLockControllerProvider.notifier).unlockDirect();
        });
      }
    }, fireImmediately: true);
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      ref.listenManual(
        kitsuSettingsControllerProvider
            .select((settings) => settings.valueOrNull?.maxDiskCacheBytes),
        (previous, next) {
          if (next != null && previous != next) {
            unawaited(
              ref
                  .read(storageCacheServiceProvider)
                  .enforceDiskCacheLimit(next)
                  .catchError((_) => 0),
            );
          }
        },
        fireImmediately: true,
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final prefs = ref.read(kitsuSettingsControllerProvider).valueOrNull;
    final lockController = ref.read(appLockControllerProvider.notifier);
    final shouldCoverInRecents = (prefs?.hideInRecentsEnabled ?? false) ||
        (prefs?.appLockEnabled ?? false) ||
        (prefs?.flagSecureEnabled ?? false);

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      if (shouldCoverInRecents &&
          !lockController.isExternalSystemFlowActive &&
          !_backgroundPrivacyCurtain &&
          mounted) {
        setState(() => _backgroundPrivacyCurtain = true);
      }
      if (state == AppLifecycleState.paused) {
        lockController.onAppBackgrounded(
          DateTime.now(),
          appLockEnabled: prefs?.appLockEnabled ?? false,
          timeoutSeconds: prefs?.appLockTimeoutSeconds ?? 30,
        );
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_backgroundPrivacyCurtain && mounted) {
        setState(() => _backgroundPrivacyCurtain = false);
      }
      if (prefs != null) {
        unawaited(lockController.onAppResumed(
            now: DateTime.now(),
            appLockEnabled: prefs.appLockEnabled,
            timeoutSeconds: prefs.appLockTimeoutSeconds));
      }
      ref.invalidate(dynamicColorPaletteProvider);
    }
    if (state == AppLifecycleState.paused &&
        !Platform.environment.containsKey('FLUTTER_TEST')) {
      final limit = ref
              .read(kitsuSettingsControllerProvider)
              .valueOrNull
              ?.maxDiskCacheBytes ??
          KitsuAppPreferences.defaultMaxDiskCacheBytes;
      unawaited(
        ref
            .read(storageCacheServiceProvider)
            .enforceDiskCacheLimit(limit)
            .catchError((_) => 0),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appearance =
        ref.watch(kitsuSettingsControllerProvider.select((value) {
      final p = value.valueOrNull ?? const KitsuAppPreferences();
      return (
        themeMode: p.themeMode,
        colorPalette: p.colorPalette,
        useDynamicColor: p.useDynamicColor,
        localeCode: p.localeCode,
        reduceAnimations: p.reduceAnimations,
      );
    }));
    final dynamicPalette = appearance.useDynamicColor
        ? ref.watch(dynamicColorPaletteProvider).valueOrNull
        : null;
    final themeKey = (
      appearance.colorPalette,
      dynamicPalette,
      appearance.themeMode == KitsuThemeMode.amoled,
    );
    if (_themeKey != themeKey) {
      _themeKey = themeKey;
      _lightTheme = KitsuTheme.light(
          seedColor: appearance.colorPalette.seedColor,
          dynamicPalette: dynamicPalette);
      _darkTheme = appearance.themeMode == KitsuThemeMode.amoled
          ? KitsuTheme.amoled(
              seedColor: appearance.colorPalette.seedColor,
              dynamicPalette: dynamicPalette)
          : KitsuTheme.dark(
              seedColor: appearance.colorPalette.seedColor,
              dynamicPalette: dynamicPalette);
    }
    final settingsLoading = ref.watch(kitsuSettingsControllerProvider
            .select((value) => value.isLoading && value.valueOrNull == null)) &&
        !Platform.environment.containsKey('FLUTTER_TEST');
    final appLockEnabled = ref.watch(kitsuSettingsControllerProvider
        .select((value) => value.valueOrNull?.appLockEnabled ?? false));
    final router = ref.watch(appRouterProvider);
    if (!identical(_configuredRouter, router)) {
      _configuredRouter = router;
      _routerConfig = RouterConfig<Object>(
        routeInformationProvider: router.routeInformationProvider,
        routeInformationParser: router.routeInformationParser,
        routerDelegate: router.routerDelegate,
        backButtonDispatcher: _backDispatcher,
      );
    }
    final lockState = ref.watch(appLockControllerProvider);
    final isLocked = lockState.isLocked;
    final maskWhileInitializingLock = appLockEnabled && !lockState.initialized;
    final showRecentsCurtain =
        _backgroundPrivacyCurtain && !(isLocked && lockState.initialized);
    final obscured = settingsLoading ||
        maskWhileInitializingLock ||
        isLocked ||
        showRecentsCurtain;
    if (!obscured && !_hasUnlockedOnce) {
      _hasUnlockedOnce = true;
    }

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      routerConfig: _routerConfig,
      locale: widget.locale ??
          (appearance.localeCode == null
              ? null
              : Locale(appearance.localeCode!)),
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: _lightTheme,
      darkTheme: _darkTheme,
      themeMode: appearance.themeMode.toFlutterThemeMode(),
      themeAnimationDuration:
          appearance.reduceAnimations ? Duration.zero : kThemeAnimationDuration,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarDividerColor: Colors.transparent,
            systemNavigationBarContrastEnforced: false,
            systemStatusBarContrastEnforced: false,
            statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            statusBarBrightness: dark ? Brightness.dark : Brightness.light,
            systemNavigationBarIconBrightness:
                dark ? Brightness.light : Brightness.dark,
          ),
          child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  disableAnimations: appearance.reduceAnimations ||
                      MediaQuery.disableAnimationsOf(context)),
              child: Stack(fit: StackFit.expand, children: [
                if (_hasUnlockedOnce)
                  TickerMode(
                    enabled: !obscured,
                    child: Offstage(
                      offstage: obscured,
                      child: child ?? const SizedBox.shrink(),
                    ),
                  ),
                if (obscured && !showRecentsCurtain)
                  ColoredBox(color: Theme.of(context).colorScheme.surface),
                if (showRecentsCurtain)
                  PrivacyRecentsCurtain(appLockEnabled: appLockEnabled),
                if (isLocked && lockState.initialized)
                  const PrivacyLockOverlay(),
              ])),
        );
      },
    );
  }
}

class _PrivacyBackDispatcher extends RootBackButtonDispatcher {
  _PrivacyBackDispatcher(this.isLocked);
  final bool Function() isLocked;
  @override
  Future<bool> invokeCallback(Future<bool> defaultValue) =>
      isLocked() ? Future.value(true) : super.invokeCallback(defaultValue);
}

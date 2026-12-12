import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/security/app_lock_service.dart';
import '../../../core/security/privacy_platform_service.dart';

final privacyPlatformServiceProvider = Provider<PrivacyPlatformService>(
    (ref) => const MethodChannelPrivacyPlatformService());

final appLockServiceProvider =
    Provider<AppLockService>((ref) => AppLockService());

final biometricsAvailableProvider = FutureProvider<bool>(
    (ref) => ref.watch(privacyPlatformServiceProvider).canCheckBiometrics());

final deviceCredentialAvailableProvider = FutureProvider<bool>((ref) => ref
    .watch(privacyPlatformServiceProvider)
    .canAuthenticateDeviceCredential());

@immutable
class AppLockUiState {
  const AppLockUiState({
    this.isLocked = false,
    this.initialized = false,
    this.backgroundedAt,
    this.pinHealth = PinStorageHealth.valid,
    this.lockout = PinLockoutStatus.none,
  });

  final bool isLocked;
  final bool initialized;
  final DateTime? backgroundedAt;
  final PinStorageHealth pinHealth;
  final PinLockoutStatus lockout;

  AppLockUiState copyWith({
    bool? isLocked,
    bool? initialized,
    DateTime? backgroundedAt,
    bool clearBackgroundedAt = false,
    PinStorageHealth? pinHealth,
    PinLockoutStatus? lockout,
  }) =>
      AppLockUiState(
        isLocked: isLocked ?? this.isLocked,
        initialized: initialized ?? this.initialized,
        backgroundedAt: clearBackgroundedAt
            ? null
            : (backgroundedAt ?? this.backgroundedAt),
        pinHealth: pinHealth ?? this.pinHealth,
        lockout: lockout ?? this.lockout,
      );
}

final appLockControllerProvider =
    NotifierProvider<AppLockController, AppLockUiState>(AppLockController.new);

class AppLockController extends Notifier<AppLockUiState> {
  int _generation = 0;
  int _externalFlowDepth = 0;
  DateTime? _externalFlowBackgroundedAt;
  bool _externalFlowLockEnabled = false;
  int _externalFlowTimeout = 0;

  /// Maximum grace period an external OS dialog (e.g., SAF file picker) may
  /// suppress auto-lock before Kitsu fails closed on return.
  static const Duration maxExternalFlowGrace = Duration(seconds: 90);

  bool get isExternalSystemFlowActive => _externalFlowDepth > 0;

  @override
  AppLockUiState build() => const AppLockUiState();

  /// Marks an external OS dialog (BiometricPrompt, Device Credential, SAF picker,
  /// Share sheet) as active so brief transient lifecycle transitions do not
  /// falsely re-lock the app. If the user leaves the app beyond
  /// [maxExternalFlowGrace], background lock is still enforced upon completion.
  Future<T> runWithoutAutoLock<T>(Future<T> Function() action) async {
    _externalFlowDepth += 1;
    try {
      return await action();
    } finally {
      _externalFlowDepth = _externalFlowDepth > 0 ? _externalFlowDepth - 1 : 0;
      if (_externalFlowDepth == 0) {
        final bgAt = _externalFlowBackgroundedAt;
        _externalFlowBackgroundedAt = null;
        if (bgAt != null && _externalFlowLockEnabled) {
          final now = DateTime.now();
          if (now.difference(bgAt) >= maxExternalFlowGrace) {
            // Android may resume before the picker completes. In that case
            // there is no second resume event to consume the timestamp.
            if (AppLockService.shouldLockAfterBackground(
                backgroundedAt: bgAt,
                now: now,
                timeoutSeconds: _externalFlowTimeout)) {
              if (!state.isLocked) lockNow();
            } else {
              state = state.copyWith(backgroundedAt: bgAt);
            }
          }
        }
      }
    }
  }

  /// Fail-closed initialization: when [appLockEnabled] is true, the app ALWAYS
  /// remains locked even if the stored PIN record is missing, damaged, or
  /// Android Keystore throws an error.
  Future<void> initializeLockState({required bool appLockEnabled}) async {
    final generation = ++_generation;
    if (!appLockEnabled) {
      state = const AppLockUiState(initialized: true);
      return;
    }
    state = state.copyWith(isLocked: true, initialized: false);
    final service = ref.read(appLockServiceProvider);
    final health = await service.checkPinHealth();
    final lockout = await service.readLockoutStatus();
    if (generation == _generation) {
      state = AppLockUiState(
        isLocked: true,
        initialized: true,
        backgroundedAt: state.backgroundedAt,
        pinHealth: health,
        lockout: lockout,
      );
    }
  }

  Future<void> refreshPinHealthAndLockout({DateTime? now}) async {
    final generation = _generation;
    final service = ref.read(appLockServiceProvider);
    final health = await service.checkPinHealth();
    final lockout = await service.readLockoutStatus(now: now);
    if (generation == _generation) {
      state = state.copyWith(pinHealth: health, lockout: lockout);
    }
  }

  void onAppBackgrounded(
    DateTime now, {
    bool appLockEnabled = false,
    int timeoutSeconds = 30,
  }) {
    if (isExternalSystemFlowActive) {
      _externalFlowBackgroundedAt ??= now;
      _externalFlowLockEnabled = appLockEnabled;
      _externalFlowTimeout = timeoutSeconds;
      return;
    }
    final lockImmediately =
        appLockEnabled && timeoutSeconds == 0 && state.initialized;
    // Never overwrite an earlier background timestamp (e.g., paused -> hidden
    // on resume in Flutter 3.13+ would otherwise reset elapsed timeout to 0).
    state = state.copyWith(
      isLocked: state.isLocked || lockImmediately,
      backgroundedAt: state.backgroundedAt ?? now,
    );
  }

  Future<void> onAppResumed({
    required DateTime now,
    required bool appLockEnabled,
    required int timeoutSeconds,
  }) async {
    if (isExternalSystemFlowActive) {
      _externalFlowLockEnabled = appLockEnabled;
      _externalFlowTimeout = timeoutSeconds;
      final start = _externalFlowBackgroundedAt;
      if (start != null && now.difference(start) >= maxExternalFlowGrace) {
        _externalFlowBackgroundedAt = null;
        state = state.copyWith(backgroundedAt: start);
      } else {
        return;
      }
    }
    final backgroundedAt = state.backgroundedAt;
    state = state.copyWith(clearBackgroundedAt: true);
    if (!appLockEnabled) return;
    if (state.isLocked) {
      if (!state.initialized) {
        await initializeLockState(appLockEnabled: true);
      } else {
        await refreshPinHealthAndLockout(now: now);
      }
      return;
    }
    if (!AppLockService.shouldLockAfterBackground(
      backgroundedAt: backgroundedAt,
      now: now,
      timeoutSeconds: timeoutSeconds,
    )) {
      return;
    }
    final generation = ++_generation;
    state = state.copyWith(isLocked: true);
    final service = ref.read(appLockServiceProvider);
    final health = await service.checkPinHealth();
    final lockout = await service.readLockoutStatus(now: now);
    if (generation == _generation) {
      // Fail-closed: always stay locked once auto-lock triggers.
      state = AppLockUiState(
        isLocked: true,
        initialized: true,
        backgroundedAt: state.backgroundedAt,
        pinHealth: health,
        lockout: lockout,
      );
    }
  }

  Future<PinVerificationResult> unlockWithPinAttempt(
    String pin, {
    DateTime? now,
  }) async {
    final generation = _generation;
    final result =
        await ref.read(appLockServiceProvider).verifyPinAttempt(pin, now: now);
    if (generation != _generation) return result;
    switch (result.status) {
      case PinVerificationStatus.verified:
        unlockDirect();
      case PinVerificationStatus.wrongPin:
      case PinVerificationStatus.lockedOut:
        state = state.copyWith(lockout: result.lockout);
      case PinVerificationStatus.pinUnavailable:
        state = state.copyWith(
          pinHealth: PinStorageHealth.missingOrCorrupted,
          lockout: result.lockout,
        );
      case PinVerificationStatus.storageError:
        state = state.copyWith(
          pinHealth: PinStorageHealth.storageError,
          lockout: result.lockout,
        );
    }
    return result;
  }

  Future<bool> unlockWithPin(String pin, {DateTime? now}) async {
    final result = await unlockWithPinAttempt(pin, now: now);
    return result.isVerified;
  }

  Future<bool> authenticateWithBiometrics({
    required String title,
    String? subtitle,
    required String negativeText,
  }) async {
    if (isExternalSystemFlowActive) return false;
    return runWithoutAutoLock(
      () => ref.read(privacyPlatformServiceProvider).authenticateBiometric(
            title: title,
            subtitle: subtitle,
            negativeText: negativeText,
          ),
    );
  }

  Future<bool> authenticateWithDeviceCredential({
    required String title,
    String? subtitle,
  }) async {
    if (isExternalSystemFlowActive) return false;
    return runWithoutAutoLock(
      () =>
          ref.read(privacyPlatformServiceProvider).authenticateDeviceCredential(
                title: title,
                subtitle: subtitle,
              ),
    );
  }

  Future<bool> unlockWithBiometrics({
    required String title,
    String? subtitle,
    required String negativeText,
  }) async {
    final generation = _generation;
    final success = await authenticateWithBiometrics(
      title: title,
      subtitle: subtitle,
      negativeText: negativeText,
    );
    if (success && generation == _generation) {
      await ref.read(appLockServiceProvider).clearLockout();
      unlockDirect();
      return true;
    }
    return false;
  }

  /// Recovers a forgotten PIN using native Android device authentication
  /// (ONLY callable when explicitly pre-enabled by the user in Settings).
  /// Preserves all profiles, bookmarks, tags, history, and settings.
  Future<bool> recoverPinWithDeviceCredential({
    required String title,
    String? subtitle,
    required Future<String?> Function() promptNewPin,
  }) async {
    final generation = _generation;
    final authenticated = await authenticateWithDeviceCredential(
      title: title,
      subtitle: subtitle,
    );
    if (!authenticated || generation != _generation) return false;
    final newPin = await promptNewPin();
    if (newPin == null || !AppLockService.isValidPinFormat(newPin)) {
      return false;
    }
    await ref.read(appLockServiceProvider).setPin(newPin);
    if (generation == _generation) {
      unlockDirect();
      return true;
    }
    return false;
  }

  void lockNow({
    PinStorageHealth pinHealth = PinStorageHealth.valid,
    PinLockoutStatus? lockout,
  }) {
    _generation++;
    state = AppLockUiState(
      isLocked: true,
      initialized: true,
      backgroundedAt: state.backgroundedAt,
      pinHealth: pinHealth,
      lockout: lockout ?? state.lockout,
    );
  }

  void unlockDirect() {
    _generation++;
    state = const AppLockUiState(
      initialized: true,
      pinHealth: PinStorageHealth.valid,
      lockout: PinLockoutStatus.none,
    );
  }
}

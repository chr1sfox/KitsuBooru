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

@immutable
class AppLockUiState {
  const AppLockUiState(
      {this.isLocked = false, this.initialized = false, this.backgroundedAt});
  final bool isLocked;
  final bool initialized;
  final DateTime? backgroundedAt;
}

final appLockControllerProvider =
    NotifierProvider<AppLockController, AppLockUiState>(AppLockController.new);

class AppLockController extends Notifier<AppLockUiState> {
  int _generation = 0;
  bool _biometricInProgress = false;

  @override
  AppLockUiState build() => const AppLockUiState();

  Future<void> initializeLockState({required bool appLockEnabled}) async {
    final generation = ++_generation;
    if (!appLockEnabled) {
      state = const AppLockUiState(initialized: true);
      return;
    }
    state =
        AppLockUiState(isLocked: true, backgroundedAt: state.backgroundedAt);
    final hasPin = await ref.read(appLockServiceProvider).hasPin();
    if (generation == _generation) {
      state = AppLockUiState(
          isLocked: hasPin,
          initialized: true,
          backgroundedAt: state.backgroundedAt);
    }
  }

  void onAppBackgrounded(
    DateTime now, {
    bool appLockEnabled = false,
    int timeoutSeconds = 30,
  }) {
    if (_biometricInProgress) return;
    final lockImmediately =
        appLockEnabled && timeoutSeconds == 0 && state.initialized;
    state = AppLockUiState(
        isLocked: state.isLocked || lockImmediately,
        initialized: state.initialized,
        backgroundedAt: now);
  }

  Future<void> onAppResumed(
      {required DateTime now,
      required bool appLockEnabled,
      required int timeoutSeconds}) async {
    if (_biometricInProgress) return;
    final backgroundedAt = state.backgroundedAt;
    state = AppLockUiState(
        isLocked: state.isLocked, initialized: state.initialized);
    if (!appLockEnabled) return;
    if (state.isLocked) {
      if (!state.initialized) {
        await initializeLockState(appLockEnabled: true);
      }
      return;
    }
    if (!AppLockService.shouldLockAfterBackground(
        backgroundedAt: backgroundedAt,
        now: now,
        timeoutSeconds: timeoutSeconds)) return;
    final generation = ++_generation;
    state = AppLockUiState(isLocked: true, initialized: state.initialized);
    final hasPin = await ref.read(appLockServiceProvider).hasPin();
    if (generation == _generation) {
      state = AppLockUiState(
          isLocked: hasPin,
          initialized: true,
          backgroundedAt: state.backgroundedAt);
    }
  }

  Future<bool> unlockWithPin(String pin) async {
    final generation = _generation;
    final success = await ref.read(appLockServiceProvider).verifyPin(pin);
    if (success && generation == _generation) {
      unlockDirect();
      return true;
    }
    return false;
  }

  Future<bool> authenticateWithBiometrics(
      {required String title,
      String? subtitle,
      required String negativeText}) async {
    if (_biometricInProgress) return false;
    _biometricInProgress = true;
    try {
      return await ref
          .read(privacyPlatformServiceProvider)
          .authenticateBiometric(
              title: title, subtitle: subtitle, negativeText: negativeText);
    } finally {
      _biometricInProgress = false;
    }
  }

  Future<bool> unlockWithBiometrics(
      {required String title,
      String? subtitle,
      required String negativeText}) async {
    final generation = _generation;
    final success = await authenticateWithBiometrics(
        title: title, subtitle: subtitle, negativeText: negativeText);
    if (success && generation == _generation) {
      unlockDirect();
      return true;
    }
    return false;
  }

  void lockNow() {
    _generation++;
    state = AppLockUiState(
        isLocked: true,
        initialized: true,
        backgroundedAt: state.backgroundedAt);
  }

  void unlockDirect() {
    _generation++;
    state = const AppLockUiState(initialized: true);
  }
}

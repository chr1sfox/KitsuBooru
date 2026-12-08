import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/security/app_lock_service.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../settings/providers/settings_providers.dart';
import '../providers/privacy_providers.dart';

enum _RecoveryPinStage { none, enterNewPin, confirmNewPin }

class PrivacyLockOverlay extends ConsumerStatefulWidget {
  const PrivacyLockOverlay({super.key});

  @override
  ConsumerState<PrivacyLockOverlay> createState() => _PrivacyLockOverlayState();
}

class _PrivacyLockOverlayState extends ConsumerState<PrivacyLockOverlay>
    with WidgetsBindingObserver {
  String pin = '';
  bool wrong = false;
  bool busy = false;
  bool submittingPin = false;
  bool prompted = false;
  _RecoveryPinStage _recoveryStage = _RecoveryPinStage.none;
  String? _recoveryFirstPin;
  String? _recoveryError;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(ref
          .read(appLockControllerProvider.notifier)
          .refreshPinHealthAndLockout());
      if (!prompted) {
        setState(() {});
      }
    }
  }

  void _syncCountdownTimer(PinLockoutStatus lockout) {
    if (lockout.isLockedOut) {
      _countdownTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) {
          _countdownTimer?.cancel();
          _countdownTimer = null;
          return;
        }
        final until = ref.read(appLockControllerProvider).lockout.lockedUntil;
        if (until == null || !until.isAfter(DateTime.now().toUtc())) {
          _countdownTimer?.cancel();
          _countdownTimer = null;
          unawaited(ref
              .read(appLockControllerProvider.notifier)
              .refreshPinHealthAndLockout());
        } else {
          setState(() {});
        }
      });
    } else {
      _countdownTimer?.cancel();
      _countdownTimer = null;
    }
  }

  int _remainingLockoutSeconds(PinLockoutStatus lockout) {
    if (!lockout.isLockedOut) return 0;
    final until = lockout.lockedUntil;
    if (until != null) {
      final diffMs = until.difference(DateTime.now().toUtc()).inMilliseconds;
      if (diffMs <= 0) return 0;
      return (diffMs + 999) ~/ 1000;
    }
    return (lockout.remaining.inMilliseconds + 999) ~/ 1000;
  }

  String _formatLockout(AppLocalizations l, int totalSeconds) {
    if (totalSeconds >= 60) {
      final minutes = totalSeconds ~/ 60;
      final seconds = totalSeconds % 60;
      return l.privacyLockoutMinutesMessage(minutes, seconds);
    }
    return l.privacyLockoutMessage(totalSeconds);
  }

  Future<void> biometric() async {
    if (busy) return;
    setState(() => busy = true);
    final l = AppLocalizations.of(context);
    await ref.read(appLockControllerProvider.notifier).unlockWithBiometrics(
          title: l.privacyLockTitle,
          subtitle: l.privacyBiometricReason,
          negativeText: MaterialLocalizations.of(context).cancelButtonLabel,
        );
    if (mounted) setState(() => busy = false);
  }

  /// Authenticates with native Android system lock and transitions to the
  /// inline 2-step new PIN pad (works safely inside `MaterialApp.builder`
  /// without requiring an outer `Navigator` ancestor).
  Future<void> recoverPin() async {
    if (busy) return;
    setState(() => busy = true);
    final l = AppLocalizations.of(context);
    try {
      final authenticated = await ref
          .read(appLockControllerProvider.notifier)
          .authenticateWithDeviceCredential(
            title: l.privacyPinRecoveryTitle,
            subtitle: l.privacyRecoveryReason,
          );
      if (authenticated && mounted) {
        setState(() {
          _recoveryStage = _RecoveryPinStage.enterNewPin;
          _recoveryFirstPin = null;
          _recoveryError = null;
          pin = '';
          wrong = false;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _cancelRecovery() {
    setState(() {
      _recoveryStage = _RecoveryPinStage.none;
      _recoveryFirstPin = null;
      _recoveryError = null;
      pin = '';
      wrong = false;
    });
  }

  Future<void> submit() async {
    if (busy || pin.length < 4) return;
    final l = AppLocalizations.of(context);

    if (_recoveryStage == _RecoveryPinStage.enterNewPin) {
      setState(() {
        _recoveryFirstPin = pin;
        _recoveryStage = _RecoveryPinStage.confirmNewPin;
        _recoveryError = null;
        pin = '';
      });
      return;
    }

    if (_recoveryStage == _RecoveryPinStage.confirmNewPin) {
      if (pin != _recoveryFirstPin) {
        setState(() {
          _recoveryError = l.privacyPinMismatchError;
          pin = '';
        });
        return;
      }
      setState(() {
        busy = true;
        submittingPin = true;
        _recoveryError = null;
      });
      try {
        await ref.read(appLockServiceProvider).setPin(pin);
        ref.read(appLockControllerProvider.notifier).unlockDirect();
        if (mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(content: Text(l.privacyRecoverySuccess)),
          );
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _recoveryError = l.errorStorage;
            pin = '';
          });
        }
      } finally {
        if (mounted) {
          setState(() {
            busy = false;
            submittingPin = false;
          });
        }
      }
      return;
    }

    setState(() {
      busy = true;
      submittingPin = true;
    });
    final result = await ref
        .read(appLockControllerProvider.notifier)
        .unlockWithPinAttempt(pin);
    if (mounted) {
      setState(() {
        busy = false;
        submittingPin = false;
        if (!result.isVerified) {
          wrong = result.status == PinVerificationStatus.wrongPin;
          pin = '';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final lockState = ref.watch(appLockControllerProvider);
    final prefs = ref.watch(kitsuSettingsControllerProvider).valueOrNull;
    final biometricEnabled = prefs?.biometricUnlockEnabled ?? false;
    final recoveryEnabled = prefs?.pinRecoveryEnabled ?? false;
    final inRecovery = _recoveryStage != _RecoveryPinStage.none;
    final pinHealthy =
        inRecovery || lockState.pinHealth == PinStorageHealth.valid;
    final remainingSeconds =
        inRecovery ? 0 : _remainingLockoutSeconds(lockState.lockout);
    final isLockedOut = !inRecovery && remainingSeconds > 0;
    _syncCountdownTimer(lockState.lockout);

    final showBiometric = !inRecovery &&
        pinHealthy &&
        biometricEnabled &&
        ref.watch(biometricsAvailableProvider).valueOrNull == true;
    final showRecovery = !inRecovery &&
        recoveryEnabled &&
        ref.watch(deviceCredentialAvailableProvider).valueOrNull == true;
    final lifecycle =
        WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed;
    if (showBiometric &&
        !prompted &&
        lockState.initialized &&
        lockState.isLocked &&
        lifecycle == AppLifecycleState.resumed &&
        !Platform.environment.containsKey('FLUTTER_TEST')) {
      prompted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) biometric();
      });
    }

    Widget digit(String value) => TextButton(
          onPressed: busy || isLockedOut || !pinHealthy || pin.length == 6
              ? null
              : () => setState(() {
                    pin += value;
                    wrong = false;
                    _recoveryError = null;
                  }),
          child: Text(value, style: Theme.of(context).textTheme.headlineSmall),
        );

    final title = switch (_recoveryStage) {
      _RecoveryPinStage.enterNewPin => l.privacyPinChangeTitle,
      _RecoveryPinStage.confirmNewPin => l.privacyPinConfirmTitle,
      _RecoveryPinStage.none =>
        pinHealthy ? l.privacyLockTitle : l.privacyCorruptedPinTitle,
    };

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: colors.surface,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: pinHealthy
                            ? colors.primaryContainer
                            : colors.errorContainer,
                        child: Icon(
                          inRecovery
                              ? Icons.password_rounded
                              : pinHealthy
                                  ? Icons.lock_rounded
                                  : Icons.gpp_maybe_rounded,
                          color: pinHealthy
                              ? colors.onPrimaryContainer
                              : colors.onErrorContainer,
                          size: 32,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      if (!pinHealthy) ...[
                        Text(
                          l.privacyCorruptedPinBody,
                          textAlign: TextAlign.center,
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.tonalIcon(
                          key: const Key('privacy-health-retry-btn'),
                          onPressed: busy
                              ? null
                              : () async {
                                  setState(() => busy = true);
                                  await ref
                                      .read(appLockControllerProvider.notifier)
                                      .refreshPinHealthAndLockout();
                                  if (mounted) setState(() => busy = false);
                                },
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(l.privacyStorageErrorRetry),
                        ),
                      ] else ...[
                        Text(
                          inRecovery
                              ? l.privacyPinFormatHint
                              : l.privacyEnterPinPrompt,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(
                            6,
                            (i) => Container(
                              margin: const EdgeInsets.symmetric(horizontal: 6),
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: i < pin.length
                                    ? colors.primary
                                    : colors.surfaceContainerHighest,
                              ),
                            ),
                          ),
                        ),
                        if (_recoveryError != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(
                              _recoveryError!,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: colors.error),
                            ),
                          )
                        else if (isLockedOut)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(
                              _formatLockout(l, remainingSeconds),
                              key: const Key('privacy-lockout-banner'),
                              textAlign: TextAlign.center,
                              style: TextStyle(color: colors.error),
                            ),
                          )
                        else if (wrong)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(
                              l.privacyWrongPinError,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: colors.error),
                            ),
                          ),
                        const SizedBox(height: 16),
                        for (var row = 0; row < 3; row++)
                          Row(children: [
                            for (var col = 1; col <= 3; col++)
                              Expanded(child: digit('${row * 3 + col}')),
                          ]),
                        Row(children: [
                          Expanded(
                            child: showBiometric
                                ? IconButton(
                                    key: const Key('privacy-biometric-btn'),
                                    tooltip: l.privacyUnlockWithBiometrics,
                                    onPressed: busy ? null : biometric,
                                    icon: const Icon(Icons.fingerprint_rounded),
                                  )
                                : const SizedBox(),
                          ),
                          Expanded(child: digit('0')),
                          Expanded(
                            child: IconButton(
                              onPressed: busy || isLockedOut || pin.isEmpty
                                  ? null
                                  : () => setState(() {
                                        pin = pin.substring(0, pin.length - 1);
                                        wrong = false;
                                        _recoveryError = null;
                                      }),
                              icon: const Icon(Icons.backspace_outlined),
                            ),
                          ),
                        ]),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            key: const Key('privacy-pin-submit'),
                            onPressed: busy || isLockedOut || pin.length < 4
                                ? null
                                : submit,
                            child: submittingPin
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(MaterialLocalizations.of(context)
                                    .okButtonLabel),
                          ),
                        ),
                        if (inRecovery) ...[
                          const SizedBox(height: 8),
                          TextButton(
                            key: const Key('privacy-pin-recovery-cancel'),
                            onPressed: busy ? null : _cancelRecovery,
                            child: Text(MaterialLocalizations.of(context)
                                .cancelButtonLabel),
                          ),
                        ],
                      ],
                      if (showRecovery) ...[
                        const SizedBox(height: 16),
                        TextButton.icon(
                          key: const Key('privacy-pin-recovery-btn'),
                          onPressed: busy ? null : recoverPin,
                          icon: const Icon(Icons.verified_user_outlined,
                              size: 18),
                          label: Text(
                            l.privacyForgotPinAction,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

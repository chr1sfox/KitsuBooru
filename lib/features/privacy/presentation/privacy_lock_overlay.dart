import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../settings/providers/settings_providers.dart';
import '../providers/privacy_providers.dart';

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
  bool prompted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !prompted && mounted) {
      setState(() {});
    }
  }

  Future<void> biometric() async {
    if (busy) return;
    setState(() => busy = true);
    final l = AppLocalizations.of(context);
    await ref.read(appLockControllerProvider.notifier).unlockWithBiometrics(
        title: l.privacyLockTitle,
        subtitle: l.privacyBiometricReason,
        negativeText: MaterialLocalizations.of(context).cancelButtonLabel);
    if (mounted) setState(() => busy = false);
  }

  Future<void> submit() async {
    if (busy || pin.length < 4) return;
    setState(() => busy = true);
    final ok =
        await ref.read(appLockControllerProvider.notifier).unlockWithPin(pin);
    if (mounted) {
      setState(() {
        busy = false;
        if (!ok) {
          wrong = true;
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
    final enabled = ref
            .watch(kitsuSettingsControllerProvider)
            .valueOrNull
            ?.biometricUnlockEnabled ??
        false;
    final showBiometric =
        enabled && ref.watch(biometricsAvailableProvider).valueOrNull == true;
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
        onPressed: busy || pin.length == 6
            ? null
            : () => setState(() {
                  pin += value;
                  wrong = false;
                }),
        child: Text(value, style: Theme.of(context).textTheme.headlineSmall));
    return PopScope(
        canPop: false,
        child: Material(
            color: colors.surface,
            child: SafeArea(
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
                                          backgroundColor:
                                              colors.primaryContainer,
                                          child: Icon(Icons.lock_rounded,
                                              color: colors.onPrimaryContainer,
                                              size: 32)),
                                      const SizedBox(height: 16),
                                      Text(l.privacyLockTitle,
                                          style: Theme.of(context)
                                              .textTheme
                                              .headlineSmall),
                                      const SizedBox(height: 8),
                                      Text(l.privacyEnterPinPrompt),
                                      const SizedBox(height: 20),
                                      Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: List.generate(
                                              6,
                                              (i) => Container(
                                                  margin: const EdgeInsets
                                                      .symmetric(horizontal: 6),
                                                  width: 12,
                                                  height: 12,
                                                  decoration: BoxDecoration(
                                                      shape: BoxShape.circle,
                                                      color: i < pin.length
                                                          ? colors.primary
                                                          : colors
                                                              .surfaceContainerHighest)))),
                                      if (wrong)
                                        Padding(
                                            padding:
                                                const EdgeInsets.only(top: 12),
                                            child: Text(l.privacyWrongPinError,
                                                style: TextStyle(
                                                    color: colors.error))),
                                      const SizedBox(height: 16),
                                      for (var row = 0; row < 3; row++)
                                        Row(children: [
                                          for (var col = 1; col <= 3; col++)
                                            Expanded(
                                                child:
                                                    digit('${row * 3 + col}'))
                                        ]),
                                      Row(children: [
                                        Expanded(
                                            child: showBiometric
                                                ? IconButton(
                                                    key: const Key(
                                                        'privacy-biometric-btn'),
                                                    tooltip: l
                                                        .privacyUnlockWithBiometrics,
                                                    onPressed:
                                                        busy ? null : biometric,
                                                    icon: const Icon(Icons
                                                        .fingerprint_rounded))
                                                : const SizedBox()),
                                        Expanded(child: digit('0')),
                                        Expanded(
                                            child: IconButton(
                                                onPressed: busy || pin.isEmpty
                                                    ? null
                                                    : () => setState(() {
                                                          pin = pin.substring(0,
                                                              pin.length - 1);
                                                          wrong = false;
                                                        }),
                                                icon: const Icon(
                                                    Icons.backspace_outlined)))
                                      ]),
                                      const SizedBox(height: 16),
                                      SizedBox(
                                          width: double.infinity,
                                          child: FilledButton(
                                              key: const Key(
                                                  'privacy-pin-submit'),
                                              onPressed: busy || pin.length < 4
                                                  ? null
                                                  : submit,
                                              child: Text(
                                                  MaterialLocalizations.of(
                                                          context)
                                                      .okButtonLabel))),
                                    ]))))))));
  }
}

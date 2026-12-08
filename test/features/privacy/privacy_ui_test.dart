import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/core/security/app_lock_service.dart';
import 'package:kitsu/core/security/privacy_platform_service.dart';
import 'package:kitsu/features/privacy/privacy.dart';
import 'package:kitsu/features/settings/settings.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';

class FakeLock extends AppLockService {
  FakeLock() : super(secretStore: InMemoryPrivacySecretStore());

  String? pin;
  PinStorageHealth healthOverride = PinStorageHealth.valid;
  bool useHealthOverride = false;
  int failedAttempts = 0;
  DateTime? lockedUntil;

  @override
  Future<bool> hasPin() async => pin != null;

  @override
  Future<PinStorageHealth> checkPinHealth() async {
    if (useHealthOverride) return healthOverride;
    return pin != null
        ? PinStorageHealth.valid
        : PinStorageHealth.missingOrCorrupted;
  }

  @override
  Future<PinLockoutStatus> readLockoutStatus({DateTime? now}) async {
    final current = (now ?? DateTime.now()).toUtc();
    if (lockedUntil != null && lockedUntil!.isAfter(current)) {
      return PinLockoutStatus(
        failedAttempts: failedAttempts,
        remaining: lockedUntil!.difference(current),
        lockedUntil: lockedUntil,
      );
    }
    return PinLockoutStatus(failedAttempts: failedAttempts);
  }

  @override
  Future<void> clearLockout() async {
    failedAttempts = 0;
    lockedUntil = null;
  }

  @override
  Future<void> setPin(String value) async {
    pin = value;
    useHealthOverride = false;
    await clearLockout();
  }

  @override
  Future<PinVerificationResult> verifyPinAttempt(String value,
      {DateTime? now}) async {
    final current = (now ?? DateTime.now()).toUtc();
    final status = await readLockoutStatus(now: current);
    if (status.isLockedOut) {
      return PinVerificationResult(
        status: PinVerificationStatus.lockedOut,
        lockout: status,
      );
    }
    if (pin == null) {
      return const PinVerificationResult(
          status: PinVerificationStatus.pinUnavailable);
    }
    if (pin == value) {
      await clearLockout();
      return const PinVerificationResult(
          status: PinVerificationStatus.verified);
    }
    failedAttempts += 1;
    final cooldown = AppLockService.lockoutDurationForAttempts(failedAttempts);
    lockedUntil = cooldown > Duration.zero ? current.add(cooldown) : null;
    final next = PinLockoutStatus(
      failedAttempts: failedAttempts,
      remaining: cooldown,
      lockedUntil: lockedUntil,
    );
    return PinVerificationResult(
      status: next.isLockedOut
          ? PinVerificationStatus.lockedOut
          : PinVerificationStatus.wrongPin,
      lockout: next,
    );
  }

  @override
  Future<bool> verifyPin(String value, {DateTime? now}) async =>
      (await verifyPinAttempt(value, now: now)).isVerified;

  @override
  Future<void> clearPin() async {
    pin = null;
    await clearLockout();
  }
}

class FakePlatform implements PrivacyPlatformService {
  bool biometricsAvailable = true;
  bool deviceCredentialAvailable = true;
  bool biometricAuthResult = true;
  bool deviceCredentialAuthResult = true;
  int deviceCredentialCalls = 0;

  @override
  Future<void> setFlagSecure(bool value) async {}

  @override
  Future<void> setRecentsPrivacy(bool value) async {}

  @override
  Future<bool> canCheckBiometrics() async => biometricsAvailable;

  @override
  Future<bool> authenticateBiometric({
    required String title,
    String? subtitle,
    required String negativeText,
  }) async =>
      biometricAuthResult;

  @override
  Future<bool> canAuthenticateDeviceCredential() async =>
      deviceCredentialAvailable;

  @override
  Future<bool> authenticateDeviceCredential({
    required String title,
    String? subtitle,
  }) async {
    deviceCredentialCalls += 1;
    return deviceCredentialAuthResult;
  }
}

class FakeCache extends StorageCacheService {
  @override
  Future<int> approximateDiskCacheBytes() async => 0;
}

void main() {
  late KitsuDatabase db;
  late ProviderContainer container;
  late FakeLock lock;
  late FakePlatform platform;

  setUp(() {
    db = KitsuDatabase.forTesting(NativeDatabase.memory());
    lock = FakeLock();
    platform = FakePlatform();
    container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      appLockServiceProvider.overrideWithValue(lock),
      privacyPlatformServiceProvider.overrideWithValue(platform),
      storageCacheServiceProvider.overrideWithValue(FakeCache()),
    ]);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Widget app(Widget child) => UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: child,
        ),
      );

  Future<void> waitDb(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pumpAndSettle();
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)));
    }
    await tester.pumpAndSettle();
  }

  test('lifecycle honors timeouts and clears timestamps', () async {
    lock.pin = '1234';
    final controller = container.read(appLockControllerProvider.notifier);
    await controller.initializeLockState(appLockEnabled: true);
    expect(container.read(appLockControllerProvider).isLocked, true);
    expect(await controller.unlockWithPin('1234'), true);
    final start = DateTime(2026, 1, 1);
    controller.onAppBackgrounded(start);
    await controller.onAppResumed(
      now: start.add(const Duration(seconds: 29)),
      appLockEnabled: true,
      timeoutSeconds: 30,
    );
    expect(container.read(appLockControllerProvider).isLocked, false);
    expect(container.read(appLockControllerProvider).backgroundedAt, isNull);
    controller.onAppBackgrounded(start);
    await controller.onAppResumed(
      now: start.add(const Duration(seconds: 30)),
      appLockEnabled: true,
      timeoutSeconds: 30,
    );
    expect(container.read(appLockControllerProvider).isLocked, true);
    await controller.initializeLockState(appLockEnabled: false);
    expect(container.read(appLockControllerProvider).isLocked, false);
  });

  test('fail-closed: missing or corrupted PIN or storage error stays locked',
      () async {
    final controller = container.read(appLockControllerProvider.notifier);
    // Missing PIN while appLockEnabled is true MUST NOT auto-unlock.
    lock.pin = null;
    await controller.initializeLockState(appLockEnabled: true);
    expect(container.read(appLockControllerProvider).isLocked, isTrue);
    expect(
      container.read(appLockControllerProvider).pinHealth,
      PinStorageHealth.missingOrCorrupted,
    );

    // Storage error while appLockEnabled is true MUST NOT auto-unlock.
    lock.useHealthOverride = true;
    lock.healthOverride = PinStorageHealth.storageError;
    await controller.initializeLockState(appLockEnabled: true);
    expect(container.read(appLockControllerProvider).isLocked, isTrue);
    expect(
      container.read(appLockControllerProvider).pinHealth,
      PinStorageHealth.storageError,
    );
  });

  testWidgets('wrong PIN is rejected and correct PIN unlocks', (tester) async {
    lock.pin = '1234';
    container.read(appLockControllerProvider.notifier).lockNow();
    await tester.pumpWidget(app(const PrivacyLockOverlay()));
    for (final digit in ['4', '3', '2', '1']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.tap(find.byKey(const Key('privacy-pin-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Incorrect PIN. Try again.'), findsOneWidget);
    expect(container.read(appLockControllerProvider).isLocked, true);
    for (final digit in ['1', '2', '3', '4']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.tap(find.byKey(const Key('privacy-pin-submit')));
    await tester.pumpAndSettle();
    expect(container.read(appLockControllerProvider).isLocked, false);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'corrupted PIN overlay stays locked with no bypass when recovery is disabled',
      (tester) async {
    await tester
        .runAsync(() => container.read(kitsuSettingsControllerProvider.future));
    container
        .read(appLockControllerProvider.notifier)
        .lockNow(pinHealth: PinStorageHealth.missingOrCorrupted);
    await tester.pumpWidget(app(const PrivacyLockOverlay()));
    await tester.pumpAndSettle();
    expect(find.text('Unable to verify PIN'), findsOneWidget);
    expect(find.byKey(const Key('privacy-pin-recovery-btn')), findsNothing);
    expect(container.read(appLockControllerProvider).isLocked, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'recovery via Android device credential resets PIN inline without Navigator and preserves data when pre-enabled',
      (tester) async {
    await tester
        .runAsync(() => container.read(kitsuSettingsControllerProvider.future));
    await tester.runAsync(() => container
        .read(kitsuSettingsControllerProvider.notifier)
        .setPinRecoveryEnabled(true));
    lock.pin = '1234';
    container.read(appLockControllerProvider.notifier).lockNow();

    // Render inside MaterialApp.builder (exact production topology — NO outer Navigator!).
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (_, __) => const PrivacyLockOverlay(),
          home: const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('privacy-pin-recovery-btn')), findsOneWidget);

    await tester.tap(find.byKey(const Key('privacy-pin-recovery-btn')));
    await tester.pumpAndSettle();
    expect(platform.deviceCredentialCalls, 1);

    // Inline 2-step new PIN pad (enter 5678, confirm 5678)
    for (final digit in ['5', '6', '7', '8']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.tap(find.byKey(const Key('privacy-pin-submit')));
    await tester.pumpAndSettle();
    for (final digit in ['5', '6', '7', '8']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.tap(find.byKey(const Key('privacy-pin-submit')));
    await tester.pumpAndSettle();

    expect(lock.pin, '5678');
    expect(container.read(appLockControllerProvider).isLocked, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('paused -> hidden sequence does not overwrite backgroundedAt timestamp',
      () async {
    lock.pin = '1234';
    final controller = container.read(appLockControllerProvider.notifier);
    await controller.initializeLockState(appLockEnabled: true);
    expect(await controller.unlockWithPin('1234'), isTrue);

    final pausedAt = DateTime(2026, 6, 1, 12, 0, 0);
    controller.onAppBackgrounded(pausedAt,
        appLockEnabled: true, timeoutSeconds: 30);
    // Subsequent background callback (e.g., hidden on resume) must keep pausedAt.
    controller.onAppBackgrounded(pausedAt.add(const Duration(seconds: 40)),
        appLockEnabled: true, timeoutSeconds: 30);
    await controller.onAppResumed(
      now: pausedAt.add(const Duration(seconds: 41)),
      appLockEnabled: true,
      timeoutSeconds: 30,
    );
    expect(container.read(appLockControllerProvider).isLocked, isTrue);
  });

  testWidgets('biometric button unlocks when enabled', (tester) async {
    await tester
        .runAsync(() => container.read(kitsuSettingsControllerProvider.future));
    await tester.runAsync(() => container
        .read(kitsuSettingsControllerProvider.notifier)
        .setBiometricUnlockEnabled(true));
    container.read(appLockControllerProvider.notifier).lockNow();
    await tester.pumpWidget(app(const PrivacyLockOverlay()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('privacy-biometric-btn')));
    await tester.pumpAndSettle();
    expect(container.read(appLockControllerProvider).isLocked, false);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('privacy switches and PIN dialogs persist settings',
      (tester) async {
    await tester
        .runAsync(() => container.read(kitsuSettingsControllerProvider.future));
    await tester.pumpWidget(app(SettingsScreen(
        labels: SettingsLabels(
            text: (key) => key.name, formatBytes: (b) => '$b'))));
    await tester.pumpAndSettle();
    Future<void> reveal(String key) async {
      await tester.scrollUntilVisible(find.byKey(Key(key)), 250,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
    }

    await reveal('settings-flag-secure');
    await tester.tap(find.byKey(const Key('settings-flag-secure')));
    await waitDb(tester);
    expect(
      container
          .read(kitsuSettingsControllerProvider)
          .requireValue
          .flagSecureEnabled,
      true,
    );
    await reveal('settings-app-lock');
    await tester.tap(find.byKey(const Key('settings-app-lock')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '1234');
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '1234');
    await tester.tap(find.text('OK').last);
    await waitDb(tester);
    expect(
      container
          .read(kitsuSettingsControllerProvider)
          .requireValue
          .appLockEnabled,
      true,
    );
    expect(lock.pin, '1234');

    // Enable PIN recovery (confirmation dialog + PIN verify)
    await reveal('settings-pin-recovery');
    await tester.tap(find.byKey(const Key('settings-pin-recovery')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '1234');
    await tester.tap(find.text('OK').last);
    await waitDb(tester);
    expect(
      container
          .read(kitsuSettingsControllerProvider)
          .requireValue
          .pinRecoveryEnabled,
      true,
    );

    await reveal('settings-change-pin');
    final changeChevron = find.descendant(
        of: find.byKey(const Key('settings-change-pin')),
        matching: find.byIcon(Icons.chevron_right_rounded));
    final changeRight = tester.getRect(changeChevron).right;
    await reveal('settings-app-lock-timeout');
    final timeoutChevron = find.descendant(
        of: find.byKey(const Key('settings-app-lock-timeout')),
        matching: find.byIcon(Icons.chevron_right_rounded));
    expect(tester.getRect(timeoutChevron).right, closeTo(changeRight, 0.01));

    await reveal('settings-app-lock');
    await tester.tap(find.byKey(const Key('settings-app-lock')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '1234');
    await tester.tap(find.text('OK').last);
    await waitDb(tester);
    expect(
      container
          .read(kitsuSettingsControllerProvider)
          .requireValue
          .appLockEnabled,
      false,
    );
    expect(
      container
          .read(kitsuSettingsControllerProvider)
          .requireValue
          .pinRecoveryEnabled,
      false,
    );
    expect(lock.pin, isNull);
    final row = await tester.runAsync(db.settingsDao.getSettings);
    expect(row!.cacheSettingsJson, contains('flagSecureEnabled'));
    expect(row.cacheSettingsJson, isNot(contains('1234')));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('immediate timeout locks on background and unlock clears timestamp',
      () async {
    lock.pin = '1234';
    final controller = container.read(appLockControllerProvider.notifier);
    await controller.initializeLockState(appLockEnabled: true);
    expect(await controller.unlockWithPin('1234'), isTrue);
    expect(container.read(appLockControllerProvider).backgroundedAt, isNull);

    final start = DateTime(2026, 1, 1);
    controller.onAppBackgrounded(
      start,
      appLockEnabled: true,
      timeoutSeconds: 0,
    );
    expect(container.read(appLockControllerProvider).isLocked, isTrue);

    expect(
      await controller.unlockWithBiometrics(
        title: 'Unlock',
        negativeText: 'Cancel',
      ),
      isTrue,
    );
    expect(container.read(appLockControllerProvider).isLocked, isFalse);
    expect(container.read(appLockControllerProvider).backgroundedAt, isNull);
  });

  testWidgets('PIN verify dialog accepts biometric verification fallback',
      (tester) async {
    bool? result;
    await tester.pumpWidget(app(Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          result = await showPinVerifyDialog(
            context,
            verifyPin: (_) async => false,
            verifyBiometric: () async => true,
          );
        },
        child: const Text('Open'),
      ),
    )));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('privacy-dialog-biometric-btn')));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

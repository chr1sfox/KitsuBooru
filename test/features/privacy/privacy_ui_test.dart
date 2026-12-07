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
  String? pin;
  @override
  Future<bool> hasPin() async => pin != null;
  @override
  Future<void> setPin(String value) async {
    pin = value;
  }

  @override
  Future<bool> verifyPin(String value) async => pin == value;
  @override
  Future<void> clearPin() async {
    pin = null;
  }
}

class FakePlatform implements PrivacyPlatformService {
  @override
  Future<void> setFlagSecure(bool value) async {}
  @override
  Future<bool> canCheckBiometrics() async => true;
  @override
  Future<bool> authenticateBiometric(
          {required String title,
          String? subtitle,
          required String negativeText}) async =>
      true;
}

class FakeCache extends StorageCacheService {
  @override
  Future<int> approximateDiskCacheBytes() async => 0;
}

void main() {
  late KitsuDatabase db;
  late ProviderContainer container;
  late FakeLock lock;
  setUp(() {
    db = KitsuDatabase.forTesting(NativeDatabase.memory());
    lock = FakeLock();
    container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      appLockServiceProvider.overrideWithValue(lock),
      privacyPlatformServiceProvider.overrideWithValue(FakePlatform()),
      storageCacheServiceProvider.overrideWithValue(FakeCache())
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
          home: child));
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
        timeoutSeconds: 30);
    expect(container.read(appLockControllerProvider).isLocked, false);
    expect(container.read(appLockControllerProvider).backgroundedAt, isNull);
    controller.onAppBackgrounded(start);
    await controller.onAppResumed(
        now: start.add(const Duration(seconds: 30)),
        appLockEnabled: true,
        timeoutSeconds: 30);
    expect(container.read(appLockControllerProvider).isLocked, true);
    await controller.initializeLockState(appLockEnabled: false);
    expect(container.read(appLockControllerProvider).isLocked, false);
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
        true);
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
        true);
    expect(lock.pin, '1234');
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
        false);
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

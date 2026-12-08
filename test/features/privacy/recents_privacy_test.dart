import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kitsu/app/app.dart';
import 'package:kitsu/app/router/app_router.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/core/security/app_lock_service.dart';
import 'package:kitsu/core/security/privacy_platform_service.dart';
import 'package:kitsu/features/privacy/privacy.dart';
import 'package:kitsu/features/settings/settings.dart';

class _RecordingPlatform implements PrivacyPlatformService {
  final List<bool> flagSecureCalls = [];
  final List<bool> recentsPrivacyCalls = [];

  @override
  Future<void> setFlagSecure(bool enabled) async {
    flagSecureCalls.add(enabled);
  }

  @override
  Future<void> setRecentsPrivacy(bool enabled) async {
    recentsPrivacyCalls.add(enabled);
  }

  @override
  Future<bool> canCheckBiometrics() async => false;

  @override
  Future<bool> authenticateBiometric({
    required String title,
    String? subtitle,
    required String negativeText,
  }) async =>
      false;

  @override
  Future<bool> canAuthenticateDeviceCredential() async => false;

  @override
  Future<bool> authenticateDeviceCredential({
    required String title,
    String? subtitle,
  }) async =>
      false;
}

class _FakeCache extends StorageCacheService {
  @override
  Future<int> approximateDiskCacheBytes() async => 0;
}

void main() {
  late KitsuDatabase db;
  late _RecordingPlatform platform;
  late GoRouter router;
  late ProviderContainer container;

  setUp(() {
    db = KitsuDatabase.forTesting(NativeDatabase.memory());
    platform = _RecordingPlatform();
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const Scaffold(
            body: Center(child: Text('PRIVATE_FEED_CONTENT')),
          ),
        ),
      ],
    );
    container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      privacyPlatformServiceProvider.overrideWithValue(platform),
      storageCacheServiceProvider.overrideWithValue(_FakeCache()),
      appRouterProvider.overrideWithValue(router),
      appLockServiceProvider.overrideWithValue(
        AppLockService(secretStore: InMemoryPrivacySecretStore()),
      ),
    ]);
  });

  tearDown(() async {
    router.dispose();
    container.dispose();
    await db.close();
  });

  testWidgets(
      'shows Recents privacy curtain on inactive/paused when hideInRecentsEnabled is true and restores on resumed',
      (tester) async {
    await tester
        .runAsync(() => container.read(kitsuSettingsControllerProvider.future));
    await tester.runAsync(() => container
        .read(kitsuSettingsControllerProvider.notifier)
        .setHideInRecentsEnabled(true));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const KitsuApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(platform.recentsPrivacyCalls.last, isTrue);
    expect(find.text('PRIVATE_FEED_CONTENT'), findsOneWidget);
    expect(find.byKey(const Key('privacy-recents-curtain')), findsNothing);

    // System begins moving app into Recent Apps -> inactive
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.byKey(const Key('privacy-recents-curtain')), findsOneWidget);
    // Underlying content is Offstage (not visible) while preserving widget tree!
    expect(find.text('PRIVATE_FEED_CONTENT'), findsNothing);
    expect(find.text('PRIVATE_FEED_CONTENT', skipOffstage: false), findsOneWidget);

    // Resuming restores exact content immediately without losing state
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('privacy-recents-curtain')), findsNothing);
    expect(find.text('PRIVATE_FEED_CONTENT'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'does not falsely obscure or lock during external system flows (e.g., BiometricPrompt / SAF)',
      (tester) async {
    await tester
        .runAsync(() => container.read(kitsuSettingsControllerProvider.future));
    await tester.runAsync(() => container
        .read(kitsuSettingsControllerProvider.notifier)
        .setHideInRecentsEnabled(true));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const KitsuApp(),
      ),
    );
    await tester.pumpAndSettle();

    final completer = Completer<void>();
    final flow = container
        .read(appLockControllerProvider.notifier)
        .runWithoutAutoLock(() => completer.future);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.byKey(const Key('privacy-recents-curtain')), findsNothing);
    expect(find.text('PRIVATE_FEED_CONTENT'), findsOneWidget);

    completer.complete();
    await flow;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/models/profile_credentials.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/core/security/app_lock_service.dart';
import 'package:kitsu/core/security/in_memory_secure_credential_store.dart';
import 'package:kitsu/core/security/privacy_platform_service.dart';
import 'package:kitsu/features/kitsu_backup/presentation/kitsu_backup_screen.dart';
import 'package:kitsu/features/kitsu_backup/providers/kitsu_backup_provider.dart';
import 'package:kitsu/features/kitsu_backup/service/kitsu_backup_crypto.dart';
import 'package:kitsu/features/kitsu_backup/service/kitsu_backup_exporter.dart';
import 'package:kitsu/features/privacy/providers/privacy_providers.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';

import '../backup_import/synthetic_fixtures.dart';

const _password = 'Synthetic-password-42';
const _fastCrypto = KitsuBackupCrypto(
    params: Argon2idParams(memoryKiB: 1024, iterations: 1, parallelism: 1));
const _picker = MethodChannel('miguelruivo.flutter.plugins.filepicker');

class _Secrets extends InMemorySecureCredentialStore {
  int reads = 0;
  @override
  Future<ProfileCredentials?> readCredentials(String key) {
    reads++;
    return super.readCredentials(key);
  }
}

class _DeviceAuth extends NoOpPrivacyPlatformService {
  bool available = false;
  bool success = true;
  int calls = 0;
  Completer<bool>? pending;
  @override
  Future<bool> canAuthenticateDeviceCredential() async => available;
  @override
  Future<bool> authenticateDeviceCredential(
      {required String title, String? subtitle}) async {
    calls++;
    return pending?.future ?? success;
  }
}

Matcher _failure(BackupErrorCode code) => throwsA(
    isA<KitsuBackupException>().having((error) => error.code, 'code', code));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late KitsuDatabase db;
  late Directory temp;
  late _Secrets secrets;
  late _DeviceAuth device;
  late AppLockService lock;
  late ProviderContainer container;
  final l = lookupAppLocalizations(const Locale('en'));

  setUp(() async {
    db = KitsuDatabase.forTesting(NativeDatabase.memory());
    temp = await Directory.systemTemp.createTemp('kitsu_auth_test_');
    secrets = _Secrets();
    device = _DeviceAuth();
    lock = AppLockService(
        secretStore: InMemoryPrivacySecretStore(),
        argon2Params: _fastCrypto.params);
    final server = await db.serversDao.insertServer(ServersCompanion.insert(
        name: 'Synthetic',
        apiType: BooruApiType.danbooru,
        baseUrl: 'https://synthetic.example.test'));
    await db.profilesDao.insertProfile(ProfilesCompanion.insert(
        serverId: server,
        name: 'Synthetic',
        secureStorageKey: const Value('kitsu.profile.synthetic.creds')));
    await secrets.writeCredentials(
        'kitsu.profile.synthetic.creds',
        const ProfileCredentials(
            login: 'synthetic-user', apiKey: 'synthetic-api-key'));
    container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      secureCredentialStoreProvider.overrideWithValue(secrets),
      privacyPlatformServiceProvider.overrideWithValue(device),
      appLockServiceProvider.overrideWithValue(lock),
      kitsuBackupExporterProvider.overrideWithValue(KitsuBackupExporter(
          database: db,
          credentialStore: secrets,
          outputDirectory: temp,
          crypto: _fastCrypto)),
    ]);
  });
  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_picker, null);
    container.dispose();
    await db.close();
    await temp.delete(recursive: true);
  });

  Future<void> enableKitsuLock() async {
    await lock.setPin('2468');
    await db.settingsDao.updateSettings(const AppSettingsCompanion(
        cacheSettingsJson: Value('{"appLockEnabled":true}')));
  }

  test('service fails closed without an authorization callback', () async {
    await expectLater(
        container
            .read(kitsuBackupExporterProvider)
            .exportBackup(includeCredentials: true),
        _failure(BackupErrorCode.authenticationRequired));
    expect(secrets.reads, 0);
    expect(await temp.list().toList(), isEmpty);
  });

  test(
      'no Kitsu/device lock blocks credentials even if caller supplies confirmation',
      () async {
    var prompts = 0;
    await expectLater(
        container.read(kitsuBackupControllerProvider.notifier).export(
            includeCredentials: true,
            prompts: BackupExportPrompts(
                localizations: l,
                verifyKitsuLock: () async {
                  prompts++;
                  return true;
                },
                confirmPlaintextCredentials: () async {
                  prompts++;
                  return true;
                })),
        _failure(BackupErrorCode.authUnavailable));
    expect(prompts, 0);
    expect(device.calls, 0);
    expect(secrets.reads, 0);
    expect(await temp.list().toList(), isEmpty);
  });

  test(
      'device authentication must finish before any secrets or files are read/written',
      () async {
    device.available = true;
    device.pending = Completer<bool>();
    final export = container
        .read(kitsuBackupControllerProvider.notifier)
        .export(
            includeCredentials: true, encryptBackup: true, password: _password);
    while (device.calls == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(secrets.reads, 0);
    expect(await temp.list().toList(), isEmpty);
    device.pending!.complete(true);
    final output = await export;
    expect(isEncryptedKitsuBackup(output.bytes), isTrue);
    expect(secrets.reads, 1);
    expect(device.calls, 1);
  });

  test('failed device authentication reads no secrets and creates no archive',
      () async {
    device.available = true;
    device.success = false;
    await expectLater(
        container.read(kitsuBackupControllerProvider.notifier).export(
            includeCredentials: true, encryptBackup: true, password: _password),
        _failure(BackupErrorCode.authenticationRequired));
    expect(secrets.reads, 0);
    expect(await temp.list().toList(), isEmpty);
  });

  test(
      'plaintext credentials need separate confirmation after fresh device auth each time',
      () async {
    device.available = true;
    final controller = container.read(kitsuBackupControllerProvider.notifier);
    await expectLater(controller.export(includeCredentials: true),
        _failure(BackupErrorCode.plaintextConfirmationRequired));
    expect(device.calls, 1);
    expect(secrets.reads, 0);
    await expectLater(
        controller.export(
            includeCredentials: true,
            prompts: BackupExportPrompts(
                localizations: l,
                confirmPlaintextCredentials: () async => false)),
        _failure(BackupErrorCode.plaintextConfirmationRequired));
    expect(device.calls, 2);
    expect(secrets.reads, 0);
    final output = await controller.export(
        includeCredentials: true,
        prompts: BackupExportPrompts(
            localizations: l,
            confirmPlaintextCredentials: () async {
              expect(device.calls, 3);
              return true;
            }));
    expect(output.fileName, endsWith('.kitsu.zip'));
    expect(secrets.reads, 1);
    expect(ZipDecoder().decodeBytes(output.bytes).findFile('credentials.json'),
        isNotNull);
  });

  test(
      'configured Kitsu lock requires verification and works without device credentials',
      () async {
    await enableKitsuLock();
    final controller = container.read(kitsuBackupControllerProvider.notifier);
    await expectLater(
        controller.export(
            includeCredentials: true, encryptBackup: true, password: _password),
        _failure(BackupErrorCode.authenticationRequired));
    expect(secrets.reads, 0);
    var attempts = 0;
    final prompts = BackupExportPrompts(
        localizations: l,
        verifyKitsuLock: () async {
          attempts++;
          expect(secrets.reads, attempts - 1);
          return lock.verifyPin('2468');
        });
    await controller.export(
        includeCredentials: true,
        encryptBackup: true,
        password: _password,
        prompts: prompts);
    await controller.export(
        includeCredentials: true,
        encryptBackup: true,
        password: _password,
        prompts: prompts);
    expect(attempts, 2);
    expect(secrets.reads, 2);
    expect(device.calls, 0);
  });

  test(
      'encrypting without credentials needs neither Kitsu nor Android authentication',
      () async {
    final output = await container
        .read(kitsuBackupControllerProvider.notifier)
        .export(encryptBackup: true, password: _password);
    expect(isEncryptedKitsuBackup(output.bytes), isTrue);
    expect(secrets.reads, 0);
    expect(device.calls, 0);
  });

  test(
      'encrypted content detection and password retry never authenticate with device',
      () async {
    final controller = container.read(kitsuBackupControllerProvider.notifier);
    final output =
        await controller.export(encryptBackup: true, password: _password);
    await controller.inspectPickedBytes(output.bytes,
        sourceName: 'arbitrary.bin');
    expect(container.read(kitsuBackupControllerProvider).needsPassword, isTrue);
    expect(container.read(kitsuBackupControllerProvider).preview, isNull);
    await controller.restore();
    await controller.decryptPending('synthetic-wrong-password');
    expect(container.read(kitsuBackupControllerProvider).needsPassword, isTrue);
    expect(container.read(kitsuBackupControllerProvider).error!.code,
        BackupErrorCode.wrongPassword);
    expect(container.read(kitsuBackupControllerProvider).preview, isNull);
    await controller.decryptPending(_password);
    controller
        .cancelDecryption(); // closing a successful password dialog retains preview
    expect(container.read(kitsuBackupControllerProvider).isEncrypted, isTrue);
    expect(container.read(kitsuBackupControllerProvider).detectedKind,
        DetectedBackupKind.kitsu);
    expect(container.read(kitsuBackupControllerProvider).preview!.profiles, 1);
    await controller.restore();
    expect(container.read(kitsuBackupControllerProvider).result, isNotNull);
    expect(device.calls, 0);
  });

  test('canceling decryption forgets the pending encrypted archive', () async {
    final controller = container.read(kitsuBackupControllerProvider.notifier);
    final output =
        await controller.export(encryptBackup: true, password: _password);
    await controller.inspectPickedBytes(output.bytes);
    controller.cancelDecryption();
    await controller.decryptPending(_password);
    expect(container.read(kitsuBackupControllerProvider).preview, isNull);
    expect(
        container.read(kitsuBackupControllerProvider).needsPassword, isFalse);
  });

  for (final zip in [false, true]) {
    test(
        'detects Boorusama ${zip ? 'ZIP' : 'JSON'} with misleading encrypted extension',
        () async {
      final bytes = zip
          ? SyntheticBoorusamaFixtures.buildFullZipBytes()
          : Uint8List.fromList(utf8
              .encode(SyntheticBoorusamaFixtures.buildProfilesJsonString()));
      await container
          .read(kitsuBackupControllerProvider.notifier)
          .inspectPickedBytes(bytes, sourceName: 'misleading.kitsu.enc');
      final state = container.read(kitsuBackupControllerProvider);
      expect(state.error, isNull);
      expect(state.detectedKind, DetectedBackupKind.boorusama);
      expect(state.needsPassword, isFalse);
    });
  }

  for (final dedicated in [false, true]) {
    for (final fail in [false, true]) {
      test(
          'save ${dedicated ? 'dedicated fallback' : 'picker'} cleans ciphertext temp (failure=$fail)',
          () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(_picker, (call) async {
          expect(call.method, 'save');
          final arguments = call.arguments as Map;
          expect(arguments['fileType'], 'any');
          expect(arguments['fileName'], endsWith('.kitsu.enc'));
          expect(
              isEncryptedKitsuBackup(arguments['bytes'] as Uint8List), isTrue);
          final files = await temp.list().toList();
          expect(files, hasLength(1));
          expect(
              isEncryptedKitsuBackup(
                  await File(files.single.path).readAsBytes()),
              isTrue);
          if (fail) throw StateError('synthetic failure');
          return null; // user canceled save
        });
        final controller =
            container.read(kitsuBackupControllerProvider.notifier);
        final future = dedicated
            ? controller.saveToBackupsFolder(
                encryptBackup: true, password: _password)
            : controller.saveToFile(encryptBackup: true, password: _password);
        if (fail) {
          await expectLater(future, throwsA(anything));
        } else {
          expect(await future, isNull);
        }
        expect(await temp.list().toList(), isEmpty);
      });
    }
  }

  testWidgets(
      'toggles default off, credentials suggest encryption, passwords validate live',
      (tester) async {
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: KitsuBackupScreen())));
    SwitchListTile toggle(String key) => tester.widget(find.byKey(Key(key)));
    expect(toggle('backup-encrypt').value, isFalse);
    expect(toggle('backup-include-credentials').value, isFalse);
    await tester
        .ensureVisible(find.byKey(const Key('backup-include-credentials')));
    await tester.tap(find.byKey(const Key('backup-include-credentials')));
    await tester.pumpAndSettle();
    expect(toggle('backup-encrypt').value, isTrue);
    await tester.ensureVisible(find.byKey(const Key('backup-password')));
    await tester.enterText(find.byKey(const Key('backup-password')), 'short');
    await tester.pumpAndSettle();
    expect(find.text(l.backupPasswordWeakWarning), findsOneWidget);
    await tester
        .ensureVisible(find.byKey(const Key('backup-password-confirm')));
    await tester.enterText(
        find.byKey(const Key('backup-password-confirm')), 'different');
    await tester.pumpAndSettle();
    expect(find.text(l.backupPasswordMismatch), findsOneWidget);
    expect(find.text(l.backupPasswordUnrecoverableWarning), findsOneWidget);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('backup-encrypt')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('backup-encrypt')));
    await tester.pumpAndSettle();
    expect(toggle('backup-encrypt').value, isFalse);
    expect(toggle('backup-include-credentials').value, isTrue);
    expect(device.calls, 0);
  });

  Future<void> showScreen(WidgetTester tester) async {
      await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: KitsuBackupScreen())));
      await tester.pumpAndSettle();
  }

  Future<void> waitForWidget(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 200; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
      if (finder.evaluate().isNotEmpty) {
        await tester.pump(const Duration(milliseconds: 300));
        return;
      }
    }
    final state = container.read(kitsuBackupControllerProvider);
    fail('Expected widget did not appear: $finder; busy=${state.isBusy}, password=${state.needsPassword}, error=${state.error}');
  }

  testWidgets(
      'SAF accepts any extension and decrypt dialog retries using only archive password',
      (tester) async {
    final output = (await tester.runAsync(() => container
        .read(kitsuBackupControllerProvider.notifier)
        .export(encryptBackup: true, password: _password)))!;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_picker, (call) async {
      expect(call.method, 'any');
      expect((call.arguments as Map)['withData'], isFalse);
      return [
        {
          'name': 'arbitrary.bin',
          'size': output.bytes.length,
          'bytes': output.bytes,
          'path': null
        }
      ];
    });
    await showScreen(tester);
    await tester.ensureVisible(find.byKey(const Key('backup-select-file')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('backup-select-file')));
    await waitForWidget(tester, find.text(l.backupDecryptTitle));
    expect(find.text(l.backupDecryptPrompt), findsOneWidget);
    expect(container.read(kitsuBackupControllerProvider).preview, isNull);
    await tester.enterText(find.byKey(const Key('backup-decrypt-password')),
        'synthetic-wrong-password');
    await tester.tap(find.text(l.backupDecryptAction));
    await waitForWidget(tester, find.text(l.backupDecryptWrongPassword));
    expect(container.read(kitsuBackupControllerProvider).preview, isNull);
    await tester.enterText(
        find.byKey(const Key('backup-decrypt-password')), _password);
    await tester.tap(find.text(l.backupDecryptAction));
    await waitForWidget(tester, find.text('Backup contents'));
    expect(find.text(l.backupDecryptTitle), findsNothing);
    expect(container.read(kitsuBackupControllerProvider).preview!.profiles, 1);
    expect(device.calls, 0);
    expect(secrets.reads, 0);
  });

  testWidgets(
      'plaintext credentials show explicit warning after native authentication',
      (tester) async {
    device.available = true;
    await showScreen(tester);
    await tester
        .ensureVisible(find.byKey(const Key('backup-include-credentials')));
    await tester.tap(find.byKey(const Key('backup-include-credentials')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('backup-encrypt')));
    await tester.tap(find.byKey(const Key('backup-encrypt')));
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const Key('backup-save-dedicated-folder')));
    await tester.tap(find.byKey(const Key('backup-save-dedicated-folder')));
    await waitForWidget(tester, find.text(l.backupPlaintextCredentialsTitle));
    expect(device.calls, 1);
    expect(secrets.reads, 0);
    expect(find.text(l.backupPlaintextCredentialsBody), findsOneWidget);
    expect(find.text(l.backupPlaintextCredentialsConfirm), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(secrets.reads, 0);
    expect(await tester.runAsync(() => temp.list().toList()), isEmpty);
  });

  testWidgets(
      'encrypted share cleans its only ciphertext temp file after completion',
      (tester) async {
    const channel = MethodChannel('dev.fluttercommunity.plus/share');
    var shared = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'share');
      final paths = (call.arguments as Map)['paths'] as List;
      final file = File(paths.single as String);
      expect(file.path, endsWith('.kitsu.enc'));
      expect(isEncryptedKitsuBackup(await file.readAsBytes()), isTrue);
      expect(await temp.list().toList(), hasLength(1));
      shared = true;
      return 'dev.fluttercommunity.plus/share/unavailable';
    });
    try {
      await showScreen(tester);
      await tester.ensureVisible(find.byKey(const Key('backup-encrypt')));
      await tester.tap(find.byKey(const Key('backup-encrypt')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('backup-password')));
      await tester.enterText(
          find.byKey(const Key('backup-password')), _password);
      await tester
          .ensureVisible(find.byKey(const Key('backup-password-confirm')));
      await tester.enterText(
          find.byKey(const Key('backup-password-confirm')), _password);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Create & Share Backup'));
      await tester.tap(find.text('Create & Share Backup'));
      var cleaned = false;
      for (var i = 0; i < 200; i++) {
        cleaned = await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return shared && (await temp.list().toList()).isEmpty;
        }) ?? false;
        await tester.pump();
        if (cleaned) break;
      }
      expect(cleaned, isTrue);
      await tester.pumpAndSettle();
      expect(shared, isTrue);
      expect(device.calls, 0);
      expect(secrets.reads, 0);
      expect(await tester.runAsync(() => temp.list().toList()), isEmpty);
    } finally {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    }
  });
}

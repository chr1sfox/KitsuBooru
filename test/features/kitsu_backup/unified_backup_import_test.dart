import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/core/security/in_memory_secure_credential_store.dart';
import 'package:kitsu/features/kitsu_backup/presentation/kitsu_backup_screen.dart';
import 'package:kitsu/features/kitsu_backup/providers/kitsu_backup_provider.dart';
import 'package:kitsu/features/kitsu_backup/service/kitsu_backup_exporter.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';

import '../backup_import/synthetic_fixtures.dart';

void main() {
  late KitsuDatabase db;
  late InMemorySecureCredentialStore secrets;
  late ProviderContainer container;

  setUp(() {
    db = KitsuDatabase.forTesting(NativeDatabase.memory());
    secrets = InMemorySecureCredentialStore();
    container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      secureCredentialStoreProvider.overrideWithValue(secrets),
    ]);
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test('detects and restores a native Kitsu backup', () async {
    final source = KitsuDatabase.forTesting(NativeDatabase.memory());
    final temp = await Directory.systemTemp.createTemp('kitsu_unified_');
    try {
      await source.serversDao.insertServer(ServersCompanion.insert(
        name: 'Synthetic',
        apiType: BooruApiType.danbooru,
        baseUrl: 'https://example.invalid',
      ));
      final archive = await KitsuBackupExporter(
              database: source,
              credentialStore: InMemorySecureCredentialStore(),
              outputDirectory: temp)
          .exportBackup();
      final controller = container.read(kitsuBackupControllerProvider.notifier);
      await controller.inspectPickedBytes(archive.bytes,
          sourceName: 'test.kitsu.zip');
      var state = container.read(kitsuBackupControllerProvider);
      expect(state.detectedKind, DetectedBackupKind.kitsu);
      expect(state.preview!.servers, 1);
      await controller.restore();
      state = container.read(kitsuBackupControllerProvider);
      expect(state.result!.servers, 1);
      expect(await db.serversDao.getAllServers(), hasLength(1));
    } finally {
      await source.close();
      await temp.delete(recursive: true);
    }
  });

  for (final zip in [false, true]) {
    test(
        'detects and imports synthetic Boorusama ${zip ? 'zip' : 'json'} securely',
        () async {
      final bytes = zip
          ? SyntheticBoorusamaFixtures.buildFullZipBytes()
          : Uint8List.fromList(utf8
              .encode(SyntheticBoorusamaFixtures.buildProfilesJsonString()));
      final controller = container.read(kitsuBackupControllerProvider.notifier);
      await controller.inspectPickedBytes(bytes,
          sourceName: zip ? 'backup.zip' : 'boorusama_profiles.json');
      var state = container.read(kitsuBackupControllerProvider);
      expect(state.error, isNull);
      expect(state.detectedKind, DetectedBackupKind.boorusama);
      expect(state.preview!.profiles, 4);
      expect(state.preview!.includesCredentials, isTrue);
      if (zip) expect(state.preview!.bookmarks, greaterThan(0));
      await controller.restore();
      state = container.read(kitsuBackupControllerProvider);
      expect(state.error, isNull);
      expect(state.result!.profiles, greaterThanOrEqualTo(4));
      expect(await db.serversDao.getAllServers(), isNotEmpty);
      expect(await db.select(db.blacklistRules).get(), isNotEmpty);
      if (zip) expect(await db.select(db.bookmarks).get(), isNotEmpty);
      final profiles = await db.profilesDao.getAllProfiles();
      final profile = profiles.firstWhere((p) => p.secureStorageKey != null);
      expect((await secrets.readCredentials(profile.secureStorageKey!))!.apiKey,
          SyntheticBoorusamaFixtures.fakeApiKey);
      for (final profile in profiles) {
        expect(profile.toString(),
            isNot(contains(SyntheticBoorusamaFixtures.fakeApiKey)));
      }
    });
  }

  test('invalid input clears prior preview and never changes the database',
      () async {
    final controller = container.read(kitsuBackupControllerProvider.notifier);
    await controller.inspectPickedBytes(
        Uint8List.fromList(utf8.encode('not a backup secret')));
    final state = container.read(kitsuBackupControllerProvider);
    expect(state.error, isNotNull);
    expect(state.error, isNot(contains('secret')));
    expect(state.preview, isNull);
    await controller.restore();
    expect(await db.select(db.servers).get(), isEmpty);
    expect(secrets.isEmpty, isTrue);
  });

  testWidgets('screen presents unified picker, format badge, and restores',
      (tester) async {
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: KitsuBackupScreen(),
      ),
    ));
    expect(find.text('Backup & Import'), findsOneWidget);
    expect(find.byKey(const Key('backup-select-file')), findsOneWidget);
    expect(find.text('Select backup (.zip / .json)'), findsOneWidget);
    await tester.runAsync(() async {
      await container
          .read(kitsuBackupControllerProvider.notifier)
          .inspectPickedBytes(
              Uint8List.fromList(utf8.encode(
                  SyntheticBoorusamaFixtures.buildProfilesJsonString())),
              sourceName: 'boorusama_profiles.json');
    });
    await tester.pumpAndSettle();
    expect(find.text('Boorusama'), findsOneWidget);
    await tester.ensureVisible(find.text('Restore'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.runAsync(() async {
      while (container.read(kitsuBackupControllerProvider).isBusy) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();
    expect(find.text('Restore complete'), findsOneWidget);
    expect(await db.select(db.profiles).get(), isNotEmpty);
  });
}

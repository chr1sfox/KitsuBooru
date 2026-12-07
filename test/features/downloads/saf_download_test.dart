import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/downloads/downloads.dart';
import 'package:kitsu/features/downloads/platform/download_notification_service.dart';
import 'package:kitsu/features/settings/settings.dart';

class _Adapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async =>
      ResponseBody.fromBytes([1, 2, 3], 200);
  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.kitsubooru.kitsu/media_store');
  const tree = 'content://synthetic.documents/tree/downloads';
  const savedUri = 'content://synthetic.documents/document/art.jpg';
  late KitsuDatabase db;
  late Directory temp;
  late ProviderContainer container;
  late List<MethodCall> calls;
  var exists = false;
  var failSave = false;

  ProviderContainer createContainer() => ProviderContainer(overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
        mediaStoreBridgeProvider
            .overrideWithValue(MethodChannelMediaStoreBridge()),
        downloadSiteInfoResolverProvider.overrideWithValue((_) async => null),
        downloadNotificationServiceProvider
            .overrideWithValue(const NoopDownloadNotificationService()),
        downloadTempDirectoryProvider.overrideWithValue(() async => temp),
        downloadDioResolverProvider.overrideWithValue(
            (_) async => Dio()..httpClientAdapter = _Adapter()),
      ]);

  setUp(() async {
    db = KitsuDatabase.forTesting(NativeDatabase.memory());
    temp = await Directory.systemTemp.createTemp('kitsu_saf_test_');
    calls = [];
    exists = false;
    failSave = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'existsInSafTree':
          return exists;
        case 'fileExists':
          return false;
        case 'getAvailableSpaceBytes':
          return 1 << 30;
        case 'saveFileToSafTree':
        case 'saveFileToMediaStore':
          if (failSave) {
            throw PlatformException(code: 'SYNTHETIC_STORAGE_ERROR');
          }
          final args = call.arguments as Map;
          expect(await File(args['tempFilePath'] as String).readAsBytes(),
              [1, 2, 3]);
          return savedUri;
        default:
          fail('Unexpected platform call: ${call.method}');
      }
    });
    container = createContainer();
    await container.read(kitsuSettingsControllerProvider.future);
    await container
        .read(kitsuSettingsControllerProvider.notifier)
        .updateDownloads((v) => v.copyWith(
            customDownloadTreeUri: tree,
            customDownloadTreeLabel: 'Synthetic Downloads',
            sidecarFormat: SidecarMetadataFormat.json));
    container.dispose();
    container = createContainer();
    await container.read(kitsuSettingsControllerProvider.future);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
    await temp.delete(recursive: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<DownloadTaskItem> download(DownloadStatus expected) async {
    container.read(downloadQueueControllerProvider.notifier).enqueuePost(
        profileId: 1,
        profileName: 'Demo',
        siteName: 'Example',
        post: const BooruPost(
            postId: '5',
            mediaFormat: 'jpg',
            originalUrl: 'https://cdn.example.test/art.jpg',
            thumbnailUrl: 'https://cdn.example.test/thumb.jpg'));
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (DateTime.now().isBefore(deadline)) {
      final task = container.read(downloadQueueControllerProvider).tasks.single;
      if (task.status == expected && await temp.list().isEmpty) return task;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail('Download did not reach $expected and finish temporary file cleanup');
  }

  test(
      'persisted custom folder routes existence check, file and sidecar through SAF',
      () async {
    expect(
        container
            .read(kitsuSettingsControllerProvider)
            .requireValue
            .downloadSettings
            .customDownloadTreeUri,
        tree);
    final task = await download(DownloadStatus.completed);
    expect(
        calls.map((c) => c.method), ['existsInSafTree', 'saveFileToSafTree']);
    expect(
        calls.first.arguments, {'treeUri': tree, 'fileName': 'Example_5_.jpg'});
    final args = calls.last.arguments as Map;
    expect(args['treeUri'], tree);
    expect(args['fileName'], 'Example_5_.jpg');
    expect(args['mimeType'], 'image/jpeg');
    expect(args['sidecarFileName'], 'Example_5_.json');
    expect(args['sidecarContent'], contains('"postId": "5"'));
    expect(task.savedUriOrPath, savedUri);
    expect(task.savedMimeType, 'image/jpeg');
    expect(task.thumbnailUrl, 'https://cdn.example.test/thumb.jpg');
  });

  test('existing SAF file is skipped without writing or consulting MediaStore',
      () async {
    exists = true;
    await download(DownloadStatus.skippedExists);
    expect(calls.map((c) => c.method), ['existsInSafTree']);
  });

  test('resetting custom folder restores MediaStore routing', () async {
    await container
        .read(kitsuSettingsControllerProvider.notifier)
        .updateDownloads((v) => v.copyWith(clearCustomDownloadTree: true));
    await download(DownloadStatus.completed);
    expect(calls.map((c) => c.method),
        ['fileExists', 'getAvailableSpaceBytes', 'saveFileToMediaStore']);
    expect(
        (calls.last.arguments as Map)['relativeFolder'], 'Pictures/Kitsu/Demo');
  });

  test(
      'SAF write failure reports storage error without saving to another folder',
      () async {
    failSave = true;
    final task = await download(DownloadStatus.failed);
    expect(task.errorCode, DownloadErrorCode.storageError);
    expect(task.savedUriOrPath, isNull);
    expect(
        calls.map((c) => c.method), ['existsInSafTree', 'saveFileToSafTree']);
  });
}

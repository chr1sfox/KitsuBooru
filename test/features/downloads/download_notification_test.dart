import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/features/downloads/models/download_models.dart';
import 'package:kitsu/features/downloads/platform/download_notification_service.dart';
import 'package:kitsu/features/downloads/platform/media_store_bridge.dart';
import 'package:kitsu/features/downloads/providers/download_queue_provider.dart';

class RecordingNotifications extends NoopDownloadNotificationService {
  int permissions = 0;
  final progress = <int>[];
  final completed = <String?>[];
  final failures = <String>[];
  final cancellations = <int>[];
  final progressText =
      <({String title, String body, int percent, bool indeterminate})>[];
  final completedText = <({String title, String body})>[];
  final failureText = <({String title, String body})>[];
  final background = <({
    bool active,
    String title,
    String body,
    int progress,
    int max,
    bool indeterminate
  })>[];
  @override
  Future<void> syncBackgroundService(
      {required bool active,
      String title = '',
      String body = '',
      int progress = 0,
      int max = 100,
      bool indeterminate = true}) async {
    background.add((
      active: active,
      title: title,
      body: body,
      progress: progress,
      max: max,
      indeterminate: indeterminate
    ));
  }

  @override
  Future<void> requestPermission() async {
    permissions++;
  }

  @override
  Future<void> showProgress(
      {required int id,
      required String title,
      required String body,
      required int progress,
      required int max,
      required bool indeterminate}) async {
    this.progress.add(progress);
    progressText.add((
      title: title,
      body: body,
      percent: progress,
      indeterminate: indeterminate
    ));
  }

  @override
  Future<void> showCompleted(
      {required int id,
      required String title,
      required String body,
      String? contentUri}) async {
    completed.add(contentUri);
    completedText.add((title: title, body: body));
  }

  @override
  Future<void> showFailed(
      {required int id, required String title, required String body}) async {
    failures.add('$title $body');
    failureText.add((title: title, body: body));
  }

  @override
  Future<void> cancel(int id) async {
    cancellations.add(id);
  }
}

class PendingPermission extends RecordingNotifications {
  final answer = Completer<void>();
  @override
  Future<void> requestPermission() => answer.future;
}

class Media extends InMemoryMediaStoreBridge {
  @override
  Future<String> saveFileToMediaStore(
          {required String tempFilePath,
          required String relativeFolder,
          required String fileName,
          required String mimeType,
          required bool isVideo,
          String? sidecarFileName,
          String? sidecarContent}) async =>
      'content://media/external/images/123';
}

class ControlledMedia extends Media {
  final saves = <Completer<String>>[];

  @override
  Future<String> saveFileToMediaStore(
      {required String tempFilePath,
      required String relativeFolder,
      required String fileName,
      required String mimeType,
      required bool isVideo,
      String? sidecarFileName,
      String? sidecarContent}) {
    final save = Completer<String>();
    saves.add(save);
    return save.future;
  }
}

class Adapter implements HttpClientAdapter {
  Adapter({this.fail = false});
  final bool fail;
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (fail) return ResponseBody.fromString('secret', 403);
    return ResponseBody(
        Stream.fromIterable(List.generate(100, (_) => Uint8List(1))), 200,
        headers: {
          Headers.contentLengthHeader: ['100']
        });
  }

  @override
  void close({bool force = false}) {}
}

Future<void> until(ProviderContainer c, DownloadStatus status) async {
  for (var i = 0; i < 500; i++) {
    if (c.read(downloadQueueControllerProvider).tasks.single.status == status) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  fail('Task did not reach $status');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('background service sends the native channel contract', () async {
    const channel = MethodChannel('notification_test_background');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    await AndroidDownloadNotificationService(channel: channel)
        .syncBackgroundService(
            active: true,
            title: 'file.jpg',
            body: 'Remaining: 1',
            progress: 35,
            indeterminate: false);
    expect(calls.single.method, 'syncBackgroundService');
    expect(calls.single.arguments, {
      'active': true,
      'title': 'file.jpg',
      'body': 'Remaining: 1',
      'progress': 35,
      'max': 100,
      'indeterminate': false
    });
  });
  test('missing plugin and platform exceptions are harmless', () async {
    const channel = MethodChannel('notification_test_missing');
    final service = AndroidDownloadNotificationService(channel: channel);
    await service.requestPermission();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            channel, (_) async => throw PlatformException(code: 'denied'));
    await service.showFailed(id: 1, title: 'x', body: 'x');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
  test('throttles progress and completes with content URI', () async {
    final dir = await Directory.systemTemp.createTemp();
    final notices = RecordingNotifications();
    final container = ProviderContainer(overrides: [
      downloadNotificationServiceProvider.overrideWithValue(notices),
      downloadSettingsResolverProvider
          .overrideWithValue((_) async => const DownloadSettings()),
      downloadSiteInfoResolverProvider.overrideWithValue((_) async => null),
      downloadTempDirectoryProvider.overrideWithValue(() async => dir),
      mediaStoreBridgeProvider.overrideWithValue(Media()),
      downloadDioResolverProvider
          .overrideWithValue((_) async => Dio()..httpClientAdapter = Adapter()),
    ]);
    addTearDown(() async {
      container.dispose();
      await dir.delete(recursive: true);
    });
    container.read(downloadQueueControllerProvider.notifier).enqueuePost(
        profileId: 1,
        profileName: 'x',
        siteName: 'x',
        post: const BooruPost(
            postId: '1',
            originalUrl: 'https://example.test/a.jpg?token=synthetic-secret'));
    await until(container, DownloadStatus.completed);
    expect(notices.permissions, 1);
    expect(notices.progress, isNotEmpty);
    expect(notices.progress.length, lessThan(30));
    expect(notices.completed, ['content://media/external/images/123']);
    expect(notices.background.first.active, isTrue);
    expect(notices.background.first.body, 'Remaining: 1');
    expect(notices.background.last.active, isFalse);
    expect(
        notices.background.where((n) => n.active).every((n) =>
            !n.title.contains('https://') &&
            !n.title.contains('synthetic-secret') &&
            !n.body.contains('synthetic-secret')),
        isTrue);
    final name =
        container.read(downloadQueueControllerProvider).tasks.single.fileName;
    expect(notices.progressText.every((n) => n.title == name), isTrue);
    expect(notices.progressText.where((n) => !n.indeterminate), isNotEmpty);
    for (final n in notices.progressText.where((n) => !n.indeterminate)) {
      expect(n.body, contains('${n.percent}%'));
    }
    expect(notices.completedText.single.title, name);
    for (final text in [
      ...notices.progressText.map((n) => '${n.title} ${n.body}'),
      ...notices.completedText.map((n) => '${n.title} ${n.body}'),
    ]) {
      expect(text, isNot(contains('https://')));
      expect(text, isNot(contains('synthetic-secret')));
    }
  });
  test('failure is safe and cancellation removes notification', () async {
    final dir = await Directory.systemTemp.createTemp();
    final notices = RecordingNotifications();
    final container = ProviderContainer(overrides: [
      downloadNotificationServiceProvider.overrideWithValue(notices),
      downloadSettingsResolverProvider
          .overrideWithValue((_) async => const DownloadSettings()),
      downloadSiteInfoResolverProvider.overrideWithValue((_) async => null),
      downloadTempDirectoryProvider.overrideWithValue(() async => dir),
      mediaStoreBridgeProvider.overrideWithValue(Media()),
      downloadDioResolverProvider.overrideWithValue(
          (_) async => Dio()..httpClientAdapter = Adapter(fail: true)),
    ]);
    addTearDown(() async {
      container.dispose();
      await dir.delete(recursive: true);
    });
    final controller = container.read(downloadQueueControllerProvider.notifier);
    final id = controller.enqueuePost(
        profileId: 1,
        profileName: 'x',
        siteName: 'x',
        post: const BooruPost(
            postId: '1',
            originalUrl: 'https://example.test/a.jpg?token=secret'));
    await until(container, DownloadStatus.failed);
    expect(notices.background.first.active, isTrue);
    expect(notices.background.last.active, isFalse);
    expect(notices.failures.single, contains('403'));
    expect(notices.failures.single, isNot(contains('secret')));
    expect(notices.failureText.single.title,
        container.read(downloadQueueControllerProvider).tasks.single.fileName);
    expect(notices.failureText.single.body, contains('403'));
    expect(notices.failures.single, isNot(contains('https://')));
    controller.cancelTask(id);
    expect(notices.cancellations, isNotEmpty);
  });
  test(
      'cancelling a queued task dismisses its notification and never starts it',
      () async {
    final settings = Completer<DownloadSettings>();
    final notices = RecordingNotifications();
    final container = ProviderContainer(overrides: [
      downloadNotificationServiceProvider.overrideWithValue(notices),
      downloadSettingsResolverProvider
          .overrideWithValue((_) => settings.future),
      downloadSiteInfoResolverProvider.overrideWithValue((_) async => null),
    ]);
    addTearDown(container.dispose);
    final controller = container.read(downloadQueueControllerProvider.notifier);
    const post =
        BooruPost(postId: '1', originalUrl: 'https://example.test/a.jpg');
    final id = controller.enqueuePost(
        profileId: 1, profileName: 'x', siteName: 'x', post: post);
    controller.cancelTask(id);
    settings.complete(const DownloadSettings());
    await Future<void>.delayed(Duration.zero);
    expect(container.read(downloadQueueControllerProvider).tasks.single.status,
        DownloadStatus.cancelled);
    expect(notices.cancellations, hasLength(1));
    expect(notices.completed, isEmpty);
    expect(notices.failures, isEmpty);
    expect(notices.permissions, 1);
    expect(notices.background.first.active, isTrue);
    expect(notices.background.last.active, isFalse);
  });
  test('multiple queued tasks keep the service active until the last cancels',
      () async {
    final settings = Completer<DownloadSettings>();
    final notices = RecordingNotifications();
    final container = ProviderContainer(overrides: [
      downloadNotificationServiceProvider.overrideWithValue(notices),
      downloadSettingsResolverProvider
          .overrideWithValue((_) => settings.future),
      downloadSiteInfoResolverProvider.overrideWithValue((_) async => null),
    ]);
    addTearDown(container.dispose);
    final controller = container.read(downloadQueueControllerProvider.notifier);
    const post =
        BooruPost(postId: '1', originalUrl: 'https://example.test/a.jpg');
    final first = controller.enqueuePost(
        profileId: 1, profileName: 'x', siteName: 'x', post: post);
    final second = controller.enqueuePost(
        profileId: 1,
        profileName: 'x',
        siteName: 'x',
        post: BooruPost(postId: '2', originalUrl: post.originalUrl));
    await Future<void>.delayed(const Duration(milliseconds: 650));
    expect(notices.background.last.body, 'Remaining: 2');
    controller.cancelTask(first);
    expect(notices.background.last.active, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 650));
    expect(notices.background.last.body, 'Remaining: 1');
    expect(notices.background.every((n) => n.active), isTrue);
    controller.cancelTask(second);
    expect(notices.background.last.active, isFalse);
    settings.complete(const DownloadSettings());
  });
  test(
      'bulk sync follows permission, coalesces progress and ends with one summary',
      () async {
    final notices = PendingPermission();
    final dir = await Directory.systemTemp.createTemp();
    final media = ControlledMedia();
    final container = ProviderContainer(overrides: [
      downloadNotificationServiceProvider.overrideWithValue(notices),
      downloadSettingsResolverProvider
          .overrideWithValue((_) async => const DownloadSettings()),
      downloadSiteInfoResolverProvider.overrideWithValue((_) async => null),
      downloadTempDirectoryProvider.overrideWithValue(() async => dir),
      mediaStoreBridgeProvider.overrideWithValue(media),
      downloadDioResolverProvider
          .overrideWithValue((_) async => Dio()..httpClientAdapter = Adapter()),
    ]);
    addTearDown(() async {
      container.dispose();
      await dir.delete(recursive: true);
    });
    final queue = container.read(downloadQueueControllerProvider.notifier);
    final ids = queue.enqueuePosts(
        profileId: 1,
        profileName: 'A',
        siteName: 'B',
        posts: List.generate(
            24,
            (i) => BooruPost(
                postId: '$i', originalUrl: 'https://example.test/$i.jpg')));
    expect(notices.background.single.body, 'Remaining: 24');
    for (var i = 0; i < 500 && media.saves.length < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(media.saves, hasLength(2));
    await Future<void>.delayed(const Duration(milliseconds: 650));
    final before = notices.background.length;
    expect(before, lessThanOrEqualTo(3));
    notices.answer.complete();
    await Future<void>.delayed(const Duration(milliseconds: 650));
    expect(notices.background, hasLength(before + 1));
    expect(notices.background.last.progress, 8);
    for (final id in ids.skip(2)) {
      queue.cancelTask(id);
    }
    media.saves.first.complete('content://media/1');
    await Future<void>.delayed(const Duration(milliseconds: 650));
    expect(notices.background.last.body, 'Remaining: 1');
    expect(notices.background.every((n) => n.active), isTrue);
    expect(notices.background.length, lessThanOrEqualTo(before + 3));
    expect(notices.completed, isEmpty);
    queue.clearCompleted();
    media.saves.last.complete('content://media/2');
    for (var i = 0; i < 500 && notices.completed.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(notices.progress, isEmpty);
    expect(notices.completedText.single.body, contains('2'));
    expect(notices.background.last.active, isFalse);
  });

  test('multiple downloads keep the service running until the last completes',
      () async {
    final dir = await Directory.systemTemp.createTemp();
    final notices = RecordingNotifications();
    final media = ControlledMedia();
    final container = ProviderContainer(overrides: [
      downloadNotificationServiceProvider.overrideWithValue(notices),
      downloadSettingsResolverProvider
          .overrideWithValue((_) async => const DownloadSettings()),
      downloadSiteInfoResolverProvider.overrideWithValue((_) async => null),
      downloadTempDirectoryProvider.overrideWithValue(() async => dir),
      mediaStoreBridgeProvider.overrideWithValue(media),
      downloadDioResolverProvider
          .overrideWithValue((_) async => Dio()..httpClientAdapter = Adapter()),
    ]);
    addTearDown(() async {
      container.dispose();
      await dir.delete(recursive: true);
    });
    final controller = container.read(downloadQueueControllerProvider.notifier);
    for (final id in ['1', '2']) {
      controller.enqueuePost(
          profileId: 1,
          profileName: 'x',
          siteName: 'x',
          post:
              BooruPost(postId: id, originalUrl: 'https://example.test/a.jpg'));
    }
    for (var i = 0; i < 500 && media.saves.length < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(media.saves, hasLength(2));
    media.saves.first.complete('content://media/1');
    for (var i = 0; i < 500 && notices.completed.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(notices.completed, hasLength(1));
    expect(notices.background.last.active, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 650));
    expect(notices.background.last.body, 'Remaining: 1');
    media.saves.last.complete('content://media/2');
    for (var i = 0; i < 500 && notices.completed.length < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(notices.completed, hasLength(2));
    expect(notices.background.last.active, isFalse);
  });
}

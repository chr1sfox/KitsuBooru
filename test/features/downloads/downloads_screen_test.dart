import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/app/theme/kitsu_theme.dart';
import 'package:kitsu/features/downloads/downloads.dart';
import 'package:kitsu/features/settings/models/kitsu_settings_models.dart';
import 'package:kitsu/features/settings/providers/settings_providers.dart';
import '../../media_cache_test_support.dart';

class _SuccessAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async =>
      ResponseBody.fromBytes([1, 2, 3], 200);
  @override
  void close({bool force = false}) {}
}

const _labels = DownloadsLabels(
  title: 'Downloads',
  active: 'Active',
  queued: 'Queued',
  completed: 'Completed',
  failed: 'Failed',
  cancel: 'Cancel',
  retry: 'Retry',
  clearCompleted: 'Clear completed',
  settings: 'Settings',
  subfolder: 'Subfolder',
  perProfile: 'Per profile',
  filenameTemplate: 'Filename template',
  skipExisting: 'Skip existing',
  wifiOnly: 'Wi-Fi only',
  sidecar: 'Sidecar',
  save: 'Save',
  cancelSettings: 'Close',
  empty: 'No downloads',
  profile: 'Profile',
  paused: "Paused",
  skippedExists: "Already exists",
  cancelled: "Cancelled",
  none: "None",
  json: "JSON",
  txt: "Text",
  wifiRequired: "Wi-Fi required. Connect and retry.",
  insufficientSpace: "Not enough storage space",
  networkError: "Download failed. Check your connection.",
  storageError: "Unable to save file",
  missingUrl: "Original media URL unavailable",
);

class _FailedQueue extends DownloadQueueController {
  @override
  DownloadQueueState build() => DownloadQueueState(tasks: [
        DownloadTaskItem(
            taskId: 'failed',
            profileId: 1,
            profileName: 'Demo',
            siteName: 'Example',
            postId: '1',
            mediaUrl: 'https://cdn.example.test/art.jpg?sig=synthetic-private',
            targetSubfolder: 'Kitsu',
            fileName: 'art.jpg',
            status: DownloadStatus.failed,
            errorCode: DownloadErrorCode.networkError,
            httpStatusCode: 403,
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026)),
      ]);
}

class _Settings extends KitsuSettingsController {
  @override
  Future<KitsuAppPreferences> build() async => const KitsuAppPreferences();
}

class _TaskQueue extends DownloadQueueController {
  _TaskQueue(this.tasks);
  final List<DownloadTaskItem> tasks;
  @override
  DownloadQueueState build() => DownloadQueueState(tasks: tasks);
}

class _OpeningBridge extends InMemoryMediaStoreBridge {
  ({String? contentUri, String? filePath, String? mimeType})? opened;
  @override
  Future<bool> openSavedFile(
      {String? contentUri, String? filePath, String? mimeType}) {
    opened = (contentUri: contentUri, filePath: filePath, mimeType: mimeType);
    return super.openSavedFile(
        contentUri: contentUri, filePath: filePath, mimeType: mimeType);
  }
}

DownloadTaskItem _task(
        {String id = 'saved',
        DownloadStatus status = DownloadStatus.completed,
        String? saved = 'content://synthetic.documents/document/art.png'}) =>
    DownloadTaskItem(
        taskId: id,
        profileId: 1,
        profileName: 'Demo',
        siteName: 'Sample',
        postId: '5',
        mediaUrl: 'https://cdn.invalid/a.png',
        targetSubfolder: 'Kitsu',
        fileName: 'art.png',
        status: status,
        savedUriOrPath: saved,
        savedMimeType: 'image/png',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026));

void main() {
  setUp(useNoIoMediaCache);

  testWidgets('bulk header counts active and waiting rows, excluding pauses',
      (tester) async {
    await tester.pumpWidget(ProviderScope(overrides: [
      downloadQueueControllerProvider.overrideWith(() => _TaskQueue([
            _task(status: DownloadStatus.downloading),
            _task(id: 'paused', status: DownloadStatus.paused),
            for (var i = 0; i < 24; i++)
              _task(id: '$i', status: DownloadStatus.queued),
          ])),
    ], child: const MaterialApp(home: DownloadsScreen(labels: _labels))));
    expect(find.text('Active 1 \u00b7 Queued 24'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.byType(ListTile, skipOffstage: false).evaluate().length,
        lessThan(26));
  });

  testWidgets('settings sheet uses root safe area and fits dark theme buttons',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [kitsuSettingsControllerProvider.overrideWith(_Settings.new)],
      child: MaterialApp(
        theme: KitsuTheme.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(padding: const EdgeInsets.only(top: 40, bottom: 24)),
          child: child!,
        ),
        home: Navigator(onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => const DownloadsScreen(labels: _labels),
        )),
      ),
    ));
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
    expect(sheet.showDragHandle, isTrue);
    final route = ModalRoute.of(tester.element(find.byType(BottomSheet))) as ModalBottomSheetRoute<void>;
    expect(route.useSafeArea, isTrue);
    expect(route.isScrollControlled, isTrue);
    expect(route.navigator, tester.state<NavigatorState>(find.byType(Navigator).first));
    expect(tester.getTopLeft(find.byType(BottomSheet)).dy, greaterThanOrEqualTo(40));
    await tester.scrollUntilVisible(find.text('Save'), 200,
        scrollable: find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Scrollable),
        ).first);
    await tester.pumpAndSettle();
    expect(find.text('Close').hitTestable(), findsOneWidget);
    expect(find.text('Save').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  for (final saved in [
    'content://synthetic.documents/document/art.png',
    'file:///synthetic/art.png',
    '/synthetic/art.png',
  ]) {
    testWidgets('completed row and open action open saved file: $saved',
        (tester) async {
      final bridge = _OpeningBridge();
      await tester.pumpWidget(ProviderScope(overrides: [
        mediaStoreBridgeProvider.overrideWithValue(bridge),
        downloadQueueControllerProvider
            .overrideWith(() => _TaskQueue([_task(saved: saved)])),
      ], child: const MaterialApp(home: DownloadsScreen(labels: _labels))));
      expect(find.byIcon(Icons.image_outlined), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('download-saved')));
      await tester.pump();
      expect(bridge.opened!.mimeType, 'image/png');
      if (saved.startsWith('content:')) {
        expect(bridge.opened!.contentUri, saved);
      } else {
        expect(bridge.opened!.contentUri, isNull);
        expect(bridge.opened!.filePath,
            saved.startsWith('file:') ? Uri.parse(saved).toFilePath() : saved);
      }
      bridge.opened = null;
      await tester.tap(find.byTooltip('Open file'));
      await tester.pump();
      expect(bridge.opened, isNotNull);
    });
  }

  testWidgets('unfinished or missing saved files cannot open', (tester) async {
    final bridge = _OpeningBridge();
    for (final task in [
      _task(status: DownloadStatus.queued),
      _task(status: DownloadStatus.failed),
      _task(status: DownloadStatus.skippedExists),
      _task(saved: null),
    ]) {
      final container = ProviderContainer(overrides: [
        mediaStoreBridgeProvider.overrideWithValue(bridge),
        downloadQueueControllerProvider.overrideWith(() => _TaskQueue([task])),
      ]);
      await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: DownloadsScreen(labels: _labels))));
      expect(
          tester
              .widget<ListTile>(find.byKey(const ValueKey('download-saved')))
              .onTap,
          isNull);
      expect(find.byTooltip('Open file'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    }
    expect(bridge.opened, isNull);
  });

  testWidgets('open failure shows safe feedback without platform details',
      (tester) async {
    final bridge = _OpeningBridge()
      ..error = StateError('synthetic private path');
    await tester.pumpWidget(ProviderScope(overrides: [
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadQueueControllerProvider.overrideWith(() => _TaskQueue([_task()])),
    ], child: const MaterialApp(home: DownloadsScreen(labels: _labels))));
    await tester.tap(find.byKey(const ValueKey('download-saved')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unable to open file.'), findsOneWidget);
    expect(find.textContaining('synthetic private'), findsNothing);
  });
  testWidgets(
      'failure shows localized reason and HTTP code without URL or body',
      (tester) async {
    await tester.pumpWidget(ProviderScope(overrides: [
      downloadQueueControllerProvider.overrideWith(_FailedQueue.new),
    ], child: const MaterialApp(home: DownloadsScreen(labels: _labels))));
    expect(find.text('${_labels.networkError} (HTTP 403)'), findsOneWidget);
    expect(find.textContaining('synthetic-private'), findsNothing);
    expect(find.byTooltip('Retry'), findsOneWidget);
  });

  testWidgets('shows completed task and clear completed action removes it',
      (tester) async {
    final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('kitsu_download_widget_')))!;
    final bridge = InMemoryMediaStoreBridge();
    final container = ProviderContainer(overrides: [
      downloadSettingsResolverProvider.overrideWith((ref) =>
          (_) async => ref.read(downloadQueueControllerProvider).settings),
      downloadSiteInfoResolverProvider.overrideWithValue((_) async => null),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadTempDirectoryProvider.overrideWithValue(() async => dir),
      downloadDioResolverProvider.overrideWithValue(
          (_) async => Dio()..httpClientAdapter = _SuccessAdapter()),
    ]);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.runAsync(() => dir.delete(recursive: true));
    });
    await tester.runAsync(() async {
      container.read(downloadQueueControllerProvider.notifier).enqueuePost(
          profileId: 1,
          profileName: 'Demo',
          siteName: 'Sample',
          post: const BooruPost(
              postId: '5',
              originalUrl: 'https://cdn.invalid/a.png',
              thumbnailUrl: 'https://cdn.invalid/thumbnail.png',
              mediaFormat: 'png'));
      for (var i = 0;
          i < 50 &&
              container
                      .read(downloadQueueControllerProvider)
                      .tasks
                      .first
                      .status !=
                  DownloadStatus.completed;
          i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    final task = container.read(downloadQueueControllerProvider).tasks.single;
    expect(task.status, DownloadStatus.completed);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: DownloadsScreen(labels: _labels))));
    expect(find.text('Sample_5_.png'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Demo · Completed'), findsOneWidget);
    final thumbnail =
        tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage));
    expect(thumbnail.imageUrl, 'https://cdn.invalid/thumbnail.png');
    expect(
        thumbnail.memCacheWidth,
        (56 *
                MediaQuery.devicePixelRatioOf(
                    tester.element(find.byType(CachedNetworkImage))))
            .ceil());
    await tester.tap(find.byKey(ValueKey('download-${task.taskId}')));
    await tester.pump();
    expect(bridge.lastOpened, task.savedUriOrPath);
    await tester.tap(find.byTooltip('Clear completed'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('No downloads'), findsOneWidget);
  }, timeout: const Timeout(Duration(seconds: 30)));

  testWidgets('shows a retry action for missing media URL failures',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    });
    container.read(downloadQueueControllerProvider.notifier).enqueuePost(
        profileId: 1,
        profileName: 'Demo',
        siteName: 'Sample',
        post: const BooruPost(postId: '6'));
    await tester.runAsync(() async {
      for (var i = 0;
          i < 50 &&
              container
                      .read(downloadQueueControllerProvider)
                      .tasks
                      .first
                      .status !=
                  DownloadStatus.failed;
          i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: DownloadsScreen(labels: _labels))));
    expect(find.text('Failed'), findsOneWidget);
    expect(find.byTooltip('Retry'), findsOneWidget);
    await tester.tap(find.byTooltip('Retry'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(container.read(downloadQueueControllerProvider).tasks.first.status,
        DownloadStatus.failed);
  }, timeout: const Timeout(Duration(seconds: 30)));
}

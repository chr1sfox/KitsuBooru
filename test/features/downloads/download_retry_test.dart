import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/features/downloads/downloads.dart';
import 'package:kitsu/features/downloads/platform/download_notification_service.dart';
import '../feed/feed_test_support.dart' show waitUntil;

class MobileOnly implements DownloadNetworkPolicyChecker {
  @override
  Future<bool> isWifi() async => false;
}

void main() {
  test('retry Wi-Fi policy change with network disabled', () async {
    for (final first in [false, true]) {
      var wifiOnly = first, reads = 0, attempted = 0;
      final c = ProviderContainer(overrides: [
        downloadSettingsResolverProvider.overrideWithValue((_) async {
          reads++;
          return DownloadSettings(wifiOnly: wifiOnly, skipExisting: false);
        }),
        downloadNetworkPolicyCheckerProvider.overrideWithValue(MobileOnly()),
        downloadNotificationServiceProvider
            .overrideWithValue(const NoopDownloadNotificationService()),
        downloadDioResolverProvider.overrideWithValue((_) async {
          attempted++;
          throw StateError('offline');
        }),
      ]);
      addTearDown(c.dispose);
      final queue = c.read(downloadQueueControllerProvider.notifier);
      final id = queue.enqueuePost(
          profileId: 1,
          profileName: 'A',
          siteName: 'B',
          apiType: BooruApiType.moebooru,
          baseUrl: 'https://synthetic.example.test',
          post: const BooruPost(
              postId: '1',
              originalUrl: 'https://synthetic.example.test/x.png'));
      DownloadStatus status() =>
          c.read(downloadQueueControllerProvider).tasks.single.status;
      await waitUntil(() =>
          [DownloadStatus.failed, DownloadStatus.paused].contains(status()));
      final before = status();
      wifiOnly = !first;
      queue.updateSettings(
          DownloadSettings(wifiOnly: wifiOnly, skipExisting: false));
      queue.retryTask(id);
      await waitUntil(() =>
          [DownloadStatus.failed, DownloadStatus.paused].contains(status()));
      expect(reads, 2);
      expect(attempted, 1);
      expect(before, first ? DownloadStatus.paused : DownloadStatus.failed);
      expect(
          status(), wifiOnly ? DownloadStatus.paused : DownloadStatus.failed);
    }
  });
}

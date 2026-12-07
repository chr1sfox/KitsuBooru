import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

abstract interface class DownloadNotificationService {
  Future<void> requestPermission();
  Future<void> syncBackgroundService(
      {required bool active,
      String title = '',
      String body = '',
      int progress = 0,
      int max = 100,
      bool indeterminate = true});
  Future<void> showProgress(
      {required int id,
      required String title,
      required String body,
      required int progress,
      required int max,
      required bool indeterminate});
  Future<void> showCompleted(
      {required int id,
      required String title,
      required String body,
      String? contentUri});
  Future<void> showFailed(
      {required int id, required String title, required String body});
  Future<void> cancel(int id);
}

class AndroidDownloadNotificationService
    implements DownloadNotificationService {
  AndroidDownloadNotificationService({MethodChannel? channel})
      : _channel = channel ??
            const MethodChannel('com.kitsubooru.kitsu/download_notifications');
  final MethodChannel _channel;
  Future<void> _call(String method, [Map<String, Object?>? args]) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      /* Notifications are optional. */
    } on FlutterError {
      // A test or non-Flutter host may not have a services binding.
    } on PlatformException {/* Notifications are optional. */}
  }

  @override
  Future<void> requestPermission() => _call('requestPermission');
  @override
  Future<void> syncBackgroundService(
          {required bool active,
          String title = '',
          String body = '',
          int progress = 0,
          int max = 100,
          bool indeterminate = true}) =>
      _call('syncBackgroundService', {
        'active': active,
        'title': title,
        'body': body,
        'progress': progress,
        'max': max,
        'indeterminate': indeterminate,
      });
  @override
  Future<void> showProgress(
          {required int id,
          required String title,
          required String body,
          required int progress,
          required int max,
          required bool indeterminate}) =>
      _call('showProgress', {
        'id': id,
        'title': title,
        'body': body,
        'progress': progress,
        'max': max,
        'indeterminate': indeterminate
      });
  @override
  Future<void> showCompleted(
          {required int id,
          required String title,
          required String body,
          String? contentUri}) =>
      _call('showCompleted',
          {'id': id, 'title': title, 'body': body, 'contentUri': contentUri});
  @override
  Future<void> showFailed(
          {required int id, required String title, required String body}) =>
      _call('showFailed', {'id': id, 'title': title, 'body': body});
  @override
  Future<void> cancel(int id) => _call('cancel', {'id': id});
}

class NoopDownloadNotificationService implements DownloadNotificationService {
  const NoopDownloadNotificationService();
  @override
  Future<void> requestPermission() async {}
  @override
  Future<void> syncBackgroundService(
      {required bool active,
      String title = '',
      String body = '',
      int progress = 0,
      int max = 100,
      bool indeterminate = true}) async {}
  @override
  Future<void> showProgress(
      {required int id,
      required String title,
      required String body,
      required int progress,
      required int max,
      required bool indeterminate}) async {}
  @override
  Future<void> showCompleted(
      {required int id,
      required String title,
      required String body,
      String? contentUri}) async {}
  @override
  Future<void> showFailed(
      {required int id, required String title, required String body}) async {}
  @override
  Future<void> cancel(int id) async {}
}

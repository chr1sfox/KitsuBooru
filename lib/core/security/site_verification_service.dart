import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'site_web_session_store.dart';

final siteWebSessionStoreProvider =
    Provider<SiteWebSessionStore>((ref) => SiteWebSessionStore());
final siteVerificationServiceProvider = Provider<SiteVerificationService>(
    (ref) => SiteVerificationService(ref.watch(siteWebSessionStoreProvider)));

class SiteVerificationService {
  SiteVerificationService(this.store, {MethodChannel? channel})
      : _channel = channel ??
            const MethodChannel('com.kitsubooru.kitsu/site_verification');
  final SiteWebSessionStore store;
  final MethodChannel _channel;

  /// Opens a visible page only in response to a user action. No challenge
  /// interaction is performed by Dart or native code.
  Future<bool> verifySite(String url,
      {required String expectedHost,
      required String reloadLabel,
      required String doneLabel,
      required String closeLabel}) async {
    final uri = Uri.tryParse(url);
    final host = SiteWebSessionStore.normalizeHost(expectedHost);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.host.toLowerCase() != host ||
        uri.port != 443) {
      throw ArgumentError('Invalid verification URL');
    }
    try {
      final result =
          await _channel.invokeMapMethod<String, dynamic>('verifySite', {
        'url': url,
        'expectedHost': host,
        'reloadLabel': reloadLabel,
        'doneLabel': doneLabel,
        'closeLabel': closeLabel
      });
      if (result?['verified'] != true ||
          result?['cookie'] is! String ||
          result?['userAgent'] is! String) return false;
      final session = SiteWebSession(
          cookie: result!['cookie'] as String,
          userAgent: result['userAgent'] as String);
      if (!session.isValid) return false;
      await store.saveSession(host, session);
      return true;
    } on MissingPluginException {
      return false;
    } catch (_) {
      throw StateError('Site verification failed');
    }
  }

  Future<void> clearWebCookies() async {
    await store.clearAll();
    try {
      await _channel.invokeMethod<void>('clearWebCookies');
    } on MissingPluginException {
      // Unit tests / platforms without Android's WebView have no native jar.
    } catch (_) {
      throw StateError('Unable to clear WebView cookies');
    }
  }
}

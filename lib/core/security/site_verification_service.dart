import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'site_verification_bottom_sheet.dart';
import 'site_verification_outcome.dart';
import 'site_web_session_store.dart';

export 'site_verification_outcome.dart';

final siteWebSessionStoreProvider =
    Provider<SiteWebSessionStore>((ref) => SiteWebSessionStore());
final siteVerificationServiceProvider = Provider<SiteVerificationService>(
    (ref) => SiteVerificationService(ref.watch(siteWebSessionStoreProvider)));

typedef SiteVerificationPresenter = Future<SiteVerificationOutcome?> Function(
    BuildContext context,
    {required String targetUrl,
    required String expectedHost,
    required SiteWebSessionStore store,
    required MethodChannel channel});

class SiteVerificationService {
  SiteVerificationService(this.store,
      {MethodChannel? channel, SiteVerificationPresenter? presenter})
      : _channel = channel ??
            const MethodChannel('com.kitsubooru.kitsu/site_verification'),
        _presenter = presenter ?? SiteVerificationBottomSheet.show;
  final SiteWebSessionStore store;
  final MethodChannel _channel;
  final SiteVerificationPresenter _presenter;
  bool _presenting = false;

  Future<String?> getDefaultUserAgent() =>
      store.getDefaultUserAgent(channel: _channel);

  /// Opens a visible page only in response to a user action. The sheet saves
  /// the browser session to secure storage before returning public metadata.
  Future<SiteVerificationResult?> verifySite(BuildContext context, String url,
      {required String expectedHost}) async {
    final uri = Uri.tryParse(url);
    final host = SiteWebSessionStore.normalizeHost(expectedHost);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.host.toLowerCase() != host ||
        uri.port != 443) {
      throw ArgumentError('Invalid verification URL');
    }
    if (_presenting || !context.mounted) return null;
    _presenting = true;
    try {
      final outcome = await _presenter(context,
          targetUrl: url, expectedHost: host, store: store, channel: _channel);
      return outcome?.verified == true ? outcome : null;
    } catch (_) {
      throw StateError('Site verification failed');
    } finally {
      _presenting = false;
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

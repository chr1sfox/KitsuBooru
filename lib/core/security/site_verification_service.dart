import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../booru/booru_models.dart';
import 'site_web_session_store.dart';

final siteWebSessionStoreProvider =
    Provider<SiteWebSessionStore>((ref) => SiteWebSessionStore());
final siteVerificationServiceProvider = Provider<SiteVerificationService>(
    (ref) => SiteVerificationService(ref.watch(siteWebSessionStoreProvider)));

/// Public metadata read from the exact post the user verified. No credentials.
class SiteVerificationResult {
  const SiteVerificationResult(
      {this.pageTagCategories = const {}, this.pageRating});
  final Map<String, TagCategory> pageTagCategories;
  final PostRating? pageRating;
}

class SiteVerificationService {
  SiteVerificationService(this.store, {MethodChannel? channel})
      : _channel = channel ??
            const MethodChannel('com.kitsubooru.kitsu/site_verification');
  final SiteWebSessionStore store;
  final MethodChannel _channel;

  Future<String?> getDefaultUserAgent() =>
      store.getDefaultUserAgent(channel: _channel);

  /// Opens a visible page only in response to a user action. No challenge
  /// interaction is performed by Dart or native code.
  Future<SiteVerificationResult?> verifySite(String url,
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
          result?['userAgent'] is! String) return null;
      final session = SiteWebSession(
          cookie: result!['cookie'] as String,
          userAgent: result['userAgent'] as String);
      if (!session.isValid) return null;
      await store.saveSession(host, session);
      final categories = <String, TagCategory>{};
      final raw = result['pageTagCategories'];
      if (raw is Map) {
        for (final entry in raw.entries) {
          if (entry.key is! String || entry.value is! String) continue;
          final category = switch (entry.value) {
            'artist' => TagCategory.artist,
            'character' => TagCategory.character,
            'copyright' => TagCategory.copyright,
            'general' => TagCategory.general,
            'meta' || 'metadata' => TagCategory.meta,
            _ => TagCategory.unknown,
          };
          if ((entry.key as String).trim().isNotEmpty &&
              category != TagCategory.unknown) {
            categories[entry.key as String] = category;
          }
        }
      }
      final rating = PostRating.fromName(result['pageRating'] as String? ?? '');
      return SiteVerificationResult(
          pageTagCategories: Map.unmodifiable(categories),
          pageRating: rating == PostRating.unknown ? null : rating);
    } on MissingPluginException {
      return null;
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

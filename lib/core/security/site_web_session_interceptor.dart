import 'package:dio/dio.dart';

import 'site_web_session_store.dart';

/// Installed after profile auth. Only the configured site's bare/www HTML
/// endpoints receive its session; the adapter validates every redirect hop.
class SiteWebSessionInterceptor extends Interceptor {
  SiteWebSessionInterceptor(this.store, this.origin);
  final SiteWebSessionStore store;
  final Uri origin;

  @override
  void onRequest(
      RequestOptions options, RequestInterceptorHandler handler) async {
    final uri = options.uri;
    if (uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        !{
          origin.host,
          origin.host.startsWith('www.')
              ? origin.host.substring(4)
              : 'www.${origin.host}'
        }.contains(uri.host) ||
        uri.port != origin.port ||
        uri.path !=
            '${origin.path.replaceFirst(RegExp(r'/$'), '')}/index.php' ||
        uri.queryParameters['page'] != 'post' ||
        uri.queryParameters['s'] != 'view') {
      handler.next(options);
      return;
    }
    options.followRedirects = false;
    try {
      final session = await store.readSession(origin.host);
      if (session != null) {
        final cookies = <String, String>{};
        void merge(String value) {
          for (final part in value.split(';')) {
            final equal = part.indexOf('=');
            if (equal > 0) {
              cookies[part.substring(0, equal).trim()] =
                  part.substring(equal + 1).trim();
            }
          }
        }

        for (final entry in options.headers.entries.toList()) {
          if (entry.key.toLowerCase() == 'cookie' &&
              session.cookie.isNotEmpty) {
            merge(entry.value.toString());
            options.headers.remove(entry.key);
          } else if (entry.key.toLowerCase() == 'user-agent') {
            options.headers.remove(entry.key);
          }
        }
        if (session.cookie.isNotEmpty) {
          merge(session.cookie);
          options.headers['Cookie'] = cookies.entries
              .map((entry) => '${entry.key}=${entry.value}')
              .join('; ');
        }
        options.headers['User-Agent'] = session.userAgent;
      }
    } catch (_) {
      // Optional enrichment still works without an unavailable secure store.
    }
    handler.next(options);
  }
}

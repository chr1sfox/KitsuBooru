import '../models/booru_api_type.dart';
import 'kitsu_http_client.dart';

/// Public media requests never carry profile credentials.
Map<String, String> buildMediaRequestHeaders({
  required BooruApiType apiType,
  String? baseUrl,
  String? mediaUrl,
}) {
  const defaults = <BooruApiType, String>{
    BooruApiType.danbooru: 'https://danbooru.donmai.us/',
    BooruApiType.gelbooru: 'https://gelbooru.com/',
    BooruApiType.gelbooruV2: 'https://rule34.xxx/',
    BooruApiType.moebooru: 'https://yande.re/',
    BooruApiType.e621: 'https://e621.net/',
    BooruApiType.zerochan: 'https://www.zerochan.net/',
    BooruApiType.sankaku: 'https://sankaku.app/',
    BooruApiType.shimmie2: 'https://rule34.paheal.net/',
  };
  final uri = Uri.tryParse(baseUrl?.trim() ?? '');
  // Only an HTTPS origin is emitted: never forward userinfo, paths or queries.
  var referer = uri != null && uri.scheme == 'https' && uri.host.isNotEmpty
      ? Uri(
              scheme: 'https',
              host: uri.host,
              port: uri.hasPort ? uri.port : null,
              path: '/')
          .toString()
      : defaults[apiType];
  const legacySankakuHosts = {
    'chan.sankakucomplex.com',
    'beta.sankakucomplex.com',
    'sankakucomplex.com',
    'www.sankakucomplex.com',
    'sankakuapi.com',
    'capi-v2.sankakucomplex.com',
  };
  final refererHost = Uri.tryParse(referer ?? '')?.host.toLowerCase();
  final mediaHost = Uri.tryParse(mediaUrl ?? '')?.host.toLowerCase();
  if ((apiType == BooruApiType.gelbooru ||
          apiType == BooruApiType.gelbooruV2) &&
      refererHost != null &&
      refererHost.startsWith('api.') &&
      refererHost.length > 4 &&
      mediaHost != refererHost) {
    final parsed = Uri.parse(referer!);
    referer = parsed.replace(host: refererHost.substring(4)).toString();
  }
  if (apiType == BooruApiType.zerochan && refererHost == 'zerochan.net') {
    referer = defaults[BooruApiType.zerochan];
  }
  if (apiType == BooruApiType.sankaku &&
      legacySankakuHosts.contains(refererHost) &&
      mediaHost != refererHost) {
    referer = defaults[BooruApiType.sankaku];
  }
  return <String, String>{
    'User-Agent': switch (apiType) {
      BooruApiType.zerochan => KitsuHttpClient.zerochanUserAgent,
      BooruApiType.e621 => KitsuHttpClient.e621UserAgent,
      _ => KitsuHttpClient.defaultUserAgent,
    },
    if (referer != null) 'Referer': referer,
  };
}

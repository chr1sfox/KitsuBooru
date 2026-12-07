import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/models/booru_api_type.dart';
import '../../../core/network/booru_media_headers.dart';

/// A credential-free HTTPS favicon origin, independent of server URL paths.
Uri? bookmarkFaviconUri(String? baseUrl) {
  final uri = Uri.tryParse(baseUrl?.trim() ?? '');
  if (uri == null ||
      !const ['http', 'https'].contains(uri.scheme.toLowerCase()) ||
      uri.host.isEmpty) return null;
  return Uri(
    scheme: 'https',
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: '/favicon.ico',
  );
}

String bookmarkSiteName(String? baseUrl, {String? fallbackName}) {
  final host = bookmarkFaviconUri(baseUrl)?.host.toLowerCase() ?? '';
  final cleanHost = host.replaceFirst(RegExp(r'^www\.'), '');
  return switch (cleanHost) {
    'safebooru.donmai.us' || 'safebooru.org' => 'Safebooru',
    'danbooru.donmai.us' => 'Danbooru',
    'gelbooru.com' => 'Gelbooru',
    'rule34.xxx' => 'Rule34',
    'sankaku.app' || 'chan.sankakucomplex.com' => 'Sankaku',
    'e621.net' => 'e621',
    'yande.re' => 'Yande.re',
    'konachan.com' || 'konachan.net' => 'Konachan',
    'zerochan.net' => 'Zerochan',
    _ => cleanHost.isNotEmpty ? cleanHost : (fallbackName ?? '?'),
  };
}

/// Small public favicon with a theme-colored emblem while unavailable.
class BookmarkSiteIcon extends StatelessWidget {
  const BookmarkSiteIcon(
      {super.key, required this.serverBaseUrl, required this.apiType});

  final String? serverBaseUrl;
  final BooruApiType apiType;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final name = bookmarkSiteName(serverBaseUrl);
    final (background, foreground) = switch (name) {
      'Safebooru' => (colors.tertiaryContainer, colors.onTertiaryContainer),
      'Danbooru' => (colors.secondaryContainer, colors.onSecondaryContainer),
      'Gelbooru' => (colors.primaryContainer, colors.onPrimaryContainer),
      'Rule34' => (colors.errorContainer, colors.onErrorContainer),
      _ => switch (apiType) {
          BooruApiType.sankaku => (colors.tertiary, colors.onTertiary),
          BooruApiType.e621 => (colors.secondary, colors.onSecondary),
          _ => (colors.primary, colors.onPrimary),
        },
    };
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
          color: background, borderRadius: BorderRadius.circular(4)),
      child: Center(
          child: Text(name.characters.first.toUpperCase(),
              style: TextStyle(
                  color: foreground,
                  fontSize: 10,
                  fontWeight: FontWeight.bold))),
    );
    final uri = bookmarkFaviconUri(serverBaseUrl);
    return SizedBox(
      width: 16,
      height: 16,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: uri == null
            ? fallback
            : CachedNetworkImage(
                imageUrl: uri.toString(),
                httpHeaders: buildMediaRequestHeaders(
                    apiType: apiType,
                    baseUrl: uri.origin,
                    mediaUrl: uri.toString()),
                memCacheWidth: 48,
                memCacheHeight: 48,
                fit: BoxFit.contain,
                placeholder: (_, __) => fallback,
                errorWidget: (_, __, ___) => fallback,
              ),
      ),
    );
  }
}

class BookmarkSiteBadge extends StatelessWidget {
  const BookmarkSiteBadge(
      {super.key,
      required this.serverBaseUrl,
      required this.apiType,
      this.serverName});

  final String? serverBaseUrl;
  final BooruApiType apiType;
  final String? serverName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
          color: colors.scrim.withOpacity(.78),
          borderRadius: BorderRadius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          BookmarkSiteIcon(serverBaseUrl: serverBaseUrl, apiType: apiType),
          const SizedBox(width: 4),
          Flexible(
              child: Text(
                  bookmarkSiteName(serverBaseUrl, fallbackName: serverName),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.brightness == Brightness.dark
                          ? colors.onSurface
                          : colors.onInverseSurface,
                      fontWeight: FontWeight.bold))),
        ]),
      ),
    );
  }
}

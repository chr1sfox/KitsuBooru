import 'dart:convert';

import '../booru/booru_models.dart';
import 'site_verification_outcome.dart';

/// Read-only inspection: no challenge interaction, input, clicks or solving.
const siteVerificationInspectionScript = r'''
(() => {
  const sidebar = document.getElementById('tag-sidebar');
  const isChallenge = Boolean(document.querySelector(
    '#challenge-form, #cf-challenge-running, #challenge-running'
  )) || /just a moment|checking your browser|attention required/i.test(document.title);
  const categories = Object.create(null);
  if (sidebar && !isChallenge) {
    sidebar.querySelectorAll('li').forEach(li => {
      const type = Array.from(li.classList).map(c =>
        /^tag-type-(artist|character|copyright|general|metadata|meta)$/.exec(c)
      ).find(Boolean);
      if (!type) return;
      for (const a of li.querySelectorAll('a')) {
        const text = a.textContent.trim();
        if (!text || ['?', '+', '-'].includes(text) || /^\d+$/.test(text)) continue;
        let name = text;
        try {
          const link = new URL(a.getAttribute('href'), location.href);
          if (['wiki', 'account', 'user'].includes(link.searchParams.get('page')) ||
              /(?:^|\/)(wiki|account|user)(?:\/|$)/i.test(link.pathname)) continue;
          name = link.searchParams.get('tags') || text;
        } catch (_) {}
        name = name.trim().replace(/\s+/g, '_').toLowerCase();
        if (name) categories[name] = type[1] === 'metadata' ? 'meta' : type[1];
        break;
      }
    });
  }
  let stats = document.getElementById('stats');
  let statistics = stats ? stats.textContent : '';
  if (!statistics) {
    const heading = Array.from(document.querySelectorAll('h1,h2,h3,h4,h5,h6'))
      .find(h => h.textContent.trim().toLowerCase() === 'statistics');
    for (let node = heading && heading.nextElementSibling; node; node = node.nextElementSibling) {
      if (/^H[1-6]$/.test(node.tagName)) break;
      statistics += ' ' + node.textContent;
    }
  }
  const rating = /\bRating\s*:\s*(Safe|General|Sensitive|Questionable|Explicit)\b/i.exec(statistics);
  return JSON.stringify({url: location.href, sidebar: !!sidebar, isChallenge,
    pageTagCategories: categories, pageRating: rating ? rating[1].toLowerCase() : null});
})()
''';

bool isVerificationSiteUrl(String url, String expectedHost) {
  final uri = Uri.tryParse(url);
  final site = expectedHost.replaceFirst(RegExp(r'^www\.'), '');
  return uri != null &&
      uri.scheme == 'https' &&
      uri.userInfo.isEmpty &&
      uri.port == 443 &&
      (uri.host == site || uri.host.endsWith('.$site'));
}

bool isVerificationNavigationAllowed(String url, String expectedHost) =>
    isVerificationSiteUrl(url, expectedHost) ||
    (Uri.tryParse(url)?.host == 'challenges.cloudflare.com' &&
        isVerificationSiteUrl(url, 'challenges.cloudflare.com'));

class SiteVerificationPage {
  const SiteVerificationPage(
      {required this.url,
      required this.hasSidebar,
      required this.isChallenge,
      required this.metadata});
  final String url;
  final bool hasSidebar;
  final bool isChallenge;
  final SiteVerificationResult metadata;

  static SiteVerificationPage? decode(Object raw) {
    try {
      // Android versions may return either the JS string or its JSON encoding.
      dynamic value = raw;
      for (var i = 0; i < 2 && value is String; i++) {
        value = jsonDecode(value);
      }
      if (value is! Map || value['url'] is! String) return null;
      final categories = <String, TagCategory>{};
      final entries = value['pageTagCategories'];
      if (entries is Map) {
        for (final entry in entries.entries) {
          if (entry.key is! String || (entry.key as String).trim().isEmpty) {
            continue;
          }
          final category = switch (entry.value) {
            'artist' => TagCategory.artist,
            'character' => TagCategory.character,
            'copyright' => TagCategory.copyright,
            'general' => TagCategory.general,
            'meta' || 'metadata' => TagCategory.meta,
            _ => TagCategory.unknown,
          };
          if (category != TagCategory.unknown) {
            categories[entry.key as String] = category;
          }
        }
      }
      final rating = PostRating.fromName(
          value['pageRating'] is String ? value['pageRating'] as String : '');
      return SiteVerificationPage(
          url: value['url'] as String,
          hasSidebar: value['sidebar'] == true,
          isChallenge: value['isChallenge'] != false,
          metadata: SiteVerificationResult(
              pageTagCategories: Map.unmodifiable(categories),
              pageRating: rating == PostRating.unknown ? null : rating));
    } catch (_) {
      return null;
    }
  }

  /// A root redirect can finish verification, but list/other-post tags must
  /// never be attributed to the requested post.
  SiteVerificationResult metadataFor(String targetUrl, String expectedHost) {
    if (isChallenge || !isVerificationSiteUrl(url, expectedHost)) {
      return const SiteVerificationResult();
    }
    final target = Uri.parse(targetUrl);
    final current = Uri.parse(url);
    final id = target.queryParameters['id'];
    if (id == null ||
        current.path != target.path ||
        current.queryParameters['page'] != 'post' ||
        current.queryParameters['s'] != 'view' ||
        current.queryParameters['id'] != id) {
      return const SiteVerificationResult();
    }
    return metadata;
  }
}

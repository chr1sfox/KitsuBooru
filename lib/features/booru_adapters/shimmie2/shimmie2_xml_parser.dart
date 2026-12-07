import 'package:flutter/foundation.dart';

/// Parsed result of a Shimmie2 `/api/danbooru/find_posts` XML document.
@immutable
class Shimmie2XmlPostsDocument {
  const Shimmie2XmlPostsDocument({
    required this.entries,
    this.totalCount,
    this.offset,
  });

  final List<Map<String, String>> entries;
  final int? totalCount;
  final int? offset;
}

/// Lightweight, dependency-free XML parser for Shimmie2's Danbooru-compatible
/// `/api/danbooru/find_posts` XML response (`<posts count="..." offset="...">`
/// containing `<tag .../>` or `<post .../>` child elements).
///
/// Decodes standard XML entities (`&amp;`, `&lt;`, `&gt;`, `&quot;`, `&apos;`)
/// and numeric character references (`&#...;` / `&#x...;`).
abstract final class Shimmie2XmlParser {
  static final RegExp _rootPostsTagRegex = RegExp(
    r'<posts\b([^>]*?)(/?)>',
    caseSensitive: false,
    dotAll: true,
  );

  // Shimmie2 `ext/danbooru_api` outputs `<tag .../>` elements on instances like
  // rule34.paheal.net, while some Shimmie2 forks emit `<post .../>`.
  static final RegExp _entryElementRegex = RegExp(
    r'<(?:tag|post)\b([^>]*?)/?>',
    caseSensitive: false,
    dotAll: true,
  );

  static final RegExp _attributeRegex = RegExp(
    r'''([A-Za-z_][A-Za-z0-9_.:-]*)\s*=\s*(?:"([^"]*)"|'([^']*)')''',
    dotAll: true,
  );

  static final RegExp _numericEntityRegex = RegExp(r'&#(x?)([0-9A-Fa-f]+);');

  /// Parses [xml] returned by `/api/danbooru/find_posts`.
  ///
  /// Throws [FormatException] if [xml] does not contain a `<posts>` root tag.
  static Shimmie2XmlPostsDocument parsePostsXml(String xml) {
    final trimmed = xml.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Empty XML response');
    }

    final rootMatch = _rootPostsTagRegex.firstMatch(trimmed);
    if (rootMatch == null) {
      throw const FormatException('Missing <posts> root element in XML');
    }

    final rootAttrs = parseAttributes(rootMatch.group(1) ?? '');
    final totalCount = int.tryParse(rootAttrs['count'] ?? '');
    final offset = int.tryParse(rootAttrs['offset'] ?? '');
    final isSelfClosingRoot = rootMatch.group(2) == '/';

    if (isSelfClosingRoot) {
      return Shimmie2XmlPostsDocument(
        entries: const <Map<String, String>>[],
        totalCount: totalCount,
        offset: offset,
      );
    }

    final bodyStart = rootMatch.end;
    final closeIdx = trimmed.toLowerCase().lastIndexOf('</posts>');
    final innerXml = closeIdx >= bodyStart
        ? trimmed.substring(bodyStart, closeIdx)
        : trimmed.substring(bodyStart);

    final entries = <Map<String, String>>[];
    for (final match in _entryElementRegex.allMatches(innerXml)) {
      final rawAttrs = match.group(1) ?? '';
      final attrs = parseAttributes(rawAttrs);
      if (attrs.isNotEmpty) {
        entries.add(attrs);
      }
    }

    return Shimmie2XmlPostsDocument(
      entries: entries,
      totalCount: totalCount,
      offset: offset,
    );
  }

  /// Parses XML attribute pairs from [rawAttributes] into lowercase keys with
  /// XML entities decoded.
  static Map<String, String> parseAttributes(String rawAttributes) {
    final result = <String, String>{};
    for (final match in _attributeRegex.allMatches(rawAttributes)) {
      final name = match.group(1)?.trim().toLowerCase();
      if (name == null || name.isEmpty) continue;
      final value = match.group(2) ?? match.group(3) ?? '';
      result[name] = decodeXmlEntities(value);
    }
    return result;
  }

  /// Decodes XML predefined and numeric character entities.
  static String decodeXmlEntities(String input) {
    if (!input.contains('&')) {
      return input;
    }

    var decoded = input.replaceAllMapped(_numericEntityRegex, (match) {
      final isHex = match.group(1)?.toLowerCase() == 'x';
      final digits = match.group(2) ?? '';
      final codePoint = int.tryParse(digits, radix: isHex ? 16 : 10);
      if (codePoint == null || codePoint <= 0 || codePoint > 0x10FFFF) {
        return match.group(0)!;
      }
      return String.fromCharCode(codePoint);
    });

    decoded = decoded
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&');

    return decoded;
  }
}

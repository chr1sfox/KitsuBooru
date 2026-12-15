import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../core/booru/booru.dart';
import '../../../core/models/booru_api_type.dart';
import '../../booru_adapters/space_delimited_tag.dart';
import '../models/search_models.dart';

final _queryWhitespace = RegExp(r'\s+');

/// Parses the engine's query separator, preserving spaces in Zerochan tags.
List<String> tokenizeSearchQuery(String query, {BooruApiType? apiType}) {
  if (apiType == BooruApiType.zerochan) {
    return query
        .split(',')
        .map((tag) => tag.trim())
        .where((tag) => tag.isNotEmpty)
        .toList();
  }
  final trimmed = query.trim();
  return trimmed.isEmpty ? [] : trimmed.split(_queryWhitespace);
}

String joinSearchQuery(Iterable<String> tags, {BooruApiType? apiType}) =>
    tags.join(apiType == BooruApiType.zerochan ? ', ' : ' ');

/// Prepares a single tag from a post or bookmark for a search query.
String normalizeSearchTag(String tag, {required BooruApiType apiType}) =>
    apiType == BooruApiType.zerochan
        ? tag.trim()
        : normalizeSpaceDelimitedTag(tag);

List<String> parseAlwaysIncludeTags(String? json) {
  if (json == null) return [];
  try {
    final value = jsonDecode(json);
    if (value is List) {
      return value.whereType<String>().expand(tokenizeSearchQuery).toList();
    }
  } on FormatException {
    return [];
  }
  return [];
}

List<String> mergeAlwaysIncludeTags(
    List<String> tags, List<String> alwaysIncludeTags) {
  final seen = <String>{};
  return [...tags, ...alwaysIncludeTags].where(seen.add).toList();
}

String _toggle(String query, String tag, bool exclude, BooruApiType? apiType) {
  final trimmed = tag.trim();
  final name = trimmed.startsWith('-') ? trimmed.substring(1) : trimmed;
  final clean = apiType == BooruApiType.zerochan
      ? name.trim()
      : normalizeSpaceDelimitedTag(name);
  if (clean.isEmpty) return query;
  final target = exclude ? '-$clean' : clean;
  final tags = tokenizeSearchQuery(query, apiType: apiType);
  final existed = tags.contains(target);
  tags.removeWhere((value) => value == clean || value == '-$clean');
  if (!existed) tags.add(target);
  return joinSearchQuery(tags, apiType: apiType);
}

String toggleIncludeTag(String query, String tag, {BooruApiType? apiType}) =>
    _toggle(query, tag, false, apiType);
String toggleExcludeTag(String query, String tag, {BooruApiType? apiType}) =>
    _toggle(query, tag, true, apiType);
String copySingleTag(String tag) => tag;
String copyFullTagList(Iterable<String> tags) => tags.join(' ');
TagLimitWarning? checkTagLimit(
    {required List<String> effectiveTags,
    required BooruCapabilities capabilities,
    required bool isAuthenticated}) {
  final max = isAuthenticated
      ? capabilities.maxTagsPerQueryAuthenticated
      : capabilities.maxTagsPerQueryAnonymous;
  if (max == null || effectiveTags.length <= max) return null;
  return TagLimitWarning(
      currentTagCount: effectiveTags.length,
      maxAllowedTags: max,
      isAuthenticated: isAuthenticated);
}

/// Category accents are harmonized through Material's generated color scheme.
class TagCategoryStyle {
  static Color colorFor(TagCategory category, Brightness brightness) {
    final seed = switch (category) {
      TagCategory.general => const Color(0xff526a82),
      TagCategory.artist => const Color(0xffac4752),
      TagCategory.character => const Color(0xff528147),
      TagCategory.copyright => const Color(0xff8555a5),
      TagCategory.meta => const Color(0xffa45d34),
      TagCategory.species => const Color(0xff96702f),
      TagCategory.lore => const Color(0xff397e7d),
      TagCategory.studio => const Color(0xff965b83),
      TagCategory.unknown => const Color(0xff6d6871),
    };
    return ColorScheme.fromSeed(seedColor: seed, brightness: brightness)
        .primary;
  }
}

import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../core/booru/booru.dart';
import '../models/search_models.dart';

List<String> tokenizeSearchQuery(String query) =>
    query.trim().isEmpty ? [] : query.trim().split(RegExp(r'\s+'));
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

String _toggle(String query, String tag, bool exclude) {
  final clean = tag.startsWith('-') ? tag.substring(1) : tag;
  if (clean.isEmpty || clean.contains(RegExp(r'\s'))) return query;
  final target = exclude ? '-$clean' : clean;
  final tags = tokenizeSearchQuery(query);
  final existed = tags.contains(target);
  tags.removeWhere((value) => value == clean || value == '-$clean');
  if (!existed) tags.add(target);
  return tags.join(' ');
}

String toggleIncludeTag(String query, String tag) => _toggle(query, tag, false);
String toggleExcludeTag(String query, String tag) => _toggle(query, tag, true);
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

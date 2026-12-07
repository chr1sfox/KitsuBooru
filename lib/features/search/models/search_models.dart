import 'package:flutter/foundation.dart';
import '../../../core/booru/booru.dart';
import '../../../core/database/kitsu_database.dart';
import '../../../core/network/network.dart';

@immutable
class TagLimitWarning {
  const TagLimitWarning(
      {required this.currentTagCount,
      required this.maxAllowedTags,
      required this.isAuthenticated});
  final int currentTagCount;
  final int maxAllowedTags;
  final bool isAuthenticated;
}

@immutable
class ProfileWithServer {
  ProfileWithServer(
      {required this.profile,
      required this.server,
      required List<String> alwaysIncludeTags})
      : alwaysIncludeTags = List.unmodifiable(alwaysIncludeTags);
  final Profile profile;
  final Server server;
  final List<String> alwaysIncludeTags;
}

@immutable
class TagAutocompleteState {
  TagAutocompleteState(
      {this.prefix = '',
      List<BooruTagSuggestion> suggestions = const [],
      this.isLoading = false,
      this.isUnsupported = false,
      this.tooShort = false,
      this.errorCode})
      : suggestions = List.unmodifiable(suggestions);
  final String prefix;
  final List<BooruTagSuggestion> suggestions;
  final bool isLoading;
  final bool isUnsupported;
  final bool tooShort;
  final NetworkErrorCode? errorCode;
}

@immutable
class SearchQueryState {
  SearchQueryState(
      {this.rawQuery = '',
      List<String> tags = const [],
      this.ratingFilter,
      this.sortOrder = PostSortOrder.newest,
      List<String> alwaysIncludeTags = const [],
      List<String> effectiveTags = const [],
      this.tagLimitWarning})
      : tags = List.unmodifiable(tags),
        alwaysIncludeTags = List.unmodifiable(alwaysIncludeTags),
        effectiveTags = List.unmodifiable(effectiveTags);
  final String rawQuery;
  final List<String> tags;
  final PostRating? ratingFilter;
  final PostSortOrder sortOrder;
  final List<String> alwaysIncludeTags;
  final List<String> effectiveTags;
  final TagLimitWarning? tagLimitWarning;
}

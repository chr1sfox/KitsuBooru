import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/booru/booru.dart';
import '../../../core/database/kitsu_database.dart';
import '../../../core/models/auth_type.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../core/providers/core_providers.dart';
import '../../booru_adapters/providers/booru_adapter_providers.dart';
import '../../feed/persistence/feed_session_codec.dart';
import '../controllers/tag_autocomplete_controller.dart';
import '../models/search_models.dart';
import '../utils/search_query_utils.dart';

final tagAutocompleteControllerProvider = StateNotifierProvider.autoDispose<
    TagAutocompleteController,
    TagAutocompleteState>((ref) => TagAutocompleteController());
final profileSearchControllerProvider = AsyncNotifierProvider.family<
    ProfileSearchController,
    SearchQueryState,
    int>(ProfileSearchController.new);

class ProfileSearchController
    extends FamilyAsyncNotifier<SearchQueryState, int> {
  late int _profileId;
  late Profile _profile;
  late BooruCapabilities _capabilities;
  late BooruApiType _apiType;
  Future<void> _writes = Future.value();
  @override
  Future<SearchQueryState> build(int arg) async {
    _profileId = arg;
    final profile = await ref.watch(profilesDaoProvider).getProfileById(arg);
    if (profile == null) throw ArgumentError.value(arg, 'profileId');
    _profile = profile;
    final adapter = await ref.watch(booruAdapterForProfileProvider(arg).future);
    _capabilities = adapter.capabilities;
    _apiType = adapter.apiType;
    final session =
        await ref.watch(feedSessionsDaoProvider).getSessionForProfile(arg);
    final snapshot =
        session == null ? null : const FeedSessionCodec().decode(session);
    final sort = snapshot?.sortOrder ?? PostSortOrder.newest;
    return _make(
        session?.searchQuery ?? '',
        snapshot?.ratingFilter,
        _capabilities.supportedSorts.contains(sort)
            ? sort
            : PostSortOrder.newest);
  }

  SearchQueryState _make(String query, PostRating? rating, PostSortOrder sort) {
    final tags = tokenizeSearchQuery(query, apiType: _apiType);
    final always = parseAlwaysIncludeTags(_profile.alwaysIncludeTagsJson);
    final effective = mergeAlwaysIncludeTags(tags, always);
    return SearchQueryState(
        rawQuery: query,
        tags: tags,
        ratingFilter: rating,
        sortOrder: sort,
        alwaysIncludeTags: always,
        effectiveTags: effective,
        tagLimitWarning: checkTagLimit(
            effectiveTags: effective,
            capabilities: _capabilities,
            isAuthenticated: _profile.authType != AuthType.anonymous));
  }

  Future<void> setQuery(String query) async {
    final previous = state.requireValue;
    state = AsyncData(_make(query, previous.ratingFilter, previous.sortOrder));
    // Serialize writes so fast typing cannot persist an older query last.
    final dao = ref.read(feedSessionsDaoProvider);
    final id = _profileId;
    final write = _writes.then((_) => dao.upsertSession(FeedSessionsCompanion(
        profileId: Value(id), searchQuery: Value(query))));
    _writes = write.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    await write;
  }

  void setRatingFilter(PostRating? rating) {
    final previous = state.requireValue;
    state = AsyncData(_make(previous.rawQuery, rating, previous.sortOrder));
  }

  void setSortOrder(PostSortOrder sort) {
    final previous = state.requireValue;
    state = AsyncData(_make(previous.rawQuery, previous.ratingFilter, sort));
  }
}

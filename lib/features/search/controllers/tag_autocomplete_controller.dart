import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/booru/booru.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../core/network/network.dart';
import '../models/search_models.dart';

class _CacheEntry {
  _CacheEntry(this.suggestions, this.time);
  final List<BooruTagSuggestion> suggestions;
  final DateTime time;
}

class TagAutocompleteController extends StateNotifier<TagAutocompleteState> {
  TagAutocompleteController(
      {this.debounce = const Duration(milliseconds: 300),
      this.cacheTtl = const Duration(minutes: 5),
      this.maxCacheEntries = 200,
      DateTime Function()? now})
      : assert(maxCacheEntries > 0),
        _now = now ?? DateTime.now,
        super(TagAutocompleteState());
  final Duration debounce;
  final Duration cacheTtl;
  final int maxCacheEntries;
  final DateTime Function() _now;
  final _cache = <(int, String), _CacheEntry>{};
  Timer? _timer;
  CancelToken? _token;
  int _sequence = 0;

  void search(
      {required int serverId,
      required BooruAdapter adapter,
      required String prefix}) {
    final sequence = ++_sequence;
    _timer?.cancel();
    _token?.cancel();
    _token = null;
    final normalized = prefix.trim();
    if (!adapter.capabilities.supportsTagAutocomplete) {
      state = TagAutocompleteState(prefix: prefix, isUnsupported: true);
      return;
    }
    final minLength = adapter.apiType == BooruApiType.e621 ? 3 : 1;
    if (normalized.length < minLength) {
      state = TagAutocompleteState(prefix: prefix, tooShort: true);
      return;
    }
    // Preserve case: engines are not guaranteed to have case-insensitive tags.
    final key = (serverId, normalized);
    final cached = _cache.remove(key);
    if (cached != null && _now().difference(cached.time) < cacheTtl) {
      _cache[key] = cached;
      state =
          TagAutocompleteState(prefix: prefix, suggestions: cached.suggestions);
      return;
    }
    state = TagAutocompleteState(prefix: prefix, isLoading: true);
    _timer = Timer(debounce, () async {
      final token = CancelToken();
      _token = token;
      try {
        final result =
            await adapter.autocompleteTags(normalized, cancelToken: token);
        if (!mounted || sequence != _sequence || token.isCancelled) return;
        final suggestions = List<BooruTagSuggestion>.unmodifiable(result);
        _cache[key] = _CacheEntry(suggestions, _now());
        while (_cache.length > maxCacheEntries) {
          _cache.remove(_cache.keys.first);
        }
        state = TagAutocompleteState(prefix: prefix, suggestions: suggestions);
      } catch (error) {
        if (!mounted || sequence != _sequence || token.isCancelled) return;
        final code = error is KitsuNetworkException
            ? error.code
            : error is DioException
                ? mapDioException(error).code
                : NetworkErrorCode.unknown;
        state = TagAutocompleteState(prefix: prefix, errorCode: code);
      }
    });
  }

  @override
  void dispose() {
    _sequence++;
    _timer?.cancel();
    _token?.cancel();
    super.dispose();
  }
}

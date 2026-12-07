import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/booru/booru.dart';
import '../../booru_adapters/providers/booru_adapter_providers.dart';

@immutable
class PoolsState {
  PoolsState({
    List<BooruPool> pools = const [],
    this.query = '',
    this.page = 0,
    this.hasMore = false,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasError = false,
    this.isSupported = true,
  }) : pools = List.unmodifiable(pools);

  final List<BooruPool> pools;
  final String query;
  final int page;
  final bool hasMore;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasError;
  final bool isSupported;

  PoolsState copyWith({
    List<BooruPool>? pools,
    String? query,
    int? page,
    bool? hasMore,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasError,
    bool? isSupported,
  }) =>
      PoolsState(
        pools: pools ?? this.pools,
        query: query ?? this.query,
        page: page ?? this.page,
        hasMore: hasMore ?? this.hasMore,
        isLoading: isLoading ?? this.isLoading,
        isLoadingMore: isLoadingMore ?? this.isLoadingMore,
        hasError: hasError ?? this.hasError,
        isSupported: isSupported ?? this.isSupported,
      );
}

final poolsControllerProvider =
    AutoDisposeNotifierProviderFamily<PoolsController, PoolsState, int>(
        PoolsController.new);

class PoolsController extends AutoDisposeFamilyNotifier<PoolsState, int> {
  late int _profileId;
  int _generation = 0;
  bool _disposed = false;
  CancelToken? _cancel;

  @override
  PoolsState build(int arg) {
    _profileId = arg;
    _disposed = false;
    _generation = 0;
    _cancel = null;
    ref.onDispose(() {
      _disposed = true;
      _generation++;
      _cancel?.cancel();
    });
    unawaited(Future.microtask(() {
      if (!_disposed && _generation == 0) return loadInitial();
    }));
    return PoolsState(isLoading: true);
  }

  Future<void> loadInitial() => _load(query: state.query);

  Future<void> search(String query) => _load(query: query.trim());

  Future<void> refresh() => _load(query: state.query);

  Future<void> loadMore() async {
    if (_disposed ||
        state.isLoading ||
        state.isLoadingMore ||
        !state.hasMore ||
        !state.isSupported) return;
    await _load(query: state.query, append: true);
  }

  Future<void> _load({required String query, bool append = false}) async {
    if (_disposed) return;
    final generation = ++_generation;
    _cancel?.cancel();
    final cancel = _cancel = CancelToken();
    final page = append ? state.page + 1 : 1;
    state = append
        ? state.copyWith(isLoadingMore: true, hasError: false)
        : PoolsState(query: query, isLoading: true);
    bool isCurrent() =>
        !_disposed && generation == _generation && !cancel.isCancelled;
    try {
      final adapter =
          await ref.read(booruAdapterForProfileProvider(_profileId).future);
      if (!isCurrent()) return;
      if (adapter is! PoolCapableAdapter) {
        state = PoolsState(query: query, isSupported: false);
        return;
      }
      final result = await (adapter as PoolCapableAdapter).fetchPools(
          query: query.isEmpty ? null : query, page: page, cancelToken: cancel);
      if (!isCurrent()) return;
      final seen = <String>{};
      state = PoolsState(
        pools: [
          for (final pool in [if (append) ...state.pools, ...result.pools])
            if (seen.add(pool.id)) pool,
        ],
        query: query,
        page: result.page,
        hasMore: result.hasMore,
      );
    } catch (_) {
      if (!isCurrent()) return;
      state = state.copyWith(
          isLoading: false, isLoadingMore: false, hasError: true);
    }
  }
}

/// Adapters preserve the pool's page order, including engines with batch APIs.
Future<List<BooruPost>> loadPoolPostsForProfile(
  WidgetRef ref,
  int profileId,
  BooruPool pool, {
  int limit = 100,
  CancelToken? cancelToken,
}) async {
  final adapter =
      await ref.read(booruAdapterForProfileProvider(profileId).future);
  if (cancelToken?.isCancelled ?? false) return const [];
  if (adapter is! PoolCapableAdapter) return const [];
  return (adapter as PoolCapableAdapter)
      .fetchPoolPosts(pool, limit: limit, cancelToken: cancelToken);
}

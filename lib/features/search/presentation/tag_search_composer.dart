import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/booru/booru.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../feed/presentation/feed_labels.dart' show categoryLabel;
import '../providers/favorite_tags_provider.dart';
import '../providers/recent_search_tags_provider.dart';
import '../utils/search_query_utils.dart';

/// Live autocomplete state rendered by [showTagSearchComposer].
class TagComposerSuggestions {
  const TagComposerSuggestions({
    this.suggestions = const <BooruTagSuggestion>[],
    this.isLoading = false,
    this.hasError = false,
  });

  final List<BooruTagSuggestion> suggestions;
  final bool isLoading;
  final bool hasError;
}

/// Sync or async callback that returns tag suggestions for [prefix].
typedef TagSuggestionFetcher = FutureOr<List<BooruTagSuggestion>> Function(
  String prefix,
);

/// Opens a fullscreen Material 3 Boorusama-style tag-chip search composer.
///
/// Returns the final ordered list of raw tags (e.g. `['cat_ears', '-lowres']`)
/// when the user confirms via the Search button or keyboard submit, or `null`
/// if the user backs out without searching.
///
/// Supply either:
/// - [onPrefixChanged] + [suggestionsBuilder] (for Riverpod-backed debounced
///   remote autocomplete such as `tagAutocompleteControllerProvider`), or
/// - [fetchSuggestions] (for local or direct sync/async suggestion lookups such
///   as `BookmarksController.suggestLocalTags`).
Future<List<String>?> showTagSearchComposer(
  BuildContext context, {
  List<String> initialTags = const <String>[],
  BooruApiType? apiType,
  void Function(String prefix)? onPrefixChanged,
  TagComposerSuggestions Function(BuildContext context, WidgetRef ref)?
      suggestionsBuilder,
  TagSuggestionFetcher? fetchSuggestions,
  Duration debounce = Duration.zero,
  String? Function(BuildContext context, List<String> currentTags)?
      tagLimitWarningBuilder,
  String? title,
  String? hintText,
}) {
  return Navigator.of(context, rootNavigator: true).push<List<String>>(
    MaterialPageRoute<List<String>>(
      fullscreenDialog: true,
      builder: (_) => _TagSearchComposerPage(
        initialTags: initialTags,
        apiType: apiType,
        onPrefixChanged: onPrefixChanged,
        suggestionsBuilder: suggestionsBuilder,
        fetchSuggestions: fetchSuggestions,
        debounce: debounce,
        tagLimitWarningBuilder: tagLimitWarningBuilder,
        title: title,
        hintText: hintText,
      ),
    ),
  );
}

class _TagSearchComposerPage extends ConsumerStatefulWidget {
  const _TagSearchComposerPage({
    required this.initialTags,
    this.apiType,
    this.onPrefixChanged,
    this.suggestionsBuilder,
    this.fetchSuggestions,
    required this.debounce,
    this.tagLimitWarningBuilder,
    this.title,
    this.hintText,
  });

  final List<String> initialTags;
  final BooruApiType? apiType;
  final void Function(String prefix)? onPrefixChanged;
  final TagComposerSuggestions Function(BuildContext context, WidgetRef ref)?
      suggestionsBuilder;
  final TagSuggestionFetcher? fetchSuggestions;
  final Duration debounce;
  final String? Function(BuildContext context, List<String> currentTags)?
      tagLimitWarningBuilder;
  final String? title;
  final String? hintText;

  @override
  ConsumerState<_TagSearchComposerPage> createState() =>
      _TagSearchComposerPageState();
}

class _TagSearchComposerPageState
    extends ConsumerState<_TagSearchComposerPage> {
  final TextEditingController _input = TextEditingController();
  final FocusNode _focus = FocusNode();
  late List<String> _tags;
  TagComposerSuggestions _localSuggestions = const TagComposerSuggestions();
  Timer? _debounceTimer;
  int _fetchGeneration = 0;
  bool _hasTypedPrefix = false;

  @override
  void initState() {
    super.initState();
    _tags = <String>[];
    for (final raw in widget.initialTags) {
      _appendRawToken(raw);
    }
    if (widget.fetchSuggestions != null) {
      _scheduleLocalFetch('');
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _appendRawToken(String raw, {bool exclude = false}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    final isNegated = exclude || trimmed.startsWith('-');
    final name = trimmed.replaceFirst(RegExp(r'^-+'), '');
    final apiType = widget.apiType;
    final base =
        apiType == null ? name : normalizeSearchTag(name, apiType: apiType);
    if (base.isEmpty) return;
    final token = isNegated ? '-$base' : base;
    final opposite = isNegated ? base : '-$base';
    _tags.remove(opposite);
    if (!_tags.contains(token)) {
      _tags.add(token);
    }
  }

  List<String> _effectivePreviewTags() {
    final pending = tokenizeSearchQuery(_input.text, apiType: widget.apiType);
    if (pending.isEmpty) return List<String>.unmodifiable(_tags);
    final preview = List<String>.of(_tags);
    for (final raw in pending) {
      final isNegated = raw.startsWith('-');
      final base = raw.replaceFirst(RegExp(r'^-+'), '');
      if (base.isEmpty) continue;
      final token = isNegated ? '-$base' : base;
      final opposite = isNegated ? base : '-$base';
      preview.remove(opposite);
      if (!preview.contains(token)) preview.add(token);
    }
    return List<String>.unmodifiable(preview);
  }

  void _onInputChanged(String value) {
    final tokens = tokenizeSearchQuery(value, apiType: widget.apiType);
    final prefix = (tokens.lastOrNull ?? '').replaceFirst(RegExp(r'^-+'), '');
    setState(() => _hasTypedPrefix = prefix.isNotEmpty);
    if (widget.onPrefixChanged != null) {
      widget.onPrefixChanged!(prefix);
    }
    if (widget.fetchSuggestions != null) {
      _scheduleLocalFetch(prefix);
    }
  }

  void _scheduleLocalFetch(String prefix) {
    _debounceTimer?.cancel();
    final generation = ++_fetchGeneration;
    Future<void> run() async {
      try {
        final result = widget.fetchSuggestions!(prefix);
        if (result is Future<List<BooruTagSuggestion>>) {
          if (mounted) {
            setState(() {
              _localSuggestions = TagComposerSuggestions(
                suggestions: _localSuggestions.suggestions,
                isLoading: true,
              );
            });
          }
          final resolved = await result;
          if (!mounted || generation != _fetchGeneration) return;
          setState(() {
            _localSuggestions = TagComposerSuggestions(suggestions: resolved);
          });
        } else {
          if (!mounted || generation != _fetchGeneration) return;
          setState(() {
            _localSuggestions = TagComposerSuggestions(suggestions: result);
          });
        }
      } catch (_) {
        if (!mounted || generation != _fetchGeneration) return;
        setState(() {
          _localSuggestions = const TagComposerSuggestions(hasError: true);
        });
      }
    }

    if (widget.debounce <= Duration.zero) {
      unawaited(run());
    } else {
      _debounceTimer = Timer(widget.debounce, () => unawaited(run()));
    }
  }

  void _pickSuggestion(String tagName, {required bool exclude}) {
    setState(() {
      _appendRawToken(tagName, exclude: exclude);
      _input.clear();
      _hasTypedPrefix = false;
    });
    if (widget.onPrefixChanged != null) {
      widget.onPrefixChanged!('');
    }
    if (widget.fetchSuggestions != null) {
      _scheduleLocalFetch('');
    }
    _focus.requestFocus();
  }

  void _removeTag(String tag) {
    setState(() => _tags.remove(tag));
  }

  void _pickFavorite(String query) {
    setState(() {
      for (final token in tokenizeSearchQuery(query, apiType: widget.apiType)) {
        _appendRawToken(token);
      }
      _input.clear();
      _hasTypedPrefix = false;
    });
    widget.onPrefixChanged?.call('');
    if (widget.fetchSuggestions != null) _scheduleLocalFetch('');
    _focus.requestFocus();
  }

  void _onInputSubmitted(String value) {
    final trimmed = value.trim();
    if (trimmed.isNotEmpty) {
      for (final token in tokenizeSearchQuery(trimmed, apiType: widget.apiType)) {
        _appendRawToken(token);
      }
      _input.clear();
    }
    _submitAll();
  }

  void _submitAll() {
    final trimmed = _input.text.trim();
    if (trimmed.isNotEmpty) {
      for (final token in tokenizeSearchQuery(trimmed, apiType: widget.apiType)) {
        _appendRawToken(token);
      }
    }
    if (_tags.isNotEmpty) {
      try {
        unawaited(
            ref.read(recentSearchTagsProvider.notifier).recordTags(_tags));
      } catch (_) {
        // Optional history must never prevent submitting a search.
      }
    }
    Navigator.of(context).pop(List<String>.unmodifiable(_tags));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final recentTags =
        ref.watch(recentSearchTagsProvider).valueOrNull ?? const <String>[];
    final showRecentTags = !_hasTypedPrefix && recentTags.isNotEmpty;
    final favoriteTags =
        ref.watch(favoriteTagsProvider).valueOrNull ?? const <String>[];
    final showFavoriteTags = !_hasTypedPrefix && favoriteTags.isNotEmpty;
    final currentQuery =
        joinSearchQuery(_effectivePreviewTags(), apiType: widget.apiType);
    final isFavorite =
        FavoriteTagsController.containsTag(favoriteTags, currentQuery);
    final watchedSuggestions = widget.suggestionsBuilder?.call(context, ref);
    final suggestions = watchedSuggestions != null
        ? (_hasTypedPrefix
            ? watchedSuggestions
            : const TagComposerSuggestions())
        : _localSuggestions;
    final warningText =
        widget.tagLimitWarningBuilder?.call(context, _effectivePreviewTags());

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const Key('tag-composer-back'),
          tooltip: l.actionBack,
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(widget.title ?? l.searchAction),
        actions: [
          if (currentQuery.isNotEmpty)
            IconButton(
              key: const Key('tag-composer-favorite'),
              tooltip: isFavorite ? l.tagFavoriteRemove : l.tagFavoriteAdd,
              icon: Icon(
                isFavorite ? Icons.star_rounded : Icons.star_outline_rounded,
                color: isFavorite ? colorScheme.primary : null,
              ),
              onPressed: () => ref
                  .read(favoriteTagsProvider.notifier)
                  .toggleTag(currentQuery),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              key: const Key('tag-composer-search'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: _submitAll,
              icon: const Icon(Icons.search_rounded, size: 18),
              label: Text(l.searchAction),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_tags.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Wrap(
                  key: const Key('tag-composer-chips'),
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tag in _tags)
                      InputChip(
                        key: ValueKey('tag-chip-$tag'),
                        label: Text(tag),
                        deleteIcon: const Icon(Icons.close_rounded, size: 16),
                        onDeleted: () => _removeTag(tag),
                        backgroundColor: tag.startsWith('-')
                            ? colorScheme.errorContainer
                            : colorScheme.secondaryContainer,
                        labelStyle: TextStyle(
                          color: tag.startsWith('-')
                              ? colorScheme.onErrorContainer
                              : colorScheme.onSecondaryContainer,
                        ),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: TextField(
                key: const Key('tag-composer-input'),
                controller: _input,
                focusNode: _focus,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: colorScheme.surfaceContainerHighest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide.none,
                  ),
                  hintText: widget.hintText ?? l.searchHint,
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _input.text.isNotEmpty
                      ? IconButton(
                          key: const Key('tag-composer-clear-input'),
                          tooltip: l.selectionClear,
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _input.clear();
                            _onInputChanged('');
                          },
                        )
                      : null,
                ),
                onChanged: _onInputChanged,
                onSubmitted: _onInputSubmitted,
              ),
            ),
            if (warningText != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  warningText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
              ),
            if (suggestions.isLoading) const LinearProgressIndicator(),
            if (suggestions.hasError)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  l.autocompleteError,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            Expanded(
              child: ListView.builder(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemCount: suggestions.suggestions.length +
                    (showRecentTags ? 1 : 0) +
                    (showFavoriteTags ? 1 : 0),
                itemBuilder: (context, index) {
                  if (showFavoriteTags && index == 0) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(children: [
                            Icon(Icons.star_rounded,
                                size: 18, color: colorScheme.primary),
                            const SizedBox(width: 8),
                            Text(l.searchFavoriteTags,
                                style: theme.textTheme.labelLarge),
                          ]),
                          const SizedBox(height: 8),
                          Wrap(
                            key: const Key('favorite-tags-wrap'),
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              for (final tag in favoriteTags)
                                InputChip(
                                  key: ValueKey('favorite-tag-$tag'),
                                  label: Text(tag),
                                  onPressed: () => _pickFavorite(tag),
                                  deleteIcon:
                                      const Icon(Icons.close_rounded, size: 16),
                                  deleteButtonTooltipMessage:
                                      l.tagFavoriteRemove,
                                  onDeleted: () => ref
                                      .read(favoriteTagsProvider.notifier)
                                      .removeTag(tag),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }
                  if (showRecentTags && index == (showFavoriteTags ? 1 : 0)) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(children: [
                            Icon(Icons.history_rounded,
                                size: 18, color: colorScheme.onSurfaceVariant),
                            const SizedBox(width: 8),
                            Text(l.searchRecentTags,
                                style: theme.textTheme.labelLarge),
                            const Spacer(),
                            TextButton(
                              key: const Key('recent-tags-clear'),
                              onPressed: () => ref
                                  .read(recentSearchTagsProvider.notifier)
                                  .clearAll(),
                              child: Text(l.searchClearRecent),
                            ),
                          ]),
                          Wrap(
                            key: const Key('recent-tags-wrap'),
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              for (final tag in recentTags)
                                InputChip(
                                  key: ValueKey('recent-tag-$tag'),
                                  label: Text(tag),
                                  onPressed: () =>
                                      _pickSuggestion(tag, exclude: false),
                                  deleteIcon:
                                      const Icon(Icons.close_rounded, size: 16),
                                  onDeleted: () => ref
                                      .read(recentSearchTagsProvider.notifier)
                                      .removeTag(tag),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }
                  final suggestion = suggestions.suggestions[index -
                      (showRecentTags ? 1 : 0) -
                      (showFavoriteTags ? 1 : 0)];
                  final tagColor = switch (suggestion.category) {
                    TagCategory.artist => colorScheme.primary,
                    TagCategory.character ||
                    TagCategory.species =>
                      colorScheme.tertiary,
                    TagCategory.copyright ||
                    TagCategory.lore ||
                    TagCategory.studio =>
                      colorScheme.secondary,
                    TagCategory.meta => colorScheme.error,
                    TagCategory.general => colorScheme.onSurfaceVariant,
                    TagCategory.unknown => colorScheme.outline,
                  };
                  final count = suggestion.postCount;
                  String compactCount(int value) {
                    if (value < 1000) return '$value';
                    final divisor = value < 1000000 ? 1000 : 1000000;
                    final number = value / divisor;
                    final text = number >= 100
                        ? number.toStringAsFixed(0)
                        : number
                            .toStringAsFixed(1)
                            .replaceFirst(RegExp(r'\.0$'), '');
                    return '$text${divisor == 1000 ? 'k' : 'M'}';
                  }

                  final secondary = suggestion.antecedentName != null
                      ? '${suggestion.antecedentName} ? ${suggestion.name}'
                      : suggestion.category == TagCategory.unknown
                          ? null
                          : categoryLabel(l, suggestion.category);
                  return InkWell(
                    key: ValueKey('tag-suggestion-${suggestion.name}'),
                    onTap: () => _pickSuggestion(suggestion.name,
                        exclude: _input.text.trimLeft().startsWith('-')),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 4),
                      child: Row(children: [
                        Container(
                            width: 4,
                            height: 24,
                            decoration: BoxDecoration(
                                color: tagColor,
                                borderRadius: BorderRadius.circular(4))),
                        const SizedBox(width: 10),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              Text(suggestion.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium
                                      ?.copyWith(color: tagColor)),
                              if (secondary != null)
                                Text(secondary,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                        color: colorScheme.onSurfaceVariant)),
                            ])),
                        if (count != null)
                          Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              child: Text(compactCount(count),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ]))),
                        SizedBox(
                            width: 32,
                            height: 32,
                            child: IconButton.filledTonal(
                                padding: EdgeInsets.zero,
                                iconSize: 18,
                                tooltip: l.tagExclude,
                                icon: const Icon(Icons.remove_rounded),
                                onPressed: () => _pickSuggestion(
                                    suggestion.name,
                                    exclude: true))),
                      ]),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

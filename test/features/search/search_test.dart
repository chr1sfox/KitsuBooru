import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/features/search/search.dart';

class MockAdapter extends Mock implements BooruAdapter {}

const caps = BooruCapabilities(
    supportedAuthTypes: {AuthType.anonymous},
    paginationMode: BooruPaginationMode.page,
    supportsIdCursorPagination: false,
    supportedSorts: {PostSortOrder.newest},
    supportsTagAutocomplete: true,
    supportsTagCategories: true,
    supportsTagAliases: false,
    supportsMetatags: true,
    supportsServerFavorites: false,
    supportsBatchPostLookup: false,
    hasExpiringMediaUrls: false,
    maxTagsPerQueryAnonymous: 2,
    maxPostsPerPage: 20,
    supportsAnonymousBrowsing: true);
MockAdapter adapter(
    {BooruApiType type = BooruApiType.danbooru,
    BooruCapabilities capabilities = caps}) {
  final a = MockAdapter();
  when(() => a.apiType).thenReturn(type);
  when(() => a.capabilities).thenReturn(capabilities);
  return a;
}

void main() {
  test('tokenizes raw tags and metatags without changing spelling', () {
    expect(
        tokenizeSearchQuery(
            '  Cat -DOG rating:general\tid:<123 order:score score:>5 '),
        [
          'Cat',
          '-DOG',
          'rating:general',
          'id:<123',
          'order:score',
          'score:>5'
        ]);
    expect(copySingleTag('MiXeD'), 'MiXeD');
    expect(copyFullTagList(['a', '-B']), 'a -B');
  });
  test('include and exclude toggles replace opposites', () {
    expect(toggleIncludeTag('-Cat bird', 'Cat'), 'bird Cat');
    expect(toggleIncludeTag('Cat bird', 'Cat'), 'bird');
    expect(toggleExcludeTag('Cat bird', 'Cat'), 'bird -Cat');
    expect(toggleExcludeTag('-Cat', 'Cat'), '');
    expect(toggleIncludeTag('bird', 'Example\t Tag'), 'bird Example_Tag');
  });
  test('Zerochan queries preserve spaces and toggle comma-delimited tags', () {
    const apiType = BooruApiType.zerochan;
    const tags = ['Fantasy World', '-Example Character'];
    final query = joinSearchQuery(tags, apiType: apiType);
    expect(tokenizeSearchQuery(query, apiType: apiType), tags);
    expect(tokenizeSearchQuery(' , Fantasy World, , ', apiType: apiType),
        ['Fantasy World']);
    expect(toggleIncludeTag(query, 'Example Character', apiType: apiType),
        'Fantasy World, Example Character');
  });
  test('merge and limit retain all tags with case intact', () {
    final tags =
        mergeAlwaysIncludeTags(['Cat', '-dog'], ['Cat', 'cat', 'id:1']);
    expect(tags, ['Cat', '-dog', 'cat', 'id:1']);
    final warning = checkTagLimit(
        effectiveTags: tags, capabilities: caps, isAuthenticated: false)!;
    expect(warning.currentTagCount, 4);
    expect(warning.maxAllowedTags, 2);
    expect(
        checkTagLimit(
            effectiveTags: tags, capabilities: caps, isAuthenticated: true),
        isNull);
    expect(tags.length, 4);
    expect(
        parseAlwaysIncludeTags('["Cat", "-dog tag"]'), ['Cat', '-dog', 'tag']);
  });
  test('debounces, cancels and drops stale responses', () async {
    final a = adapter();
    final calls = <String>[];
    final tokens = <CancelToken>[];
    final pending = <Completer<List<BooruTagSuggestion>>>[];
    when(() =>
            a.autocompleteTags(any(), cancelToken: any(named: 'cancelToken')))
        .thenAnswer((inv) {
      calls.add(inv.positionalArguments.first as String);
      tokens.add(inv.namedArguments[#cancelToken] as CancelToken);
      final c = Completer<List<BooruTagSuggestion>>();
      pending.add(c);
      return c.future;
    });
    final controller =
        TagAutocompleteController(debounce: const Duration(milliseconds: 10));
    addTearDown(controller.dispose);
    controller.search(serverId: 1, adapter: a, prefix: 'a');
    controller.search(serverId: 1, adapter: a, prefix: 'ab');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(calls, ['ab']);
    controller.search(serverId: 1, adapter: a, prefix: 'abc');
    expect(tokens.first.isCancelled, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    pending.last.complete([const BooruTagSuggestion(name: 'new')]);
    await Future<void>.delayed(Duration.zero);
    pending.first.complete([const BooruTagSuggestion(name: 'old')]);
    await Future<void>.delayed(Duration.zero);
    expect(controller.state.suggestions.single.name, 'new');
  });
  test(
      'cache is isolated by server and handles minimum and unsupported engines',
      () async {
    final a = adapter();
    var count = 0;
    when(() =>
            a.autocompleteTags(any(), cancelToken: any(named: 'cancelToken')))
        .thenAnswer((_) async => [BooruTagSuggestion(name: '${++count}')]);
    final c = TagAutocompleteController(debounce: Duration.zero);
    addTearDown(c.dispose);
    c.search(serverId: 1, adapter: a, prefix: 'cat');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    c.search(serverId: 2, adapter: a, prefix: 'cat');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(c.state.suggestions.single.name, '2');
    c.search(serverId: 1, adapter: a, prefix: 'cat');
    expect(c.state.suggestions.single.name, '1');
    c.search(
        serverId: 1, adapter: adapter(type: BooruApiType.e621), prefix: 'ab');
    expect(c.state.tooShort, isTrue);
    final unsupported = adapter(
        capabilities: const BooruCapabilities(
            supportedAuthTypes: {},
            paginationMode: BooruPaginationMode.page,
            supportsIdCursorPagination: false,
            supportedSorts: {},
            supportsTagAutocomplete: false,
            supportsTagCategories: false,
            supportsTagAliases: false,
            supportsMetatags: false,
            supportsServerFavorites: false,
            supportsBatchPostLookup: false,
            hasExpiringMediaUrls: false,
            maxPostsPerPage: 1,
            supportsAnonymousBrowsing: true));
    c.search(serverId: 1, adapter: unsupported, prefix: 'cat');
    expect(c.state.isUnsupported, isTrue);
  });
}

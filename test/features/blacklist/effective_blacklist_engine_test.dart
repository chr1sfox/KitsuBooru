import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru_models.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/features/blacklist/blacklist.dart';

Blacklist list(int id, BlacklistScope scope,
        {bool enabled = true,
        String mode = 'merge',
        int serverId = 20,
        int profileId = 30}) =>
    Blacklist(
      id: id,
      scope: scope,
      name: '',
      isEnabled: enabled,
      combinationMode: mode,
      serverId: scope == BlacklistScope.server ? serverId : null,
      profileId: scope == BlacklistScope.profile ? profileId : null,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
BlacklistRule rule(int id, int listId, String expression,
        {bool enabled = true}) =>
    BlacklistRule(
      id: id,
      blacklistId: listId,
      expression: expression,
      isEnabled: enabled,
      sortOrder: 0,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

void main() {
  final lists = [
    list(1, BlacklistScope.global),
    list(2, BlacklistScope.server),
    list(3, BlacklistScope.profile)
  ];
  final rules = [rule(1, 1, 'tag_a'), rule(2, 2, 'tag_b'), rule(3, 3, 'tag_c')];
  final posts = [
    const BooruPost(postId: 'a', tags: ['tag_a']),
    const BooruPost(postId: 'b', tags: ['tag_b']),
    const BooruPost(postId: 'c', tags: ['tag_c']),
    const BooruPost(postId: 'all', tags: ['tag_a', 'tag_b', 'tag_c']),
    const BooruPost(postId: 'visible'),
  ];
  EffectiveBlacklistEngine build(
          {List<Blacklist>? containers,
          List<BlacklistRule>? entries,
          bool bypass = false}) =>
      EffectiveBlacklistEngine.compile(
        profileId: 30,
        serverId: 20,
        blacklists: containers ?? lists,
        rules: entries ?? rules,
        isBypassed: bypass,
      );

  test('three scopes union and ignore unrelated server and profile', () {
    final engine = build(containers: [
      ...lists,
      list(4, BlacklistScope.server, serverId: 99),
      list(5, BlacklistScope.profile, profileId: 99)
    ], entries: [
      ...rules,
      rule(4, 4, '-tag_a'),
      rule(5, 5, '-tag_a')
    ]);
    final result = engine.evaluateBatch(posts);
    expect(result.visiblePosts.map((p) => p.postId), ['visible']);
    expect(result.hiddenPosts, hasLength(4));
    expect(engine.rules.map((r) => r.id), [1, 2, 3]);
  });

  test('one post matching three rules counts once and records every rule ID',
      () {
    final engine = build();
    final first = engine.evaluateBatch([posts[3], posts[3]]);
    expect(first.uniqueHiddenCount, 1);
    expect(first.matchesByRuleId, {1: 1, 2: 1, 3: 1});
    expect(first.matchedRulesByPostId, {
      'all': {1, 2, 3}
    });
    final second = engine.evaluateBatch(posts);
    expect(second.uniqueHiddenCount, 4);
    expect(second.matchesByRuleId, {1: 2, 2: 2, 3: 2});
    expect(first.uniqueHiddenCount, 1); // snapshots never mutate
    expect(engine.evaluateBatch(posts).uniqueHiddenCount, 4);
  });

  test('session counts can discover additional matches without double counting',
      () {
    final engine = build();
    engine.evaluateBatch([posts.first]);
    final result = engine.evaluateBatch([
      posts.first.copyWith(tags: ['tag_a', 'tag_b'])
    ]);
    expect(result.uniqueHiddenCount, 1);
    expect(result.matchesByRuleId, {1: 1, 2: 1});
    expect(result.sessionStats.matchedRulesByPostId, {
      'a': {1, 2}
    });
  });

  test('disabled blacklist and rule are ignored', () {
    final result = build(containers: [
      list(1, BlacklistScope.global, enabled: false),
      ...lists.skip(1)
    ], entries: [
      rules.first,
      rule(2, 2, 'tag_b', enabled: false),
      rules.last
    ]).evaluateBatch(posts);
    expect(result.hiddenPosts.map((p) => p.postId), ['c', 'all']);
    expect(result.matchesByRuleId, {3: 2});
  });

  test('active imported profile replace suppresses global and server', () {
    final result = build(containers: [
      ...lists.take(2),
      list(3, BlacklistScope.profile, mode: 'replace')
    ]).evaluateBatch(posts);
    expect(result.hiddenPosts.map((p) => p.postId), ['c', 'all']);
    expect(result.matchesByRuleId, {3: 2});
  });

  test('empty replacement overrides parents; disabled replacement falls back',
      () {
    final replacement = list(3, BlacklistScope.profile, mode: 'replace');
    expect(
        build(
                containers: [...lists.take(2), replacement],
                entries: rules.take(2).toList())
            .evaluateBatch(posts)
            .hiddenPosts,
        isEmpty);
    final disabled =
        list(3, BlacklistScope.profile, mode: 'replace', enabled: false);
    expect(
        build(containers: [...lists.take(2), disabled]).rules.map((r) => r.id),
        [1, 2]);
  });

  test('server replace does not suppress union parents', () {
    expect(
        build(containers: [
          lists.first,
          list(2, BlacklistScope.server, mode: 'replace'),
          lists.last
        ]).rules,
        hasLength(3));
  });

  test('bypass reveals posts immediately and preserves historical stats', () {
    final engine = build();
    engine.evaluateBatch([posts[3]]);
    engine.toggleBypass();
    final bypassed = engine.evaluateBatch(posts);
    expect(bypassed.visiblePosts, posts);
    expect(bypassed.hiddenPosts, isEmpty);
    expect(bypassed.matchedRulesByPostId, isEmpty);
    expect(bypassed.uniqueHiddenCount, 1);
    engine.toggleBypass();
    expect(engine.evaluateBatch(posts).uniqueHiddenCount, 4);
    engine.resetSession();
    expect(engine.sessionStats.uniqueHiddenCount, 0);
    expect(engine.sessionStats.matchesByRuleId, isEmpty);
  });

  test('bypass copies share session stats and preserve compiled rule objects',
      () {
    final engine = build();
    final bypassed = engine.withBypass(true);
    expect(identical(engine.rules, bypassed.rules), isTrue);
    expect(identical(engine.rules.first, bypassed.rules.first), isTrue);
    engine.evaluateBatch([posts.first]);
    expect(bypassed.sessionStats.uniqueHiddenCount, 1);
    expect(build(bypass: true).evaluateBatch(posts).uniqueHiddenCount, 0);
  });

  test('invalid imported rules are diagnosed without partial matching', () {
    final engine = build(entries: [rule(9, 1, 'tag_a order:score')]);
    expect(engine.rules, isEmpty);
    expect(engine.invalidRulesById[9]?.code,
        BlacklistParseErrorCode.unsupportedOperator);
    expect(engine.evaluateBatch(posts).hiddenPosts, isEmpty);
  });

  test('outputs and nested sets are immutable', () {
    final result = build().evaluateBatch(posts);
    expect(() => result.visiblePosts.clear(), throwsUnsupportedError);
    expect(() => result.matchedRulesByPostId['all']!.clear(),
        throwsUnsupportedError);
    expect(() => result.sessionStats.matchesByRuleId.clear(),
        throwsUnsupportedError);
  });
}

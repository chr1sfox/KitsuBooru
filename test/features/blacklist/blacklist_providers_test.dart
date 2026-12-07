import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru_models.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/blacklist/blacklist.dart';

void main() {
  late KitsuDatabase db;
  late ProviderContainer container;
  late BlacklistManagerController manager;
  late int serverId;
  late int profileId;
  const global = BlacklistTarget.global();
  const blocked = BooruPost(postId: 'blocked', tags: ['tag_a']);

  setUp(() async {
    db = KitsuDatabase.forTesting(NativeDatabase.memory());
    container = ProviderContainer(
        overrides: [kitsuDatabaseProvider.overrideWithValue(db)]);
    manager = container.read(blacklistManagerControllerProvider.notifier);
    serverId = await db.serversDao.insertServer(ServersCompanion.insert(
        name: 'Synthetic',
        apiType: BooruApiType.danbooru,
        baseUrl: 'https://synthetic.example'));
    profileId = await db.profilesDao.insertProfile(ProfilesCompanion.insert(
        serverId: serverId, name: 'Synthetic profile'));
    container.listen(blacklistSnapshotProvider, (_, __) {});
    container.listen(effectiveBlacklistProvider(profileId), (_, __) {});
    await container.read(effectiveBlacklistProvider(profileId).future);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<EffectiveBlacklistEngine> changedEngine(Future<void> Function() action,
      bool Function(EffectiveBlacklistEngine) predicate) async {
    final completer = Completer<EffectiveBlacklistEngine>();
    final subscription =
        container.listen(effectiveBlacklistProvider(profileId), (_, value) {
      value.whenData((engine) {
        if (!completer.isCompleted && predicate(engine)) {
          completer.complete(engine);
        }
      });
    });
    try {
      await action();
      return await completer.future.timeout(const Duration(seconds: 5));
    } finally {
      subscription.close();
    }
  }

  test('fresh install loads no containers and creates none on provider reads',
      () async {
    expect(await db.blacklistsDao.getAllBlacklists(), isEmpty);
    expect(
        container.read(globalBlacklistsProvider).requireValue.rules, isEmpty);
    expect(
        container
            .read(serverBlacklistsProvider(serverId))
            .requireValue
            .blacklists,
        isEmpty);
    expect(
        container.read(profileBlacklistsProvider(profileId)).requireValue.rules,
        isEmpty);
  });

  test('add, edit, toggle, delete and scoped reactive loads', () async {
    late int id;
    var engine = await changedEngine(() async {
      id = await manager.addRule(global, ' TAG_A ');
    }, (engine) => engine.rules.length == 1);
    expect(engine.matchingRuleIds(blocked), {id});
    expect(
        container
            .read(globalBlacklistsProvider)
            .requireValue
            .rules
            .single
            .expression,
        'tag_a');
    expect((await manager.loadScope(global)).rules.single.id, id);
    engine = await changedEngine(() => manager.editRule(id, 'tag_b'),
        (engine) => engine.rules.single.rule.expression == 'tag_b');
    expect(engine.matchingRuleIds(blocked), isEmpty);
    engine = await changedEngine(
        () => manager.toggleRule(id), (engine) => engine.rules.isEmpty);
    expect((await manager.loadScope(global)).rules.single.isEnabled, isFalse);
    await changedEngine(
        () => manager.toggleRule(id), (engine) => engine.rules.length == 1);
    await changedEngine(
        () => manager.deleteRule(id), (engine) => engine.rules.isEmpty);
    expect(await db.blacklistsDao.countRules(), 0);
  });

  test('quick-add into each scope, union, scoped search and isolation',
      () async {
    final server = BlacklistTarget.server(serverId);
    final profile = BlacklistTarget.profile(profileId);
    await manager.quickAddTag(global, 'TAG_A');
    await manager.quickAddTag(server, 'tag_b');
    final engine = await changedEngine(() async {
      await manager.quickAddTag(profile, 'tag_c');
    }, (engine) => engine.rules.length == 3);
    expect(
        engine.matchingRuleIds(
            const BooruPost(postId: 'all', tags: ['tag_a', 'tag_b', 'tag_c'])),
        hasLength(3));
    expect(
        container
            .read(serverBlacklistsProvider(serverId))
            .requireValue
            .rules
            .single
            .expression,
        'tag_b');
    expect(
        container
            .read(profileBlacklistsProvider(profileId))
            .requireValue
            .rules
            .single
            .expression,
        'tag_c');
    expect(await manager.searchRules('TAG_'), hasLength(3));
    final results =
        await manager.searchRules('tag_', targets: [server, profile]);
    expect(results.map((entry) => entry.blacklist.scope),
        [BlacklistScope.server, BlacklistScope.profile]);
    expect(
        (await manager.loadScope(BlacklistTarget.server(serverId + 100))).rules,
        isEmpty);
  });

  test('quick-add validates single raw tags including animated and gif',
      () async {
    for (final tag in ['tag_a tag_b', '-tag_a', 'rating:e']) {
      expect(() => manager.quickAddTag(global, tag),
          throwsA(isA<BlacklistManagerException>()));
    }
    await manager.quickAddTag(global, 'animated');
    await manager.quickAddTag(global, 'gif');
    expect((await manager.loadScope(global)).rules, hasLength(2));
  });

  test('case/whitespace deduplication is transactional under concurrent adds',
      () async {
    final ids = await Future.wait([
      manager.addRule(global, ' TAG_A\t TAG_B '),
      manager.addRule(global, 'tag_a tag_b'),
      manager.addRule(global, 'TAG_A TAG_B'),
    ]);
    expect(ids.toSet(), hasLength(1));
    expect(await db.blacklistsDao.getAllBlacklists(), hasLength(1));
    expect(await db.blacklistsDao.countRules(), 1);
    final other = await manager.addRule(global, 'tag_c');
    await expectLater(
        manager.editRule(other, 'TAG_A TAG_B'),
        throwsA(isA<BlacklistManagerException>().having(
            (e) => e.code, 'code', BlacklistManagerErrorCode.duplicateRule)));
    expect((await manager.loadScope(global)).rules.last.expression, 'tag_c');
  });

  test('validation failure creates no containers; missing rule is structured',
      () async {
    expect(() => manager.addRule(global, 'score:bad'),
        throwsA(isA<BlacklistParseException>()));
    expect(await db.blacklistsDao.getAllBlacklists(), isEmpty);
    await expectLater(
        manager.editRule(999, 'tag_a'),
        throwsA(isA<BlacklistManagerException>().having(
            (e) => e.code, 'code', BlacklistManagerErrorCode.ruleNotFound)));
    await expectLater(
        manager.toggleRule(999), throwsA(isA<BlacklistManagerException>()));
  });

  test('scope toggle updates all imported containers without deleting rules',
      () async {
    await manager.addRule(global, 'tag_a');
    final secondId = await db.blacklistsDao.insertBlacklist(
        BlacklistsCompanion.insert(scope: BlacklistScope.global, name: ''));
    await db.blacklistsDao.insertRule(BlacklistRulesCompanion.insert(
        blacklistId: secondId, expression: 'tag_b'));
    await changedEngine(
        () => manager.toggleScope(global), (engine) => engine.rules.isEmpty);
    expect(
        (await manager.loadScope(global))
            .blacklists
            .every((list) => !list.isEnabled),
        isTrue);
    final engine = await changedEngine(() => manager.toggleScope(global),
        (engine) => engine.rules.length == 2);
    expect(engine.rules, hasLength(2));
    expect(await db.blacklistsDao.countRules(), 2);
  });

  test(
      'adding and toggling preserve imported replace mode, name and enabled flag',
      () async {
    await manager.addRule(global, 'tag_a');
    final imported = await db.blacklistsDao.ensureProfileBlacklist(profileId,
        name: 'Synthetic import', combinationMode: 'replace', isEnabled: false);
    await manager.addRule(BlacklistTarget.profile(profileId), 'tag_b');
    var saved = (await db.blacklistsDao.getProfileBlacklist(profileId))!;
    expect(saved.name, 'Synthetic import');
    expect(saved.combinationMode, 'replace');
    expect(saved.isEnabled, isFalse);
    final engine = await changedEngine(
        () => manager.toggleScope(BlacklistTarget.profile(profileId)),
        (engine) =>
            engine.rules.length == 1 &&
            engine.rules.single.blacklistId == imported.id);
    expect(engine.matchingRuleIds(blocked), isEmpty);
    saved = (await db.blacklistsDao.getProfileBlacklist(profileId))!;
    expect(saved.combinationMode, 'replace');
    expect(saved.isEnabled, isTrue);
  });

  test('session bypass is per profile, preserves statistics and compiled rules',
      () async {
    final engine = await changedEngine(() async {
      await manager.addRule(global, 'tag_a');
    }, (engine) => engine.rules.length == 1);
    engine.evaluateBatch([blocked]);
    final bypassed = await changedEngine(() async {
      manager.toggleSessionBypass(profileId);
    }, (engine) => engine.isBypassed);
    expect(identical(engine.rules.single, bypassed.rules.single), isTrue);
    expect(bypassed.evaluateBatch([blocked]).visiblePosts, [blocked]);
    expect(bypassed.sessionStats.uniqueHiddenCount, 1);
    expect(container.read(blacklistSessionBypassProvider(profileId + 100)),
        isFalse);
    final restored = await changedEngine(() async {
      manager.toggleSessionBypass(profileId);
    }, (engine) => !engine.isBypassed);
    expect(restored.evaluateBatch([blocked]).uniqueHiddenCount, 1);
  });

  test(
      'external DAO writes trigger compilation and profile server changes react',
      () async {
    final secondServer = await db.serversDao.insertServer(
        ServersCompanion.insert(
            name: 'Other synthetic',
            apiType: BooruApiType.danbooru,
            baseUrl: 'https://other.example'));
    final scoped =
        await db.blacklistsDao.ensureServerBlacklist(secondServer, name: '');
    await db.blacklistsDao.insertRule(BlacklistRulesCompanion.insert(
        blacklistId: scoped.id, expression: 'tag_b'));
    final engine = await changedEngine(() async {
      await db.profilesDao.updateProfileById(
          profileId, ProfilesCompanion(serverId: Value(secondServer)));
    }, (engine) => engine.rules.length == 1);
    expect(engine.rules.single.rule.expression, 'tag_b');
    final globalList = await db.blacklistsDao.ensureGlobalBlacklist(name: '');
    await changedEngine(() async {
      await db.blacklistsDao.insertRule(BlacklistRulesCompanion.insert(
          blacklistId: globalList.id, expression: 'tag_a'));
    }, (engine) => engine.rules.length == 2);
  });

  test('unknown profile reports error instead of silently disabling filtering',
      () async {
    await expectLater(
        container.read(effectiveBlacklistProvider(999).future),
        throwsA(isA<BlacklistManagerException>().having(
            (e) => e.code, 'code', BlacklistManagerErrorCode.profileNotFound)));
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/app/router/app_router.dart';
import 'package:kitsu/features/blacklist/blacklist.dart';
import '../feed/feed_test_support.dart';

void main() {
  Future<FeedTestApp> boot(WidgetTester tester,
      {bool withProfile = true, String language = 'en'}) async {
    final app = (await tester
        .runAsync(() => FeedTestApp.create(withProfile: withProfile)))!;
    addTearDown(app.close);
    app.container.read(appRouterProvider).go(AppRoutes.blacklists);
    await pumpTestApp(tester, app, language: language);
    return app;
  }

  Future<void> add(WidgetTester tester, String expression) async {
    await tester.tap(find.byTooltip('Add rule'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('rule-expression')), expression);
    await tester.tap(find.text('Save'));
    await flushUi(tester);
  }

  testWidgets('scope selection keeps labels stable and identifies its target',
      (tester) async {
    await boot(tester);
    final segments = tester.widget<SegmentedButton<BlacklistScope>>(
        find.byType(SegmentedButton<BlacklistScope>));
    expect(segments.showSelectedIcon, isFalse);
    expect(find.text('Global blacklist rules'), findsOneWidget);
    final globalTile =
        tester.widget<SwitchListTile>(find.byKey(const Key('scope-enabled')));
    expect((globalTile.subtitle! as Text).data,
        'Applies to all sites and profiles');
    await tester.tap(find.text('Current server'));
    await flushUi(tester);
    final serverTile =
        tester.widget<SwitchListTile>(find.byKey(const Key('scope-enabled')));
    expect((serverTile.subtitle! as Text).data, startsWith('Applies to site: '));
    await tester.tap(find.text('Current profile'));
    await flushUi(tester);
    final profileTile =
        tester.widget<SwitchListTile>(find.byKey(const Key('scope-enabled')));
    expect((profileTile.subtitle! as Text).data,
        startsWith('Applies to profile: '));
  });

  testWidgets('split input and an existing compound rule', (tester) async {
    final app = await boot(tester);
    await tester.tap(find.byTooltip('Add rule'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('rule-expression')), 'fox ears tail');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('split-rules')));
    await tester.tap(find.text('Save'));
    await flushUi(tester);
    var snapshot = await tester.runAsync(() => app.container
        .read(blacklistManagerControllerProvider.notifier)
        .loadScope(const BlacklistTarget.global()));
    expect(snapshot!.rules.map((r) => r.expression).toSet(),
        {'fox', 'ears', 'tail'});
    await add(tester, 'fox synthetic_one synthetic_two');
    await tester.tap(find.byTooltip('Split into separate rules'));
    await flushUi(tester);
    snapshot = await tester.runAsync(() => app.container
        .read(blacklistManagerControllerProvider.notifier)
        .loadScope(const BlacklistTarget.global()));
    expect(snapshot!.rules.map((r) => r.expression).toSet(),
        {'fox', 'ears', 'tail', 'synthetic_one', 'synthetic_two'});
  });

  testWidgets('text import offers split semantics', (tester) async {
    final app = await boot(tester);
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('rules-data')), 'fox ears');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('split-rules')));
    await tester.tap(find.text('Import rules'));
    await flushUi(tester);
    final snapshot = await tester.runAsync(() => app.container
        .read(blacklistManagerControllerProvider.notifier)
        .loadScope(const BlacklistTarget.global()));
    expect(snapshot!.rules.map((r) => r.expression).toSet(), {'fox', 'ears'});
  });

  testWidgets(
      'add, edit, toggle, disable scope and delete across all three scopes',
      (tester) async {
    final app = await boot(tester);
    final targets = [
      const BlacklistTarget.global(),
      BlacklistTarget.server(app.serverId),
      BlacklistTarget.profile(app.profileId)
    ];
    final labels = ['Global', 'Current server', 'Current profile'];
    for (var i = 0; i < targets.length; i++) {
      await tester.tap(find.text(labels[i]));
      await flushUi(tester);
      await add(tester, 'synthetic_rule_$i');
      expect(find.text('synthetic_rule_$i'), findsOneWidget);
      await tester.tap(find.text('synthetic_rule_$i'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const Key('rule-expression')), 'edited_rule_$i');
      await tester.tap(find.text('Save'));
      await flushUi(tester);
      var snapshot = await tester.runAsync(() => app.container
          .read(blacklistManagerControllerProvider.notifier)
          .loadScope(targets[i]));
      final ruleId = snapshot!.rules.single.id;
      await tester.tap(find.byKey(ValueKey('rule-toggle-$ruleId')));
      await flushUi(tester);
      snapshot = await tester.runAsync(() => app.container
          .read(blacklistManagerControllerProvider.notifier)
          .loadScope(targets[i]));
      expect(snapshot!.rules.single.isEnabled, isFalse);
      await tester.tap(find.byKey(const Key('scope-enabled')));
      await flushUi(tester);
      snapshot = await tester.runAsync(() => app.container
          .read(blacklistManagerControllerProvider.notifier)
          .loadScope(targets[i]));
      expect(snapshot!.blacklists.single.isEnabled, isFalse);
      await tester.tap(find.byTooltip('Delete rule'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await flushUi(tester);
      expect(find.text('edited_rule_$i'), findsNothing);
      snapshot = await tester.runAsync(() => app.container
          .read(blacklistManagerControllerProvider.notifier)
          .loadScope(targets[i]));
      expect(snapshot!.rules, isEmpty);
    }
  });

  testWidgets(
      'search filters raw rule expressions; match count uses feed session',
      (tester) async {
    await boot(tester);
    await add(tester, 'blocked_tag');
    await add(tester, 'fox_ears');
    expect(find.text('1 loaded posts match'), findsOneWidget);
    await tester.enterText(
        find.byKey(const Key('blacklist-search')), 'BLOCKED');
    await tester.pumpAndSettle();
    expect(find.text('blocked_tag'), findsOneWidget);
    expect(find.text('fox_ears'), findsNothing);
    await tester.enterText(find.byKey(const Key('blacklist-search')), 'absent');
    await tester.pumpAndSettle();
    expect(find.text('No matching rules'), findsOneWidget);
  });

  testWidgets(
      'text and JSON transfer validate, deduplicate, export and preserve enabled flags',
      (tester) async {
    final app = await boot(tester);
    await tester.tap(find.byTooltip('Import / export rules'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('rules-data')), 'fox_ears\nsynthetic\nfox_ears');
    await tester.tap(find.text('Import rules'));
    await flushUi(tester);
    expect(
        find.text('Imported 2 rules; skipped 1 duplicates.'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('fox_ears'), findsOneWidget);
    await tester.tap(find.byTooltip('Import / export rules'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export rules'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('rules-data')))
            .controller!
            .text,
        'fox_ears\nsynthetic');
    await tester.tap(find.text('JSON'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export rules'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('rules-data')))
            .controller!
            .text,
        contains('"version": 1'));
    await tester.enterText(find.byKey(const Key('rules-data')), '{bad json}');
    await tester.tap(find.text('Import rules'));
    await flushUi(tester);
    expect(find.text('Some rules are invalid. Nothing was imported.'),
        findsOneWidget);
    await tester.enterText(find.byKey(const Key('rules-data')),
        '{"version":1,"rules":[{"expression":"disabled_tag","isEnabled":false}]}');
    await tester.tap(find.text('Import rules'));
    await flushUi(tester);
    final snapshot = await tester.runAsync(() => app.container
        .read(blacklistManagerControllerProvider.notifier)
        .loadScope(const BlacklistTarget.global()));
    expect(snapshot!.rules.length, 3);
    expect(snapshot.rules.last.isEnabled, isFalse);
  });

  testWidgets(
      'empty installation exposes Global and explains unavailable profile/server scopes in Russian',
      (tester) async {
    await boot(tester, withProfile: false, language: 'ru');
    expect(find.text('Чёрные списки'), findsOneWidget);
    await tester.tap(find.text('Текущий сервер'));
    await tester.pumpAndSettle();
    expect(find.text('Импортируйте профиль для этой области.'), findsOneWidget);
    await tester.tap(find.text('Текущий профиль'));
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsNothing);
    await tester.tap(find.text('Глобальный'));
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });
}

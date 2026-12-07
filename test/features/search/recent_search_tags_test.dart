import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/search/presentation/tag_search_composer.dart';
import 'package:kitsu/features/search/search.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';

void main() {
  group('recent search tag persistence', () {
    late KitsuDatabase db;
    late ProviderContainer container;

    setUp(() {
      db = KitsuDatabase.forTesting(NativeDatabase.memory());
      container = ProviderContainer(overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
      ]);
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    Future<void> seed(String json) async {
      await db.settingsDao.updateSettings(
          AppSettingsCompanion(searchSettingsJson: Value(json)));
    }

    Future<Map<String, dynamic>> persisted() async =>
        jsonDecode((await db.settingsDao.getSettings()).searchSettingsJson)
            as Map<String, dynamic>;

    test('preserves raw tags, recency, unrelated keys, and survives reload',
        () async {
      await seed('{"recentTags":["old_tag"],"mode":"local"}');
      expect(
          await container.read(recentSearchTagsProvider.future), ['old_tag']);
      // Read the latest JSON when saving, including edits made after build.
      await seed('{"recentTags":["old_tag"],"mode":"remote",'
          '"options":{"enabled":true}}');
      final controller = container.read(recentSearchTagsProvider.notifier);
      await controller.recordTags(
          [' cat_ears ', 'rating:general', '-lowres', '', '  ', 'cat_ears']);
      await controller.recordTags(['Cat_Ears', 'rating:general']);
      const expected = [
        'rating:general',
        'Cat_Ears',
        'cat_ears',
        '-lowres',
        'old_tag'
      ];
      expect(container.read(recentSearchTagsProvider).valueOrNull, expected);
      expect(await persisted(), {
        'recentTags': expected,
        'mode': 'remote',
        'options': {'enabled': true},
      });

      final reopened = ProviderContainer(overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
      ]);
      try {
        expect(await reopened.read(recentSearchTagsProvider.future), expected);
      } finally {
        reopened.dispose();
      }
    });

    test('caps history at 20 and serializes edits before initial load finishes',
        () async {
      final controller = container.read(recentSearchTagsProvider.notifier);
      final first = controller
          .recordTags(List.generate(25, (index) => 'synthetic_$index'));
      final second = controller.recordTags(['synthetic_10']);
      final third = controller.removeTag('synthetic_24');
      await Future.wait([first, second, third]);
      final tags = container.read(recentSearchTagsProvider).requireValue;
      expect(tags.length, 19);
      expect(tags.first, 'synthetic_10');
      expect(tags, isNot(contains('synthetic_24')));
      expect(tags, isNot(contains('synthetic_4')));
      expect(tags.toSet().length, tags.length);
      expect((await persisted())['recentTags'], tags);
    });

    test('removes individual tags and clears only recentTags', () async {
      await seed('{"recentTags":["cat_ears","-lowres"],"keep":[1,2]}');
      final controller = container.read(recentSearchTagsProvider.notifier);
      await controller.removeTag('cat_ears');
      expect((await persisted())['recentTags'], ['-lowres']);
      await controller.clearAll();
      expect(container.read(recentSearchTagsProvider).requireValue, isEmpty);
      expect(await persisted(), {
        'recentTags': [],
        'keep': [1, 2]
      });
    });

    test('sanitizes stored history without coercing non-string values',
        () async {
      await seed(jsonEncode({
        'recentTags': [
          null,
          3,
          '  ',
          ' Cat ',
          'Cat',
          '-lowres',
          ...List.generate(25, (index) => 'synthetic_$index'),
        ],
      }));
      final tags = await container.read(recentSearchTagsProvider.future);
      expect(tags.length, 20);
      expect(tags.take(3), ['Cat', '-lowres', 'synthetic_0']);
      await container.read(recentSearchTagsProvider.notifier).recordTags([]);
      expect(container.read(recentSearchTagsProvider).requireValue, tags);
    });

    for (final json in ['{invalid', '[]', '{"recentTags":42}']) {
      test('recovers safely from malformed search settings: $json', () async {
        await seed(json);
        expect(await container.read(recentSearchTagsProvider.future), isEmpty);
        await container
            .read(recentSearchTagsProvider.notifier)
            .recordTags(['rating:general']);
        expect((await persisted())['recentTags'], ['rating:general']);
      });
    }
  });

  test('unavailable database falls back to editable in-memory history',
      () async {
    final container = ProviderContainer(overrides: [
      kitsuDatabaseProvider
          .overrideWith((ref) => throw StateError('unavailable')),
    ]);
    addTearDown(container.dispose);
    expect(await container.read(recentSearchTagsProvider.future), isEmpty);
    final controller = container.read(recentSearchTagsProvider.notifier);
    await controller.recordTags(['Cat', '-lowres']);
    expect(container.read(recentSearchTagsProvider).requireValue,
        ['-lowres', 'Cat']);
    await controller.removeTag('Cat');
    expect(container.read(recentSearchTagsProvider).requireValue, ['-lowres']);
    await controller.clearAll();
    expect(container.read(recentSearchTagsProvider).requireValue, isEmpty);
  });

  for (final withLocalSuggestions in [false, true]) {
    testWidgets(
        'composer records, reuses, deletes and clears recent tags '
        '(local suggestions: $withLocalSuggestions)', (tester) async {
      final db = KitsuDatabase.forTesting(NativeDatabase.memory());
      final container = ProviderContainer(overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
      ]);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
        await tester.runAsync(db.close);
      });
      await tester
          .runAsync(() => container.read(recentSearchTagsProvider.future));
      List<String>? result;
      await _mountComposer(tester, container,
          fetchSuggestions: withLocalSuggestions
              ? (prefix) =>
                  [BooruTagSuggestion(name: '${prefix}synthetic_local')]
              : null,
          onResult: (value) => result = value);

      Future<void> open() async {
        await tester.tap(find.byKey(const Key('open-composer')));
        await tester.pumpAndSettle();
      }

      Future<void> flushHistory() async {
        await tester.pumpAndSettle();
        // A no-op queued behind fire-and-forget UI edits waits for SQLite.
        await tester.runAsync(() =>
            container.read(recentSearchTagsProvider.notifier).recordTags([]));
        await tester.pumpAndSettle();
      }

      await open();
      expect(find.byKey(const Key('recent-tags-wrap')), findsNothing);
      await tester.enterText(find.byKey(const Key('tag-composer-input')),
          'cat_ears rating:general -lowres');
      await tester.runAsync(
          () => tester.testTextInput.receiveAction(TextInputAction.search));
      await flushHistory();
      expect(result, ['cat_ears', 'rating:general', '-lowres']);
      await tester.runAsync(() async {
        final json =
            jsonDecode((await db.settingsDao.getSettings()).searchSettingsJson);
        expect(json['recentTags'], ['-lowres', 'rating:general', 'cat_ears']);
      });

      await open();
      expect(find.byKey(const Key('recent-tags-wrap')), findsOneWidget);
      if (withLocalSuggestions) {
        expect(find.byKey(const Key('tag-suggestion-synthetic_local')),
            findsOneWidget);
      }
      await tester.enterText(
          find.byKey(const Key('tag-composer-input')), 'cat');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('recent-tags-wrap')), findsNothing);
      if (withLocalSuggestions) {
        expect(find.byKey(const Key('tag-suggestion-catsynthetic_local')),
            findsOneWidget);
      }
      await tester.tap(find.byKey(const Key('tag-composer-clear-input')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('recent-tag--lowres')));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byKey(const Key('tag-composer-chips')),
              matching: find.byKey(const ValueKey('tag-chip--lowres'))),
          findsOneWidget);
      final input =
          tester.widget<TextField>(find.byKey(const Key('tag-composer-input')));
      expect(input.focusNode!.hasFocus, isTrue);
      expect(input.controller!.text, isEmpty);

      await tester.runAsync(() => tester.tap(find.descendant(
          of: find.byKey(const ValueKey('recent-tag-cat_ears')),
          matching: find.byIcon(Icons.close_rounded))));
      await flushHistory();
      expect(find.byKey(const ValueKey('recent-tag-cat_ears')), findsNothing);
      await tester.runAsync(() async {
        final json =
            jsonDecode((await db.settingsDao.getSettings()).searchSettingsJson);
        expect(json['recentTags'], ['-lowres', 'rating:general']);
      });
      await tester.runAsync(
          () => tester.tap(find.byKey(const Key('recent-tags-clear'))));
      await flushHistory();
      expect(find.byKey(const Key('recent-tags-wrap')), findsNothing);
      expect(find.byKey(const ValueKey('tag-chip--lowres')), findsOneWidget);
      await tester.runAsync(() async {
        final json =
            jsonDecode((await db.settingsDao.getSettings()).searchSettingsJson);
        expect(json['recentTags'], isEmpty);
      });
      await tester.tap(find.byKey(const Key('tag-composer-back')));
      await tester.pumpAndSettle();
      await open();
      expect(find.byKey(const Key('recent-tags-wrap')), findsNothing);
    });
  }

  testWidgets('composer stays usable without an initialized database',
      (tester) async {
    final container = ProviderContainer(overrides: [
      kitsuDatabaseProvider
          .overrideWith((ref) => throw StateError('unavailable')),
    ]);
    addTearDown(container.dispose);
    List<String>? result;
    await _mountComposer(tester, container,
        onResult: (value) => result = value);
    await tester.tap(find.byKey(const Key('open-composer')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('tag-composer-input')), 'cat_ears -lowres');
    await tester.tap(find.byKey(const Key('tag-composer-search')));
    await tester.pumpAndSettle();
    expect(result, ['cat_ears', '-lowres']);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('open-composer')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('recent-tags-wrap')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Future<void> _mountComposer(
  WidgetTester tester,
  ProviderContainer container, {
  TagSuggestionFetcher? fetchSuggestions,
  required ValueChanged<List<String>?> onResult,
}) async {
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
          builder: (context) => Scaffold(
                body: TextButton(
                  key: const Key('open-composer'),
                  onPressed: () async => onResult(await showTagSearchComposer(
                      context,
                      fetchSuggestions: fetchSuggestions)),
                  child: const Text('Open'),
                ),
              )),
    ),
  ));
}

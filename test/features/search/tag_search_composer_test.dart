import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/features/search/presentation/tag_search_composer.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';

Future<void> openComposer(
  WidgetTester tester, {
  List<String> initialTags = const [],
  required ValueChanged<List<String>?> onResult,
}) async {
  await tester.pumpWidget(ProviderScope(
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            key: const Key('open-composer'),
            onPressed: () async => onResult(await showTagSearchComposer(
              context,
              initialTags: initialTags,
              fetchSuggestions: (_) => const [
                BooruTagSuggestion(name: 'fox_ears'),
                BooruTagSuggestion(name: 'synthetic_artist'),
              ],
            )),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.byKey(const Key('open-composer')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('keyboard search immediately returns existing and typed raw tags',
      (tester) async {
    List<String>? result;
    await openComposer(tester,
        initialTags: ['rating:general', 'lowres'],
        onResult: (tags) => result = tags);
    await tester.enterText(find.byKey(const Key('tag-composer-input')),
        '  -lowres\tcat_ears  --blurry  ');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(result, ['rating:general', '-lowres', 'cat_ears', '-blurry']);
    expect(find.byKey(const Key('tag-composer-input')), findsNothing);
    expect(find.byKey(const Key('open-composer')), findsOneWidget);
  });

  for (final extra in ['', 'order:score -lowres']) {
    testWidgets(
        'suggestions keep composer open; keyboard search submits chips with ${extra.isEmpty ? 'empty' : 'extra'} input',
        (tester) async {
      List<String>? result;
      await openComposer(tester, onResult: (tags) => result = tags);
      for (final tag in ['fox_ears', 'synthetic_artist']) {
        await tester.tap(find.byKey(ValueKey('tag-suggestion-$tag')));
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey('tag-chip-$tag')), findsOneWidget);
        expect(find.byKey(const Key('tag-composer-input')), findsOneWidget);
        expect(result, isNull);
      }

      await tester.enterText(
          find.byKey(const Key('tag-composer-input')), extra);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(result, [
        'fox_ears',
        'synthetic_artist',
        if (extra.isNotEmpty) ...['order:score', '-lowres'],
      ]);
      expect(find.byKey(const Key('tag-composer-input')), findsNothing);
      expect(find.byKey(const Key('open-composer')), findsOneWidget);
    });
  }
}

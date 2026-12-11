import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/security/site_verification_service.dart';
import 'package:kitsu/core/security/site_web_session_store.dart';
import 'package:kitsu/core/security/site_verification_page.dart';
import 'package:kitsu/core/security/site_verification_bottom_sheet.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';
import 'package:mocktail/mocktail.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'verification_webview_test_support.dart';

class _Storage extends Mock implements FlutterSecureStorage {}

class _Context extends Fake implements BuildContext {
  @override
  bool get mounted => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Storage storage;
  late Map<String, String> values;
  late SiteWebSessionStore store;
  const session = SiteWebSession(
      cookie: 'synthetic_clearance=test', userAgent: 'Synthetic browser/1.0');

  setUp(() {
    values = {};
    storage = _Storage();
    when(() => storage.read(key: any(named: 'key')))
        .thenAnswer((call) async => values[call.namedArguments[#key]]);
    when(() =>
            storage.write(key: any(named: 'key'), value: any(named: 'value')))
        .thenAnswer((call) async {
      values[call.namedArguments[#key] as String] =
          call.namedArguments[#value] as String;
    });
    when(() => storage.delete(key: any(named: 'key'))).thenAnswer((call) async {
      values.remove(call.namedArguments[#key]);
    });
    when(() => storage.readAll()).thenAnswer((_) async => Map.of(values));
    store = SiteWebSessionStore(storage: storage);
  });

  test('normalizes exact hosts and securely reads, writes and deletes sessions',
      () async {
    await store.saveSession('  BOORU.Example.Test. ', session);
    const key = '${SiteWebSessionStore.keyPrefix}booru.example.test';
    expect(jsonDecode(values[key]!), {
      'cookie': session.cookie,
      'userAgent': session.userAgent,
    });
    final read = (await store.readSession('booru.example.test'))!;
    expect(read.cookie, session.cookie);
    expect(read.userAgent, session.userAgent);
    expect(await store.readSession('other.example.test'), isNull);
    await store.deleteSession('BOORU.EXAMPLE.TEST');
    expect(values, isEmpty);
    expect(session.toString(), isNot(contains(session.cookie)));
  });

  test('rejects URLs, ports, credentials and malformed hosts', () {
    for (final host in [
      '',
      'https://booru.test',
      'booru.test/path',
      'user@booru.test',
      'booru.test:443',
      'booru..test',
      'booru.test?x=1'
    ]) {
      expect(
          () => SiteWebSessionStore.normalizeHost(host), throwsArgumentError);
    }
  });

  test('clearAll only deletes web sessions', () async {
    values['profile_credential'] = 'synthetic';
    await store.saveSession('a.example.test', session);
    await store.saveSession('b.example.test', session);
    await store.clearAll();
    expect(values, {'profile_credential': 'synthetic'});
  });

  test('empty cookie with nonempty UA survives secure storage round trip',
      () async {
    const uaOnly =
        SiteWebSession(cookie: '', userAgent: 'Synthetic WebView/42');
    await store.saveSession('booru.example.test', uaOnly);
    final loaded = (await store.readSession('booru.example.test'))!;
    expect(loaded.cookie, isEmpty);
    expect(loaded.userAgent, uaOnly.userAgent);
    await expectLater(
        store.saveSession('booru.example.test',
            const SiteWebSession(cookie: '', userAgent: ' ')),
        throwsArgumentError);
  });

  test('malformed data and header injection never become usable sessions',
      () async {
    const key = '${SiteWebSessionStore.keyPrefix}a.example.test';
    for (final value in [
      'broken',
      '[]',
      '{}',
      '{"cookie":"x=y\\r\\nInjected: true","userAgent":"test"}'
    ]) {
      values[key] = value;
      expect(await store.readSession('a.example.test'), isNull);
    }
    await expectLater(
        store.saveSession('a.example.test',
            const SiteWebSession(cookie: 'x=y', userAgent: 'bad\nagent')),
        throwsArgumentError);
  });

  test('storage exceptions do not expose platform payloads', () async {
    when(() => storage.read(key: any(named: 'key')))
        .thenThrow(StateError('synthetic private payload'));
    await expectLater(
        store.readSession('a.example.test'),
        throwsA(isA<StateError>().having((e) => e.toString(), 'safe message',
            isNot(contains('synthetic private payload')))));
  });

  const channel = MethodChannel('synthetic/site_verification');
  Future<SiteVerificationResult?> verify(
          SiteVerificationService service, String url,
          {String host = 'booru.example.test'}) =>
      service.verifySite(_Context(), url, expectedHost: host);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('OS WebView UA is fetched once and cached in memory', () async {
    var calls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'getDefaultUserAgent');
      calls++;
      return 'Synthetic OS WebView/42';
    });
    final service = SiteVerificationService(store, channel: channel);
    expect(
        await Future.wait(
            [service.getDefaultUserAgent(), service.getDefaultUserAgent()]),
        ['Synthetic OS WebView/42', 'Synthetic OS WebView/42']);
    expect(await service.getDefaultUserAgent(), 'Synthetic OS WebView/42');
    expect(calls, 1);
    expect(values, isEmpty);
  });

  test('presenter returns every public category and rating without a WebView',
      () async {
    final categories = {
      for (var i = 0; i < 160; i++) 'tag_$i': 'general',
      'synthetic_meta': 'metadata',
      'unknown': 'unsupported'
    };
    final metadata = SiteVerificationPage.decode(jsonEncode({
      'url': 'https://booru.example.test/index.php?page=post&s=view&id=42',
      'sidebar': true,
      'isChallenge': false,
      'pageTagCategories': categories,
      'pageRating': 'explicit',
    }))!
        .metadata;
    final result = (await verify(
        SiteVerificationService(store,
            channel: channel,
            presenter: (context,
                    {required targetUrl,
                    required expectedHost,
                    required store,
                    required channel}) async =>
                SiteVerificationOutcome(
                    verified: true,
                    pageTagCategories: metadata.pageTagCategories,
                    pageRating: metadata.pageRating)),
        'https://booru.example.test/index.php?page=post&s=view&id=42'))!;
    expect(result.pageTagCategories, hasLength(161));
    expect(result.pageRating?.name, 'explicit');
    expect(values, isEmpty); // Presenter outcomes contain public metadata only.
  });

  test(
      'verification validates before presenting and returns only verified results',
      () async {
    final calls = <MethodCall>[];
    var verified = false;
    var presentations = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    final service = SiteVerificationService(store, channel: channel, presenter:
        (context,
            {required targetUrl,
            required expectedHost,
            required store,
            required channel}) async {
      presentations++;
      return SiteVerificationOutcome(verified: verified);
    });
    for (final url in [
      'http://booru.example.test/index.php',
      'https://foreign.test/index.php',
      'https://user@booru.example.test/',
      'https://booru.example.test:8443/'
    ]) {
      await expectLater(verify(service, url), throwsArgumentError);
    }
    expect(calls, isEmpty);
    expect(presentations, 0);
    const url = 'https://booru.example.test/index.php?page=post&s=view&id=42';
    expect(await verify(service, url), isNull);
    expect(values, isEmpty);
    verified = true;
    expect(await verify(service, url), isA<SiteVerificationResult>());
    expect(presentations, 2);
    await store.saveSession('booru.example.test', session);
    await service.clearWebCookies();
    expect(values, isEmpty);
    expect(calls.last.method, 'clearWebCookies');
  });

  group('embedded verification sheet', () {
    const target =
        'https://booru.example.test/index.php?page=post&s=view&id=42';
    late VerificationWebViewPlatform platform;
    SiteVerificationOutcome? outcome;
    late List<MethodCall> nativeCalls;
    String cookie = 'synthetic_clearance=verified';

    setUp(() {
      platform = VerificationWebViewPlatform();
      WebViewPlatform.instance = platform;
      outcome = null;
      cookie = 'synthetic_clearance=verified';
      nativeCalls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        nativeCalls.add(call);
        platform.events.add('native:${call.method}');
        return switch (call.method) {
          'getCookies' => cookie,
          'getDefaultUserAgent' => 'Synthetic OS fallback/42',
          _ => null,
        };
      });
    });

    Future<void> frames(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> open(WidgetTester tester, {String language = 'en'}) async {
      await tester.pumpWidget(MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      outcome = await SiteVerificationBottomSheet.show(context,
                          targetUrl: target,
                          expectedHost: 'booru.example.test',
                          store: store,
                          channel: channel);
                    },
                    child: const Text('Open')))),
      ));
      await tester.tap(find.text('Open'));
      await frames(tester);
    }

    testWidgets('Material sheet localizes actions and guards main frames only',
        (tester) async {
      await open(tester, language: 'ru');
      final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
      expect(sheet.enableDrag, isFalse);
      expect((sheet.shape! as RoundedRectangleBorder).borderRadius,
          const BorderRadius.vertical(top: Radius.circular(24)));
      expect(find.text('Готово'), findsOneWidget);
      expect(find.text('Отмена'), findsOneWidget);
      expect(platform.widgetParams!.gestureRecognizers.single.type,
          VerticalDragGestureRecognizer);
      for (final url in [
        target,
        'https://www.booru.example.test/',
        'https://sub.booru.example.test/',
        'https://challenges.cloudflare.com/'
      ]) {
        expect(
            await platform.navigation
                .request!(NavigationRequest(url: url, isMainFrame: true)),
            NavigationDecision.navigate);
      }
      for (final url in [
        'http://booru.example.test/',
        'https://foreign.test/',
        'https://booru.example.test.evil.test/',
        'https://user@booru.example.test/',
        'https://booru.example.test:8443/',
        'file:///test',
        'intent://test'
      ]) {
        expect(
            await platform.navigation
                .request!(NavigationRequest(url: url, isMainFrame: true)),
            NavigationDecision.prevent);
      }
      expect(
          await platform.navigation.request!(const NavigationRequest(
              url: 'https://cdn.foreign.test/image.jpg', isMainFrame: false)),
          NavigationDecision.navigate);
      expect(platform.events.indexOf('native:clearWebCookies'),
          lessThan(platform.events.indexOf('load:$target')));
      await tester.tap(find.text('Отмена'));
      await frames(tester);
      await frames(tester);
      expect(outcome?.verified, isFalse);
      expect(values, isEmpty);
      expect(nativeCalls.where((c) => c.method == 'clearWebCookies'),
          hasLength(2));
    });

    for (final hang in [false, true]) {
      testWidgets(
          'Done closes after root redirect even with ${hang ? "hung" : "challenge"} DOM',
          (tester) async {
        await open(tester);
        platform.controller.url = 'https://booru.example.test/';
        if (hang) {
          platform.controller.inspect = () => Completer<Object>().future;
        }
        await tester.tap(find.text('Done'));
        if (hang) await tester.pump(const Duration(milliseconds: 1600));
        await frames(tester);
        await frames(tester);
        expect(find.byType(SiteVerificationBottomSheet), findsNothing);
        expect(outcome?.verified, isTrue);
        expect(outcome!.pageTagCategories, isEmpty);
        final saved = (await store.readSession('booru.example.test'))!;
        expect(saved.cookie, cookie);
        expect(saved.userAgent, 'Synthetic exact WebView/42');
        final raw = jsonDecode(values.values.single) as Map;
        expect(raw.keys, unorderedEquals(['cookie', 'userAgent']));
        final urls = (nativeCalls
            .singleWhere((c) => c.method == 'getCookies')
            .arguments as Map)['urls'];
        expect(urls, unorderedEquals(['https://booru.example.test/', target]));
        expect(platform.events.indexOf('load:about:blank'),
            lessThan(platform.events.lastIndexOf('native:clearWebCookies')));
      });
    }

    for (final onFinish in [false, true]) {
      testWidgets(
          'auto-close via ${onFinish ? "page finish" : "timer"} returns all 160 tags and rating',
          (tester) async {
        await open(tester);
        platform.controller.page = {
          'sidebar': true,
          'isChallenge': false,
          'pageTagCategories': {
            for (var i = 0; i < 160; i++) 'tag_$i': 'general'
          },
          'pageRating': 'explicit',
        };
        // Loading never reaches 100: ads/images must not delay completion.
        platform.navigation.progress?.call(45);
        if (onFinish) {
          platform.navigation.finished?.call(target);
        } else {
          await tester.pump(const Duration(milliseconds: 700));
        }
        await frames(tester);
        await frames(tester);
        expect(outcome?.verified, isTrue);
        expect(outcome!.pageTagCategories, hasLength(160));
        expect(outcome!.pageRating?.name, 'explicit');
        expect(values, hasLength(1));
      });
    }

    testWidgets(
        'Done uses OS UA fallback and does not export challenge-host cookies',
        (tester) async {
      await open(tester);
      platform.controller.url = 'https://challenges.cloudflare.com/';
      platform.controller.userAgent = null;
      cookie = '';
      await tester.tap(find.text('Done'));
      await frames(tester);
      await frames(tester);
      expect(outcome?.verified, isTrue);
      final saved = (await store.readSession('booru.example.test'))!;
      expect(saved.cookie, isEmpty);
      expect(saved.userAgent, 'Synthetic OS fallback/42');
      final urls = (nativeCalls
          .singleWhere((c) => c.method == 'getCookies')
          .arguments as Map)['urls'] as List;
      expect(urls, everyElement(startsWith('https://booru.example.test/')));
    });

    testWidgets('Reload uses original target; back scrubs and cancels',
        (tester) async {
      await open(tester);
      platform.controller.url = 'https://booru.example.test/';
      await tester.tap(find.text('Reload'));
      await frames(tester);
      expect(platform.controller.loads, [target, target]);
      await tester.binding.handlePopRoute();
      await frames(tester);
      await frames(tester);
      expect(outcome?.verified, isFalse);
      expect(values, isEmpty);
      expect(nativeCalls.any((c) => c.method == 'getCookies'), isFalse);
      expect(nativeCalls.where((c) => c.method == 'clearWebCookies'),
          hasLength(2));
    });

    testWidgets(
        'Done completes while an older auto inspection is still pending',
        (tester) async {
      await open(tester);
      final oldProbe = Completer<Object>();
      platform.controller.inspect = () => oldProbe.future;
      await tester.pump(const Duration(milliseconds: 700));
      platform.controller.inspect = () async => '{}';
      await tester.tap(find.text('Done'));
      await frames(tester);
      await frames(tester);
      expect(outcome?.verified, isTrue);
      oldProbe.complete(
          jsonEncode({'url': target, 'sidebar': true, 'isChallenge': false}));
      await tester.pump();
      expect(nativeCalls.where((c) => c.method == 'getCookies'), hasLength(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('stale auto inspection is ignored after navigation',
        (tester) async {
      await open(tester);
      final probe = Completer<Object>();
      platform.controller.inspect = () => probe.future;
      await tester.pump(const Duration(milliseconds: 700));
      platform.navigation.started?.call('https://booru.example.test/');
      probe.complete(
          jsonEncode({'url': target, 'sidebar': true, 'isChallenge': false}));
      await tester.pump();
      expect(outcome, isNull);
      expect(nativeCalls.any((c) => c.method == 'getCookies'), isFalse);
      await tester.tap(find.byTooltip('Close'));
      await frames(tester);
      await frames(tester);
      expect(outcome?.verified, isFalse);
    });

    testWidgets(
        'root sidebar auto-closes without assigning list metadata to post',
        (tester) async {
      await open(tester);
      platform.controller.url = 'https://booru.example.test/';
      platform.controller.page = {
        'sidebar': true,
        'isChallenge': false,
        'pageTagCategories': {'other_post_tag': 'artist'},
        'pageRating': 'explicit'
      };
      platform.navigation.finished?.call(platform.controller.url!);
      await frames(tester);
      await frames(tester);
      expect(outcome?.verified, isTrue);
      expect(outcome!.pageTagCategories, isEmpty);
      expect(outcome!.pageRating, isNull);
    });

    testWidgets(
        'storage failure shows localized error and keeps actions usable',
        (tester) async {
      await open(tester);
      when(() =>
              storage.write(key: any(named: 'key'), value: any(named: 'value')))
          .thenThrow(StateError('synthetic sensitive payload'));
      await tester.tap(find.text('Done'));
      await frames(tester);
      expect(outcome, isNull);
      expect(find.textContaining('Could not complete verification'),
          findsOneWidget);
      expect(find.textContaining('sensitive payload'), findsNothing);
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNotNull);
      await tester.tap(find.text('Cancel'));
      await frames(tester);
      await frames(tester);
      expect(outcome?.verified, isFalse);
    });
  });
}

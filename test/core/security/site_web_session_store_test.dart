import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/security/site_verification_service.dart';
import 'package:kitsu/core/security/site_web_session_store.dart';
import 'package:mocktail/mocktail.dart';

class _Storage extends Mock implements FlutterSecureStorage {}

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
  Future<bool> verify(SiteVerificationService service, String url,
          {String host = 'booru.example.test'}) =>
      service.verifySite(url,
          expectedHost: host,
          reloadLabel: 'Reload',
          doneLabel: 'Done',
          closeLabel: 'Cancel');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
      'verification validates before opening and persists only verified results',
      () async {
    final calls = <MethodCall>[];
    var verified = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return {
        'verified': verified,
        'cookie': session.cookie,
        'userAgent': session.userAgent
      };
    });
    final service = SiteVerificationService(store, channel: channel);
    for (final url in [
      'http://booru.example.test/index.php',
      'https://foreign.test/index.php',
      'https://user@booru.example.test/',
      'https://booru.example.test:8443/'
    ]) {
      await expectLater(verify(service, url), throwsArgumentError);
    }
    expect(calls, isEmpty);
    const url = 'https://booru.example.test/index.php?page=post&s=view&id=42';
    expect(await verify(service, url), isFalse);
    expect(values, isEmpty);
    verified = true;
    expect(await verify(service, url), isTrue);
    expect((await store.readSession('booru.example.test'))!.cookie,
        session.cookie);
    await service.clearWebCookies();
    expect(values, isEmpty);
    expect(calls.last.method, 'clearWebCookies');
  });
}

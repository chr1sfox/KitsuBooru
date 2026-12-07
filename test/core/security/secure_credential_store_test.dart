import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/security/security.dart';

void main() {
  group('Domain enums', () {
    test('BooruApiType maps all verified Boorusama 4.6.3 IDs', () {
      expect(BooruApiType.fromBoorusamaId(20), BooruApiType.danbooru);
      expect(BooruApiType.fromBoorusamaId(21), BooruApiType.gelbooru);
      expect(BooruApiType.fromBoorusamaId(23), BooruApiType.gelbooruV2);
      expect(BooruApiType.fromBoorusamaId(24), BooruApiType.moebooru);
      expect(BooruApiType.fromBoorusamaId(25), BooruApiType.e621);
      expect(BooruApiType.fromBoorusamaId(26), BooruApiType.zerochan);
      expect(BooruApiType.fromBoorusamaId(27), BooruApiType.sankaku);
      expect(BooruApiType.fromBoorusamaId(29), BooruApiType.shimmie2);
      expect(BooruApiType.fromBoorusamaId(999), BooruApiType.unknown);
      expect(BooruApiType.fromBoorusamaId(null), BooruApiType.unknown);
    });

    test('storageKey round-trips for BooruApiType, AuthType, BlacklistScope',
        () {
      for (final value in BooruApiType.values) {
        expect(BooruApiType.fromStorageKey(value.storageKey), value);
      }
      expect(BooruApiType.fromStorageKey('nonexistent'), BooruApiType.unknown);

      for (final value in AuthType.values) {
        expect(AuthType.fromStorageKey(value.storageKey), value);
      }
      expect(AuthType.fromStorageKey('nonexistent'), AuthType.anonymous);

      for (final value in BlacklistScope.values) {
        expect(BlacklistScope.fromStorageKey(value.storageKey), value);
      }
      expect(
        () => BlacklistScope.fromStorageKey('invalid_scope'),
        throwsArgumentError,
      );
    });
  });

  group('ProfileCredentials', () {
    const sample = ProfileCredentials(
      login: 'synthetic_user_01',
      apiKey: 'SYNTHETIC_API_KEY_998877',
      passHash: 'SYNTHETIC_PASS_HASH_554433',
      password: 'SYNTHETIC_PASSWORD_112233',
      cookie: 'session=SYNTHETIC_COOKIE_TOKEN',
      oauthAccessToken: 'SYNTHETIC_ACCESS_TOKEN_AAA',
      oauthRefreshToken: 'SYNTHETIC_REFRESH_TOKEN_BBB',
      proxyUsername: 'synthetic_proxy_user',
      proxyPassword: 'SYNTHETIC_PROXY_PASSWORD_CCC',
    );

    test('toJson and fromJson round-trip preserves all fields', () {
      final json = sample.toJson();
      final decoded = ProfileCredentials.fromJson(json);

      expect(decoded, equals(sample));
      expect(decoded.hashCode, equals(sample.hashCode));
      expect(decoded.isEmpty, isFalse);
      expect(decoded.isNotEmpty, isTrue);
    });

    test('empty and blank fields are treated as empty', () {
      const empty = ProfileCredentials();
      const blanks = ProfileCredentials(
        login: '',
        apiKey: '',
        password: '',
      );

      expect(empty.isEmpty, isTrue);
      expect(blanks.isEmpty, isTrue);
      expect(empty.toJson(), isEmpty);
      expect(blanks.toJson(), isEmpty);
      expect(empty.toString(), equals('ProfileCredentials(empty)'));
    });

    test('toString redacts every credential value and never leaks secrets', () {
      final rendered = sample.toString();

      expect(rendered, contains('<redacted>'));
      expect(rendered, isNot(contains('synthetic_user_01')));
      expect(rendered, isNot(contains('SYNTHETIC_API_KEY_998877')));
      expect(rendered, isNot(contains('SYNTHETIC_PASS_HASH_554433')));
      expect(rendered, isNot(contains('SYNTHETIC_PASSWORD_112233')));
      expect(rendered, isNot(contains('SYNTHETIC_COOKIE_TOKEN')));
      expect(rendered, isNot(contains('SYNTHETIC_ACCESS_TOKEN_AAA')));
      expect(rendered, isNot(contains('SYNTHETIC_REFRESH_TOKEN_BBB')));
      expect(rendered, isNot(contains('synthetic_proxy_user')));
      expect(rendered, isNot(contains('SYNTHETIC_PROXY_PASSWORD_CCC')));
    });
  });

  group('InMemorySecureCredentialStore', () {
    late InMemorySecureCredentialStore store;

    setUp(() {
      store = InMemorySecureCredentialStore();
    });

    test('buildKey produces deterministic keys and rejects empty input', () {
      expect(
        store.buildKey('profile-uuid-123'),
        equals('kitsu.profile.profile-uuid-123.creds'),
      );
      expect(() => store.buildKey(''), throwsArgumentError);
      expect(() => store.buildKey('   '), throwsArgumentError);
    });

    test('write, read, overwrite with empty, delete, and deleteAll', () async {
      final key1 = store.buildKey('uuid-1');
      final key2 = store.buildKey('uuid-2');
      const creds1 = ProfileCredentials(
        login: 'user_a',
        apiKey: 'SYNTH_KEY_A',
      );
      const creds2 = ProfileCredentials(
        passHash: 'SYNTH_HASH_B',
        proxyPassword: 'SYNTH_PROXY_PW_B',
      );

      await store.writeCredentials(key1, creds1);
      await store.writeCredentials(key2, creds2);

      expect(await store.readCredentials(key1), equals(creds1));
      expect(await store.readCredentials(key2), equals(creds2));
      expect(store.length, equals(2));

      // Writing empty credentials removes the entry.
      await store.writeCredentials(key1, const ProfileCredentials());
      expect(await store.readCredentials(key1), isNull);
      expect(store.containsKey(key1), isFalse);

      // Re-write and deleteAll.
      await store.writeCredentials(key1, creds1);
      await store.deleteAll([key1, key2, key1]);
      expect(store.isEmpty, isTrue);
      expect(await store.readCredentials(key1), isNull);
      expect(await store.readCredentials(key2), isNull);
    });

    test('supports simulated failure on key and call number for rollback tests',
        () async {
      final key1 = store.buildKey('uuid-1');
      final key2 = store.buildKey('uuid-2');
      const creds = ProfileCredentials(apiKey: 'SYNTH_KEY');

      store.failOnWriteKey = key2;
      await store.writeCredentials(key1, creds);
      await expectLater(
        () => store.writeCredentials(key2, creds),
        throwsA(isA<SecureCredentialStoreException>()),
      );
      expect(store.containsKey(key1), isTrue);
      expect(store.containsKey(key2), isFalse);

      store.resetFailureSimulation();
      store.clear();

      // Fail on the 2nd write call.
      store.failOnWriteCallNumber = 2;
      await store.writeCredentials(key1, creds);
      await expectLater(
        () => store.writeCredentials(key2, creds),
        throwsA(isA<SecureCredentialStoreException>()),
      );
      expect(store.writeCallCount, equals(2));
    });
  });

  group('FlutterSecureCredentialStore (mock platform)', () {
    setUp(() {
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
    });

    test('writes, reads, and deletes credentials without leaking secrets',
        () async {
      final store = FlutterSecureCredentialStore();
      final key = store.buildKey('platform-uuid-1');
      const creds = ProfileCredentials(
        login: 'mock_user',
        apiKey: 'SYNTHETIC_PLATFORM_API_KEY',
      );

      await store.writeCredentials(key, creds);
      expect(await store.readCredentials(key), equals(creds));

      await store.deleteAll([key]);
      expect(await store.readCredentials(key), isNull);
    });

    test('malformed stored JSON throws safe exception without leaking payload',
        () async {
      const secretPayload = 'NOT_JSON_SYNTHETIC_SECRET_VALUE_999';
      FlutterSecureStorage.setMockInitialValues(<String, String>{
        'kitsu.profile.bad.creds': secretPayload,
      });

      final store = FlutterSecureCredentialStore();
      try {
        await store.readCredentials('kitsu.profile.bad.creds');
        fail('Expected SecureCredentialStoreException');
      } on SecureCredentialStoreException catch (e) {
        expect(e.toString(), isNot(contains(secretPayload)));
      }
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/network/network.dart';

void main() {
  group('SafeLogSanitizer', () {
    test('redacts sensitive headers case-insensitively and preserves safe ones',
        () {
      final sanitized = SafeLogSanitizer.sanitizeHeaders(<String, dynamic>{
        'Authorization': 'Basic dXNlcjpzZWNyZXQ=',
        'Cookie': 'session_id=topsecret; pass_hash=abcd',
        'Set-Cookie': 'session_id=newsecret; HttpOnly',
        'X-Api-Key': 'my-synthetic-api-key',
        'Proxy-Authorization': 'Basic cHJveHk6cGFzcw==',
        'User-Agent': 'Kitsu/0.1 (Android)',
        'Accept': 'application/json',
      });

      expect(sanitized['Authorization'], SafeLogSanitizer.redactedValue);
      expect(sanitized['Cookie'], SafeLogSanitizer.redactedValue);
      expect(sanitized['Set-Cookie'], SafeLogSanitizer.redactedValue);
      expect(sanitized['X-Api-Key'], SafeLogSanitizer.redactedValue);
      expect(sanitized['Proxy-Authorization'], SafeLogSanitizer.redactedValue);
      expect(sanitized['User-Agent'], 'Kitsu/0.1 (Android)');
      expect(sanitized['Accept'], 'application/json');

      final serialized = sanitized.toString();
      expect(serialized, isNot(contains('dXNlcjpzZWNyZXQ=')));
      expect(serialized, isNot(contains('topsecret')));
      expect(serialized, isNot(contains('my-synthetic-api-key')));
      expect(serialized, isNot(contains('cHJveHk6cGFzcw==')));
    });

    test('redacts all sensitive query parameters in URI and strips userInfo',
        () {
      final uri = Uri.parse(
        'https://synthetic-user:synthetic-pass@gelbooru.example.com/index.php'
        '?page=dapi&s=post&q=index'
        '&api_key=secret_key_123'
        '&user_id=99999'
        '&password_hash=hash_xyz'
        '&pass_hash=ph_xyz'
        '&password=raw_password'
        '&login=secret_login'
        '&token=tok_abc'
        '&access_token=acc_def'
        '&tags=fox_girl',
      );

      final sanitized = SafeLogSanitizer.sanitizeUri(uri);
      final text = sanitized.toString();

      expect(sanitized.userInfo, isEmpty);
      expect(sanitized.queryParameters['page'], 'dapi');
      expect(sanitized.queryParameters['tags'], 'fox_girl');
      expect(
        sanitized.queryParameters['api_key'],
        SafeLogSanitizer.redactedValue,
      );
      expect(
        sanitized.queryParameters['user_id'],
        SafeLogSanitizer.redactedValue,
      );
      expect(
        sanitized.queryParameters['password_hash'],
        SafeLogSanitizer.redactedValue,
      );
      expect(
        sanitized.queryParameters['pass_hash'],
        SafeLogSanitizer.redactedValue,
      );
      expect(
        sanitized.queryParameters['password'],
        SafeLogSanitizer.redactedValue,
      );
      expect(
        sanitized.queryParameters['login'],
        SafeLogSanitizer.redactedValue,
      );
      expect(
        sanitized.queryParameters['token'],
        SafeLogSanitizer.redactedValue,
      );
      expect(
        sanitized.queryParameters['access_token'],
        SafeLogSanitizer.redactedValue,
      );

      for (final secret in const <String>[
        'synthetic-user',
        'synthetic-pass',
        'secret_key_123',
        '99999',
        'hash_xyz',
        'ph_xyz',
        'raw_password',
        'secret_login',
        'tok_abc',
        'acc_def',
      ]) {
        expect(text, isNot(contains(secret)));
      }
    });

    test('sanitizeQueryParameters redacts map values cleanly', () {
      final sanitized = SafeLogSanitizer.sanitizeQueryParameters(
        <String, dynamic>{
          'api_key': 'secret1',
          'PASS_HASH': 'secret2',
          'limit': 40,
          'tags': 'landscape',
        },
      );

      expect(sanitized['api_key'], SafeLogSanitizer.redactedValue);
      expect(sanitized['PASS_HASH'], SafeLogSanitizer.redactedValue);
      expect(sanitized['limit'], 40);
      expect(sanitized['tags'], 'landscape');
    });

    test('sanitizeUrlString handles invalid URLs without echoing raw input',
        () {
      expect(
        SafeLogSanitizer.sanitizeUrlString('http://[::1:secret_token_leaked'),
        '<invalid-url>',
      );
    });

    test('safeHost returns canonical lowercase hostname only', () {
      expect(
        SafeLogSanitizer.safeHost(
          Uri.parse('https://user:pass@DANBOORU.DONMAI.US:443/posts?api_key=1'),
        ),
        'danbooru.donmai.us',
      );
      expect(SafeLogSanitizer.safeHost(null), '');
    });
  });
}

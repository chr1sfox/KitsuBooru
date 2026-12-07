import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/features/blacklist/blacklist.dart';
import 'package:kitsu/features/blacklist/utils/blacklist_transfer_utils.dart';

void main() {
  test('Boorusama JSON and Kitsu files preserve expressions and flags', () {
    final result = parseBlacklistTransfer(
        '{"blacklisted_tags":[{"name":"fox ears","isActive":false},{"name":"rating:g","isActive":true}]}',
        json: true);
    expect(result.issues, isEmpty);
    expect(result.rules.map((r) => r.expression), ['fox ears', 'rating:g']);
    expect(result.rules.map((r) => r.isEnabled), [false, true]);
    final split = parseBlacklistTransfer(
        '[{"name":"fox ears","isActive":false}]',
        json: true,
        split: true);
    expect(split.rules.map((r) => r.expression), ['fox', 'ears']);
    expect(split.rules.every((r) => !r.isEnabled), isTrue);
    expect(
        parseBlacklistTransfer('fox ears\nscore:>1', json: false, split: true)
            .rules
            .map((r) => r.expression),
        ['fox', 'ears', 'score:>1']);
    expect(
        parseBlacklistTransfer(
                '{"version":1,"rules":[{"expression":"fox ears","isEnabled":false}]}',
                json: true)
            .rules
            .single
            .isEnabled,
        isFalse);
  });
  const service = BlacklistImportExport();
  const rules = [
    BlacklistTransferRule('tag_a -tag_b'),
    BlacklistTransferRule('rating:e', isEnabled: false),
    BlacklistTransferRule('score:<0')
  ];

  test('JSON round trip preserves expressions and enabled flags', () {
    final result = service.importJson(service.exportJson(rules));
    expect(result.issues, isEmpty);
    expect(
        result.rules.map((r) => r.expression), rules.map((r) => r.expression));
    expect(result.rules.map((r) => r.isEnabled), [true, false, true]);
  });

  test('plain text round trip preserves one AND rule per line', () {
    final result = service.importPlainText(service.exportPlainText(rules));
    expect(result.issues, isEmpty);
    expect(
        result.rules.map((r) => r.expression), rules.map((r) => r.expression));
    expect(result.rules.every((r) => r.isEnabled), isTrue);
  });

  test('deduplication normalizes whitespace and case; first enabled flag wins',
      () {
    final result = service.importJson(
        '[{"expression":" TAG_A  tag_b ","isEnabled":false},"tag_a tag_b","TAG_A\\ttag_b"]');
    expect(result.rules, hasLength(1));
    expect(result.rules.single.isEnabled, isFalse);
    expect(result.duplicateCount, 2);
    expect(result.issues, isEmpty);
    expect(
        service.importPlainText('tag_a\r\nTAG_A\r\n\r\ntag_b\n').duplicateCount,
        1);
  });

  test('invalid lines retain exact line indexes and parse diagnostics', () {
    final result =
        service.importPlainText('\nvalid_tag\nscore:bad\n\norder:score\n');
    expect(result.rules.single.expression, 'valid_tag');
    expect(result.issues.map((e) => e.recordIndex), [2, 4]);
    expect(result.issues.first.parseError?.code,
        BlacklistParseErrorCode.invalidNumber);
  });

  test('malformed JSON, wrong shape and version have structured errors', () {
    expect(service.importJson('{').issues.single.code,
        BlacklistImportErrorCode.invalidJson);
    for (final json in ['null', 'true', '42', '{}', '{"rules":{}}']) {
      expect(service.importJson(json).issues.single.code,
          BlacklistImportErrorCode.invalidDocument);
    }
    expect(service.importJson('{"version":2,"rules":[]}').issues.single.code,
        BlacklistImportErrorCode.unsupportedVersion);
  });

  test('malformed records do not discard valid siblings', () {
    final result = service.importJson(
        '[null,42,{}, {"expression":"tag_a","isEnabled":"false"}, "tag_b", "rating:bad", ""]');
    expect(result.rules.single.expression, 'tag_b');
    expect(result.issues, hasLength(6));
    expect(
        result.issues
            .take(4)
            .every((e) => e.code == BlacklistImportErrorCode.invalidRecord),
        isTrue);
  });

  test('export validates and deduplicates', () {
    expect(
        service.exportPlainText([
          const BlacklistTransferRule('TAG_A'),
          const BlacklistTransferRule('tag_a')
        ]),
        'tag_a');
    expect(() => service.exportJson([const BlacklistTransferRule('score:bad')]),
        throwsA(isA<BlacklistImportIssue>()));
  });

  test('empty imports and exports remain clean', () {
    expect(service.importPlainText(' \r\n\n').rules, isEmpty);
    expect(service.importJson(service.exportJson([])).issues, isEmpty);
    expect(service.exportPlainText([]), '');
  });
}

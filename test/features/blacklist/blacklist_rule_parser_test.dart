import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru_models.dart';
import 'package:kitsu/features/blacklist/blacklist.dart';

void main() {
  const parser = BlacklistRuleParser();
  const evaluator = BlacklistEvaluator();
  bool matches(String rule, BooruPost post) =>
      evaluator.matches(parser.parse(rule), post);
  const post = BooruPost(postId: 'synthetic', tags: ['Tag_A', 'tag_b']);

  test('Boorusama whitespace AND combinations and case-insensitive tags', () {
    expect(matches('  TAG_A\t tag_b  -tag_c ', post), isTrue);
    expect(parser.parse(' TAG_A\t TAG_B ').expression, 'tag_a tag_b');
    expect(matches('tag_a tag_c', post), isFalse);
    expect(matches('tag_a -TAG_B', post), isFalse);
    expect(matches('-tag_c', post), isTrue);
    expect(matches('tag', post), isFalse);
  });

  for (final entry in {
    'g': PostRating.general,
    'general': PostRating.general,
    'safe': PostRating.general,
    's': PostRating.sensitive,
    'sensitive': PostRating.sensitive,
    'q': PostRating.questionable,
    'questionable': PostRating.questionable,
    'e': PostRating.explicit,
    'explicit': PostRating.explicit,
  }.entries) {
    test('rating ${entry.key} and negation use normalized rating', () {
      final rated = post.copyWith(rating: entry.value);
      expect(matches('rating:${entry.key}', rated), isTrue);
      expect(matches('-rating:${entry.key}', rated), isFalse);
      expect(matches('rating:${entry.key}', post), isFalse);
      expect(matches('-rating:${entry.key}', post), isTrue);
    });
  }

  for (final entry in <String, List<int>>{
    'score:<0': [-1, 0],
    'score:<=10': [10, 11],
    'score:>100': [101, 100],
    'score:>=50': [50, 49],
    'score:10..50': [10, 9],
    'score:0': [0, 1],
    'score:-10..-1': [-5, 0],
    'score:=-5': [-5, -4],
    'width:<100': [99, 100],
    'width:>100': [101, 100],
    'height:<100': [99, 100],
    'height:>100': [101, 100],
    'width:<=100': [100, 101],
    'height:>=100': [100, 99],
  }.entries) {
    test('${entry.key} boundary and negation', () {
      BooruPost withNumber(int n) =>
          post.copyWith(score: n, width: n.toDouble(), height: n.toDouble());
      expect(matches(entry.key, withNumber(entry.value[0])), isTrue);
      expect(matches(entry.key, withNumber(entry.value[1])), isFalse);
      expect(matches('-${entry.key}', withNumber(entry.value[0])), isFalse);
      expect(matches('-${entry.key}', withNumber(entry.value[1])), isTrue);
    });
  }

  test('ranges include both endpoints', () {
    for (final score in [10, 25, 50]) {
      expect(matches('score:10..50', post.copyWith(score: score)), isTrue);
    }
    expect(matches('score:10..50', post.copyWith(score: 51)), isFalse);
    expect(matches('height:10..50', post.copyWith(height: 50)), isTrue);
  });

  test('missing and nonfinite numeric metadata is not zero', () {
    for (final expression in ['score:0', 'width:<100', 'height:0']) {
      expect(matches(expression, post), isFalse);
    }
    expect(matches('width:>1', post.copyWith(width: double.infinity)), isFalse);
    expect(matches('height:>1', post.copyWith(height: double.nan)), isFalse);
  });

  for (final type in ['mp4', 'webm', 'png', 'gif', 'jpg', 'webp', 'ugoira']) {
    test('type:$type matches local media format', () {
      expect(
          matches('type:$type', post.copyWith(mediaFormat: type.toUpperCase())),
          isTrue);
      expect(matches('-type:$type', post.copyWith(mediaFormat: type)), isFalse);
      expect(matches('type:$type', post), isFalse);
    });
  }

  test('animated, video, gif use flags and normalized metadata', () {
    expect(matches('animated', post.copyWith(isAnimated: true)), isTrue);
    expect(matches('video', post.copyWith(isVideo: true)), isTrue);
    for (final type in ['mp4', 'webm']) {
      expect(
          matches('animated video', post.copyWith(mediaFormat: type)), isTrue);
    }
    expect(matches('animated gif', post.copyWith(mediaFormat: 'gif')), isTrue);
    expect(matches('video', post.copyWith(mediaFormat: 'gif')), isFalse);
    expect(matches('animated', post.copyWith(tags: ['ANIMATED'])), isTrue);
    expect(
        matches('-video -animated', post.copyWith(mediaFormat: 'png')), isTrue);
  });

  test('md5 is case insensitive, exact, and negatable', () {
    const hash = 'abcdef0123456789abcdef0123456789';
    final hashed = post.copyWith(md5: hash.toUpperCase());
    expect(matches('md5:$hash', hashed), isTrue);
    expect(matches('-md5:$hash', hashed), isFalse);
    expect(matches('md5:$hash', post), isFalse);
  });

  for (final entry in {
    '': BlacklistParseErrorCode.emptyExpression,
    '-': BlacklistParseErrorCode.invalidCondition,
    '--tag': BlacklistParseErrorCode.invalidCondition,
    '~tag': BlacklistParseErrorCode.invalidCondition,
    'rating:invalid': BlacklistParseErrorCode.invalidRating,
    'score:10..0': BlacklistParseErrorCode.invalidRange,
    'score:1.2': BlacklistParseErrorCode.invalidNumber,
    'score:>': BlacklistParseErrorCode.invalidNumber,
    'width:-1': BlacklistParseErrorCode.invalidNumber,
    'height:-1..10': BlacklistParseErrorCode.invalidRange,
    'type:invalid': BlacklistParseErrorCode.invalidMediaType,
    'md5:invalid': BlacklistParseErrorCode.invalidMd5,
    'order:score': BlacklistParseErrorCode.unsupportedOperator,
    'id:<12345': BlacklistParseErrorCode.unsupportedOperator,
  }.entries) {
    test('invalid local rule ${entry.key} returns structured diagnostic', () {
      expect(
          () => parser.parse(entry.key),
          throwsA(isA<BlacklistParseException>()
              .having((e) => e.code, 'code', entry.value)));
    });
  }

  test('a malformed condition rejects the entire AND expression', () {
    expect(
        () => parser.parse('tag_a score:bad'),
        throwsA(isA<BlacklistParseException>()
            .having((e) => e.tokenIndex, 'tokenIndex', 1)));
  });
}

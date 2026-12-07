import '../../../core/booru/booru_models.dart';

enum BlacklistParseErrorCode {
  emptyExpression,
  invalidCondition,
  unsupportedOperator,
  invalidRating,
  invalidNumber,
  invalidRange,
  invalidMediaType,
  invalidMd5,
}

/// Structured diagnostics; presentation code localizes [code].
class BlacklistParseException implements Exception {
  const BlacklistParseException(this.code, {this.tokenIndex});
  final BlacklistParseErrorCode code;
  final int? tokenIndex;
}

enum BlacklistField {
  tag,
  rating,
  score,
  animated,
  video,
  type,
  width,
  height,
  md5
}

enum BlacklistComparison {
  equal,
  less,
  lessOrEqual,
  greater,
  greaterOrEqual,
  range
}

class BlacklistCondition {
  const BlacklistCondition({
    required this.field,
    this.isNegated = false,
    this.value,
    this.rating,
    this.comparison = BlacklistComparison.equal,
    this.lower,
    this.upper,
  });
  final BlacklistField field;
  final bool isNegated;
  final String? value;
  final PostRating? rating;
  final BlacklistComparison comparison;
  final int? lower;
  final int? upper;
}

class ParsedBlacklistRule {
  ParsedBlacklistRule(this.expression, Iterable<BlacklistCondition> conditions)
      : conditions = List.unmodifiable(conditions);
  final String expression;
  final List<BlacklistCondition> conditions;
}

/// Local metadata grammar only. Never forwards expressions to a Booru API.
/// Whitespace joins conditions with AND, as in imported Boorusama strings.
class BlacklistRuleParser {
  const BlacklistRuleParser();

  static final _whitespace = RegExp(r'\s+');
  static final _number = RegExp(r'^(<=|>=|<|>|=)?(-?\d+)$');
  static final _range = RegExp(r'^(-?\d+)\.\.(-?\d+)$');
  static final _md5 = RegExp(r'^[a-f0-9]{32}$');
  static const _ratings = {
    'g': PostRating.general,
    'general': PostRating.general,
    'safe': PostRating.general,
    // Local syntax uses the normalized four-rating model: s = sensitive.
    's': PostRating.sensitive,
    'sensitive': PostRating.sensitive,
    'q': PostRating.questionable,
    'questionable': PostRating.questionable,
    'e': PostRating.explicit,
    'explicit': PostRating.explicit,
  };
  static const _types = {
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
    'avif',
    'mp4',
    'webm',
    'ugoira',
    'swf'
  };

  String normalize(String expression) =>
      expression.trim().toLowerCase().split(_whitespace).join(' ');

  ParsedBlacklistRule parse(String expression) {
    final normalized = normalize(expression);
    if (normalized.isEmpty) {
      throw const BlacklistParseException(
          BlacklistParseErrorCode.emptyExpression);
    }
    final tokens = normalized.split(' ');
    return ParsedBlacklistRule(normalized, [
      for (var i = 0; i < tokens.length; i++) _parseCondition(tokens[i], i),
    ]);
  }

  BlacklistCondition _parseCondition(String token, int index) {
    Never fail(BlacklistParseErrorCode code) =>
        throw BlacklistParseException(code, tokenIndex: index);
    final negated = token.startsWith('-');
    final body = negated ? token.substring(1) : token;
    if (body.isEmpty ||
        body.startsWith('-') ||
        body == '~' ||
        body == '|' ||
        body.startsWith('~')) {
      fail(BlacklistParseErrorCode.invalidCondition);
    }
    final colon = body.indexOf(':');
    if (colon < 0) {
      final field = switch (body) {
        'animated' => BlacklistField.animated,
        'video' => BlacklistField.video,
        'gif' => BlacklistField.type,
        _ => BlacklistField.tag,
      };
      return BlacklistCondition(field: field, isNegated: negated, value: body);
    }
    final key = body.substring(0, colon);
    final value = body.substring(colon + 1);
    switch (key) {
      case 'rating':
        final rating = _ratings[value];
        if (rating == null) fail(BlacklistParseErrorCode.invalidRating);
        return BlacklistCondition(
            field: BlacklistField.rating, isNegated: negated, rating: rating);
      case 'type':
        if (!_types.contains(value)) {
          fail(BlacklistParseErrorCode.invalidMediaType);
        }
        return BlacklistCondition(
            field: BlacklistField.type, isNegated: negated, value: value);
      case 'md5':
        if (!_md5.hasMatch(value)) fail(BlacklistParseErrorCode.invalidMd5);
        return BlacklistCondition(
            field: BlacklistField.md5, isNegated: negated, value: value);
      case 'score':
      case 'width':
      case 'height':
        final field = switch (key) {
          'score' => BlacklistField.score,
          'width' => BlacklistField.width,
          _ => BlacklistField.height,
        };
        final range = _range.firstMatch(value);
        if (range != null) {
          final low = int.tryParse(range[1]!);
          final high = int.tryParse(range[2]!);
          if (low == null || high == null) {
            fail(BlacklistParseErrorCode.invalidNumber);
          }
          if (low > high || (field != BlacklistField.score && low < 0)) {
            fail(BlacklistParseErrorCode.invalidRange);
          }
          return BlacklistCondition(
              field: field,
              isNegated: negated,
              comparison: BlacklistComparison.range,
              lower: low,
              upper: high);
        }
        final match = _number.firstMatch(value);
        final number = match == null ? null : int.tryParse(match[2]!);
        if (number == null || (field != BlacklistField.score && number < 0)) {
          fail(BlacklistParseErrorCode.invalidNumber);
        }
        final comparison = switch (match![1]) {
          '<' => BlacklistComparison.less,
          '<=' => BlacklistComparison.lessOrEqual,
          '>' => BlacklistComparison.greater,
          '>=' => BlacklistComparison.greaterOrEqual,
          _ => BlacklistComparison.equal,
        };
        return BlacklistCondition(
            field: field,
            isNegated: negated,
            comparison: comparison,
            lower: number);
      default:
        fail(BlacklistParseErrorCode.unsupportedOperator);
    }
  }
}

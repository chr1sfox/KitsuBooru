import '../../../core/booru/booru_models.dart';
import 'blacklist_rule_parser.dart';

/// Build once per post and reuse across every compiled rule.
class BlacklistPostMetadata {
  BlacklistPostMetadata(this.post)
      : tags = post.tags.map((tag) => tag.toLowerCase()).toSet(),
        mediaType = post.mediaFormat?.toLowerCase();
  final BooruPost post;
  final Set<String> tags;
  final String? mediaType;
  bool get isVideo => post.isVideo || mediaType == 'mp4' || mediaType == 'webm';
  bool get isAnimated =>
      post.isAnimated ||
      isVideo ||
      mediaType == 'gif' ||
      mediaType == 'ugoira' ||
      tags.contains('animated');
}

class BlacklistEvaluator {
  const BlacklistEvaluator();

  bool matches(ParsedBlacklistRule rule, BooruPost post) =>
      matchesMetadata(rule, BlacklistPostMetadata(post));

  bool matchesMetadata(
      ParsedBlacklistRule rule, BlacklistPostMetadata metadata) {
    return rule.conditions.isNotEmpty &&
        rule.conditions.every((condition) {
          final matched = _matchesCondition(condition, metadata);
          return condition.isNegated ? !matched : matched;
        });
  }

  bool _matchesCondition(
      BlacklistCondition condition, BlacklistPostMetadata metadata) {
    final post = metadata.post;
    return switch (condition.field) {
      BlacklistField.tag => metadata.tags.contains(condition.value),
      BlacklistField.rating => post.rating == condition.rating,
      BlacklistField.score => _compare(post.score, condition),
      BlacklistField.width => _compare(post.width, condition),
      BlacklistField.height => _compare(post.height, condition),
      BlacklistField.animated => metadata.isAnimated,
      BlacklistField.video => metadata.isVideo,
      BlacklistField.type => metadata.mediaType == condition.value,
      BlacklistField.md5 => post.md5?.toLowerCase() == condition.value,
    };
  }

  bool _compare(num? value, BlacklistCondition condition) {
    // Missing metadata is never silently treated as zero.
    if (value == null || !value.isFinite) return false;
    final bound = condition.lower!;
    return switch (condition.comparison) {
      BlacklistComparison.equal => value == bound,
      BlacklistComparison.less => value < bound,
      BlacklistComparison.lessOrEqual => value <= bound,
      BlacklistComparison.greater => value > bound,
      BlacklistComparison.greaterOrEqual => value >= bound,
      BlacklistComparison.range => value >= bound && value <= condition.upper!,
    };
  }
}

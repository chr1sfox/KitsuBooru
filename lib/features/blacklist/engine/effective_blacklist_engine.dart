import '../../../core/booru/booru_models.dart';
import '../../../core/database/kitsu_database.dart';
import '../../../core/models/blacklist_scope.dart';
import 'blacklist_evaluator.dart';
import 'blacklist_rule_parser.dart';

class CompiledBlacklistRule {
  const CompiledBlacklistRule(
      {required this.id, required this.blacklistId, required this.rule});
  final int id;
  final int blacklistId;
  final ParsedBlacklistRule rule;
}

Map<String, Set<int>> _freezeMatches(Map<String, Set<int>> matches) =>
    Map.unmodifiable({
      for (final entry in matches.entries)
        entry.key: Set<int>.unmodifiable(entry.value),
    });

/// Immutable session snapshot. Counts distinct post IDs, independently per rule.
/// A session belongs to one profile/server; call resetSession for a new query.
class BlacklistSessionStats {
  BlacklistSessionStats(Map<String, Set<int>> matchedRulesByPostId)
      : matchedRulesByPostId = _freezeMatches(matchedRulesByPostId),
        matchesByRuleId = Map.unmodifiable(_countRules(matchedRulesByPostId));
  final Map<String, Set<int>> matchedRulesByPostId;
  final Map<int, int> matchesByRuleId;
  int get uniqueHiddenCount => matchedRulesByPostId.length;

  static Map<int, int> _countRules(Map<String, Set<int>> matches) {
    final counts = <int, int>{};
    for (final ids in matches.values) {
      for (final id in ids) {
        counts.update(id, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    return counts;
  }
}

class BlacklistBatchResult {
  BlacklistBatchResult({
    required Iterable<BooruPost> visiblePosts,
    required Iterable<BooruPost> hiddenPosts,
    required Map<String, Set<int>> matchedRulesByPostId,
    required this.sessionStats,
  })  : visiblePosts = List.unmodifiable(visiblePosts),
        hiddenPosts = List.unmodifiable(hiddenPosts),
        matchedRulesByPostId = _freezeMatches(matchedRulesByPostId);
  final List<BooruPost> visiblePosts;
  final List<BooruPost> hiddenPosts;

  /// Matches in this batch; [sessionStats] contains all session matches.
  final Map<String, Set<int>> matchedRulesByPostId;
  final BlacklistSessionStats sessionStats;
  int get uniqueHiddenCount => sessionStats.uniqueHiddenCount;
  Map<int, int> get matchesByRuleId => sessionStats.matchesByRuleId;
}

/// Compiles only applicable active rules. No networking, decoding or media I/O.
class EffectiveBlacklistEngine {
  EffectiveBlacklistEngine({
    required Iterable<CompiledBlacklistRule> rules,
    this.isBypassed = false,
    Map<int, BlacklistParseException> invalidRulesById = const {},
  })  : rules = List.unmodifiable(rules),
        invalidRulesById = Map.unmodifiable(invalidRulesById),
        _sessionMatches = {};

  EffectiveBlacklistEngine._withSession({
    required this.rules,
    required this.isBypassed,
    required this.invalidRulesById,
    required Map<String, Set<int>> sessionMatches,
  }) : _sessionMatches = sessionMatches;

  factory EffectiveBlacklistEngine.compile({
    required int profileId,
    required int serverId,
    required Iterable<Blacklist> blacklists,
    required Iterable<BlacklistRule> rules,
    Iterable<String> extraRuleExpressions = const [],
    bool isBypassed = false,
  }) {
    final applicable = blacklists
        .where((list) =>
            list.isEnabled &&
            switch (list.scope) {
              BlacklistScope.global => true,
              BlacklistScope.server => list.serverId == serverId,
              BlacklistScope.profile => list.profileId == profileId,
            })
        .toList();
    // Only an active profile replacement suppresses parent scopes. A disabled
    // replacement falls back to the enabled parents; an empty active one does not.
    final replacesParents = applicable.any((list) =>
        list.scope == BlacklistScope.profile &&
        list.combinationMode == 'replace');
    final ids = applicable
        .where(
            (list) => !replacesParents || list.scope == BlacklistScope.profile)
        .map((list) => list.id)
        .toSet();
    final compiled = <CompiledBlacklistRule>[];
    final invalid = <int, BlacklistParseException>{};
    const parser = BlacklistRuleParser();
    for (final rule in rules) {
      if (!rule.isEnabled || !ids.contains(rule.blacklistId)) continue;
      try {
        compiled.add(CompiledBlacklistRule(
            id: rule.id,
            blacklistId: rule.blacklistId,
            rule: parser.parse(rule.expression)));
      } on BlacklistParseException catch (error) {
        // Imported unsupported expressions are inspectable and never become a
        // partial AND rule that would accidentally hide more posts.
        invalid[rule.id] = error;
      }
    }
    var extraId = -1;
    for (final expression in extraRuleExpressions) {
      if (expression.trim().isEmpty) continue;
      final id = extraId--;
      try {
        compiled.add(CompiledBlacklistRule(
            id: id, blacklistId: -1, rule: parser.parse(expression)));
      } on BlacklistParseException catch (error) {
        // Unsupported site syntax never becomes a partially applied rule.
        invalid[id] = error;
      }
    }
    return EffectiveBlacklistEngine(
        rules: compiled, invalidRulesById: invalid, isBypassed: isBypassed);
  }

  final List<CompiledBlacklistRule> rules;
  final Map<int, BlacklistParseException> invalidRulesById;
  bool isBypassed;
  final Map<String, Set<int>> _sessionMatches;
  static const _evaluator = BlacklistEvaluator();

  BlacklistSessionStats get sessionStats =>
      BlacklistSessionStats(_sessionMatches);
  void resetSession() => _sessionMatches.clear();
  void toggleBypass() => isBypassed = !isBypassed;

  /// Reuses immutable compiled rules and session accounting in O(1).
  EffectiveBlacklistEngine withBypass(bool bypassed) =>
      EffectiveBlacklistEngine._withSession(
        rules: rules,
        isBypassed: bypassed,
        invalidRulesById: invalidRulesById,
        sessionMatches: _sessionMatches,
      );

  Set<int> matchingRuleIds(BooruPost post) {
    if (isBypassed || rules.isEmpty) return const {};
    final metadata = BlacklistPostMetadata(post);
    return Set.unmodifiable({
      for (final entry in rules)
        if (_evaluator.matchesMetadata(entry.rule, metadata)) entry.id,
    });
  }

  /// Feed calls this on raw metadata before constructing tiles or loading media.
  /// Repeated pages never inflate totals. Bypass preserves historical statistics.
  BlacklistBatchResult evaluateBatch(Iterable<BooruPost> posts) {
    final visible = <BooruPost>[];
    final hidden = <BooruPost>[];
    final matches = <String, Set<int>>{};
    for (final post in posts) {
      final ids = matchingRuleIds(post);
      if (ids.isEmpty) {
        visible.add(post);
      } else {
        hidden.add(post);
        matches.putIfAbsent(post.postId, () => {}).addAll(ids);
        _sessionMatches.putIfAbsent(post.postId, () => {}).addAll(ids);
      }
    }
    return BlacklistBatchResult(
        visiblePosts: visible,
        hiddenPosts: hidden,
        matchedRulesByPostId: matches,
        sessionStats: sessionStats);
  }
}

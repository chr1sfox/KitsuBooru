import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/database/daos/blacklists_dao.dart';
import '../../../core/database/kitsu_database.dart';
import '../blacklist.dart';

List<String> splitRuleTokens(String text) =>
    text.trim().isEmpty ? [] : text.trim().split(RegExp(r'\s+'));

bool hasCompoundLine(String text) => const LineSplitter()
    .convert(text)
    .any((line) => splitRuleTokens(line).length >= 2);

BlacklistImportResult parseBlacklistTransfer(String text,
    {required bool json, bool split = false}) {
  const transfer = BlacklistImportExport();
  if (!json) {
    return transfer.importPlainText(split
        ? const LineSplitter().convert(text).expand(splitRuleTokens).join('\n')
        : text);
  }
  try {
    var root = jsonDecode(text);
    if (root is Map && !root.containsKey('rules')) {
      root = root['blacklistedTags'] ??
          root['blacklisted_tags'] ??
          root['data'] ??
          root;
      if (root is Map && root.containsKey('blacklistedTags')) {
        root = root['blacklistedTags'];
      }
      if (root is String) root = jsonDecode(root);
      if (root is Map && root.containsKey('name')) root = [root];
    }
    if (root is List) {
      root = root.map((item) {
        if (item is Map && item['name'] is String) {
          return {
            'expression': item['name'],
            'isEnabled': item['isActive'] ?? true
          };
        }
        return item;
      }).toList();
    }
    final result = transfer.importJson(jsonEncode(root));
    if (!split || result.issues.isNotEmpty) return result;
    final expanded = [
      for (final rule in result.rules)
        for (final token in splitRuleTokens(rule.expression))
          {'expression': token, 'isEnabled': rule.isEnabled},
    ];
    final splitResult = transfer.importJson(jsonEncode(expanded));
    return BlacklistImportResult(
        rules: splitResult.rules,
        issues: splitResult.issues,
        duplicateCount: result.duplicateCount + splitResult.duplicateCount);
  } on FormatException {
    return transfer.importJson(text);
  }
}

/// Replaces a rule in its original list atomically, retaining its enabled state.
Future<void> splitExistingRule(BlacklistsDao dao, BlacklistRule rule) async {
  const parser = BlacklistRuleParser();
  final tokens = splitRuleTokens(rule.expression)
      .map((token) => parser.parse(token).expression)
      .toSet();
  await dao.attachedDatabase.transaction(() async {
    final siblings = await dao.getRulesForBlacklist(rule.blacklistId);
    if (!siblings.any((entry) =>
        entry.id == rule.id && entry.expression == rule.expression)) {
      throw StateError('Rule changed');
    }
    final seen = siblings
        .where((entry) => entry.id != rule.id)
        .map((entry) => parser.normalize(entry.expression))
        .toSet();
    for (final token in tokens) {
      if (seen.add(token)) {
        await dao.insertRule(BlacklistRulesCompanion.insert(
            blacklistId: rule.blacklistId,
            expression: token,
            isEnabled: Value(rule.isEnabled),
            sortOrder: Value(rule.sortOrder)));
      }
    }
    await dao.deleteRule(rule.id);
  });
}

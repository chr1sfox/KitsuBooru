import 'dart:convert';

import '../engine/blacklist_rule_parser.dart';

enum BlacklistImportErrorCode {
  invalidJson,
  invalidDocument,
  invalidRecord,
  invalidRule,
  unsupportedVersion
}

class BlacklistImportIssue {
  const BlacklistImportIssue(this.code, {this.recordIndex, this.parseError});
  final BlacklistImportErrorCode code;

  /// Zero-based JSON record index or plain-text line index.
  final int? recordIndex;
  final BlacklistParseException? parseError;
}

class BlacklistTransferRule {
  const BlacklistTransferRule(this.expression, {this.isEnabled = true});
  final String expression;
  final bool isEnabled;
}

class BlacklistImportResult {
  BlacklistImportResult(
      {required Iterable<BlacklistTransferRule> rules,
      required Iterable<BlacklistImportIssue> issues,
      this.duplicateCount = 0})
      : rules = List.unmodifiable(rules),
        issues = List.unmodifiable(issues);
  final List<BlacklistTransferRule> rules;
  final List<BlacklistImportIssue> issues;
  final int duplicateCount;
}

/// Portable rule-only format, without database IDs or personal scope metadata.
class BlacklistImportExport {
  const BlacklistImportExport();
  static const _parser = BlacklistRuleParser();

  BlacklistImportResult importPlainText(String text) =>
      _validate(const LineSplitter().convert(text), skipBlank: true);

  BlacklistImportResult importJson(String text) {
    Object? root;
    try {
      root = jsonDecode(text);
    } on FormatException {
      return _error(BlacklistImportErrorCode.invalidJson);
    }
    if (root is Map) {
      if (root.containsKey('version') && root['version'] != 1) {
        return _error(BlacklistImportErrorCode.unsupportedVersion);
      }
      root = root['rules'];
    }
    if (root is! List) return _error(BlacklistImportErrorCode.invalidDocument);
    return _validate(root);
  }

  BlacklistImportResult _error(BlacklistImportErrorCode code) =>
      BlacklistImportResult(rules: [], issues: [BlacklistImportIssue(code)]);

  BlacklistImportResult _validate(Iterable<Object?> records,
      {bool skipBlank = false}) {
    final rules = <BlacklistTransferRule>[];
    final issues = <BlacklistImportIssue>[];
    final seen = <String>{};
    var duplicates = 0;
    var index = -1;
    for (final record in records) {
      index++;
      String? expression;
      var enabled = true;
      if (record is String) {
        expression = record;
      } else if (record is BlacklistTransferRule) {
        expression = record.expression;
        enabled = record.isEnabled;
      } else if (record is Map &&
          record['expression'] is String &&
          (!record.containsKey('isEnabled') || record['isEnabled'] is bool)) {
        expression = record['expression'] as String;
        enabled = record['isEnabled'] as bool? ?? true;
      }
      if (expression == null) {
        issues.add(BlacklistImportIssue(BlacklistImportErrorCode.invalidRecord,
            recordIndex: index));
        continue;
      }
      if (skipBlank && expression.trim().isEmpty) continue;
      try {
        final parsed = _parser.parse(expression);
        if (!seen.add(parsed.expression)) {
          duplicates++;
          continue;
        }
        rules.add(BlacklistTransferRule(parsed.expression, isEnabled: enabled));
      } on BlacklistParseException catch (error) {
        issues.add(BlacklistImportIssue(BlacklistImportErrorCode.invalidRule,
            recordIndex: index, parseError: error));
      }
    }
    return BlacklistImportResult(
        rules: rules, issues: issues, duplicateCount: duplicates);
  }

  /// Exports reject invalid rules with a structured error; never drop them silently.
  List<BlacklistTransferRule> _forExport(
      Iterable<BlacklistTransferRule> rules) {
    final result = _validate(rules);
    if (result.issues.isNotEmpty) throw result.issues.first;
    return result.rules;
  }

  String exportJson(Iterable<BlacklistTransferRule> rules) =>
      const JsonEncoder.withIndent('  ').convert({
        'version': 1,
        'rules': [
          for (final rule in _forExport(rules))
            {'expression': rule.expression, 'isEnabled': rule.isEnabled}
        ],
      });

  /// Text carries expressions only; use JSON to preserve enabled flags.
  String exportPlainText(Iterable<BlacklistTransferRule> rules) =>
      _forExport(rules).map((rule) => rule.expression).join('\n');
}

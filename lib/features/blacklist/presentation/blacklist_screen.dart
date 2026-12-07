import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../feed/feed.dart';
import '../../feed/presentation/feed_labels.dart';
import '../../search/search.dart';
import '../blacklist.dart';
import '../utils/blacklist_transfer_utils.dart';

String _label(BuildContext context, String en, String ru) =>
    Localizations.localeOf(context).languageCode == 'ru' ? ru : en;

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant.withOpacity(.45)),
      ),
      child: child,
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({required this.icon});
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
            color: colors.secondaryContainer,
            borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, size: 20, color: colors.onSecondaryContainer));
  }
}

class _SplitChoice extends StatelessWidget {
  const _SplitChoice({required this.split, required this.onChanged});
  final bool split;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => Column(children: [
        RadioListTile<bool>(
          key: const Key('split-rules'),
          value: true,
          groupValue: split,
          onChanged: (v) => onChanged(v!),
          title: Text(_label(context, 'Split into separate rules (OR)',
              'Разбить на отдельные правила (ИЛИ)')),
          subtitle: Text(_label(context, 'Hides posts with ANY of these tags',
              'Скрывает посты с ЛЮБЫМ из этих тегов')),
          contentPadding: EdgeInsets.zero,
        ),
        RadioListTile<bool>(
          key: const Key('keep-compound-rule'),
          value: false,
          groupValue: split,
          onChanged: (v) => onChanged(v!),
          title: Text(_label(context, 'Keep as one compound rule (AND)',
              'Оставить одним правилом (И)')),
          subtitle: Text(_label(
              context,
              'Hides posts having ALL of these tags together',
              'Скрывает посты со ВСЕМИ этими тегами одновременно')),
          contentPadding: EdgeInsets.zero,
        ),
      ]);
}

class BlacklistScreen extends ConsumerStatefulWidget {
  const BlacklistScreen({super.key});
  @override
  ConsumerState<BlacklistScreen> createState() => _BlacklistScreenState();
}

class _BlacklistScreenState extends ConsumerState<BlacklistScreen> {
  BlacklistScope _scope = BlacklistScope.global;
  String _filter = '';

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context).errorStorage)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final active = ref.watch(activeProfileProvider).valueOrNull;
    final supportsAccount = active != null &&
        supportsAccountBlacklist(
            active.server.apiType, active.profile.authType);
    final accountState = supportsAccount
        ? ref.watch(accountBlacklistStateProvider(active.profile.id))
        : const AccountBlacklistState();
    final accountController =
        ref.read(accountBlacklistControllerProvider.notifier);
    if (supportsAccount && accountState.syncedAt == null) {
      accountController.ensureSyncedOnce(active.profile.id);
    }
    final target = switch (_scope) {
      BlacklistScope.global => const BlacklistTarget.global(),
      BlacklistScope.server =>
        active == null ? null : BlacklistTarget.server(active.server.id),
      BlacklistScope.profile =>
        active == null ? null : BlacklistTarget.profile(active.profile.id),
    };
    final snapshot = ref.watch(blacklistSnapshotProvider);
    final scoped =
        target == null ? null : snapshot.valueOrNull?.forTarget(target);
    final counts = active == null
        ? const <String, int>{}
        : ref.watch(feedControllerProvider(active.profile.id)
            .select((s) => s.matchesByRuleId));
    final manager = ref.read(blacklistManagerControllerProvider.notifier);
    final rules = scoped?.rules
            .where((rule) =>
                rule.expression.toLowerCase().contains(_filter.toLowerCase()))
            .toList() ??
        [];
    return Scaffold(
      appBar: AppBar(title: Text(l.blacklistTitle)),
      floatingActionButton: target == null || scoped == null
          ? null
          : FloatingActionButton(
              tooltip: l.ruleAdd,
              onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => _RuleDialog(
                      target: target, scopeName: scopeLabel(l, _scope))),
              child: const Icon(Icons.add_rounded)),
      body: SafeArea(
          child: Column(children: [
        Padding(
            padding: const EdgeInsets.all(8),
            child: SegmentedButton<BlacklistScope>(
                showSelectedIcon: false,
                segments: [
                  for (final scope in BlacklistScope.values)
                    ButtonSegment(
                        value: scope,
                        label: FittedBox(child: Text(scopeLabel(l, scope))))
                ],
                selected: {_scope},
                onSelectionChanged: (value) =>
                    setState(() => _scope = value.single))),
        if (target == null)
          Padding(
              padding: const EdgeInsets.all(24), child: Text(l.noActiveProfile))
        else if (snapshot.hasError) ...[
          Text(l.errorBlacklistLoad),
          TextButton(
              onPressed: () => ref.invalidate(blacklistSnapshotProvider),
              child: Text(l.actionRetry)),
        ] else if (scoped == null)
          const LinearProgressIndicator()
        else ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _Card(
                child: SwitchListTile(
                    key: const Key('scope-enabled'),
                    secondary: const _IconBadge(icon: Icons.shield_outlined),
                    title: Text(_scope == BlacklistScope.global
                        ? l.backupImportGlobalBlacklistLabel
                        : l.blacklistTitle),
                    subtitle: Text(switch (_scope) {
                      BlacklistScope.global => l.blacklistGlobalSubtitle,
                      BlacklistScope.server =>
                        l.blacklistServerSubtitle(active!.server.name),
                      BlacklistScope.profile =>
                        l.blacklistProfileSubtitle(active!.profile.name),
                    }),
                    value: scoped.blacklists.isEmpty ||
                        scoped.blacklists.any((b) => b.isEnabled),
                    onChanged: (_) => _run(() => manager.toggleScope(target,
                        scopeName: scopeLabel(l, _scope))))),
          ),
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: _Card(
                  child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(children: [
                        const _IconBadge(icon: Icons.import_export_rounded),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Tooltip(
                                message: l.rulesTransfer,
                                child: FilledButton.tonalIcon(
                                    onPressed: () => showDialog<void>(
                                        context: context,
                                        builder: (_) => _TransferDialog(
                                            target: target,
                                            scopeName: scopeLabel(l, _scope),
                                            rules: scoped.rules)),
                                    icon: const Icon(
                                        Icons.file_download_outlined),
                                    label: Text(
                                        _label(context, 'Import', 'Импорт'))))),
                        const SizedBox(width: 8),
                        Expanded(
                            child: FilledButton.tonalIcon(
                                onPressed: () => showDialog<void>(
                                    context: context,
                                    builder: (_) => _TransferDialog(
                                        target: target,
                                        scopeName: scopeLabel(l, _scope),
                                        rules: scoped.rules,
                                        initialExport: true)),
                                icon: const Icon(Icons.file_upload_outlined),
                                label: Text(
                                    _label(context, 'Export', 'Экспорт')))),
                      ])))),
          if (supportsAccount)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: _Card(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  SwitchListTile(
                    key: const Key('account-blacklist-enabled'),
                    secondary:
                        const _IconBadge(icon: Icons.cloud_done_outlined),
                    title: Text(l.accountBlacklistTitle),
                    subtitle:
                        Text(l.accountBlacklistSubtitle(active.server.name)),
                    value: accountState.enabled,
                    onChanged: (v) => _run(() =>
                        accountController.setEnabled(active.profile.id, v)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
                    child: Row(children: [
                      Expanded(
                        child: Text(
                          accountState.hasError
                              ? l.accountBlacklistSyncError
                              : accountState.rules.isEmpty
                                  ? l.accountBlacklistEmpty
                                  : l.accountBlacklistCount(
                                      accountState.rules.length),
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                                  color: accountState.hasError
                                      ? Theme.of(context).colorScheme.error
                                      : Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant),
                        ),
                      ),
                      TextButton.icon(
                        key: const Key('account-blacklist-sync'),
                        onPressed: accountState.isSyncing
                            ? null
                            : () => accountController.sync(active.profile.id),
                        icon: accountState.isSyncing
                            ? const SizedBox.square(
                                dimension: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.sync_rounded),
                        label: Text(l.accountBlacklistSync),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                  key: const Key('blacklist-search'),
                  decoration: InputDecoration(
                      labelText: l.blacklistSearch,
                      prefixIcon: const Icon(Icons.search_rounded)),
                  onChanged: (text) => setState(() => _filter = text))),
          Expanded(
              child: rules.isEmpty
                  ? Center(child: Text(l.blacklistEmpty))
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: _Card(
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: ListView.builder(
                                  padding: const EdgeInsets.only(bottom: 80),
                                  itemCount: rules.length,
                                  itemBuilder: (context, index) {
                                    final rule = rules[index];
                                    return Column(children: [
                                      ListTile(
                                        key: ValueKey('rule-${rule.id}'),
                                        title: Text(rule.expression),
                                        subtitle: counts
                                                .containsKey(rule.id.toString())
                                            ? Text(l.ruleMatchCount(
                                                counts[rule.id.toString()]!))
                                            : null,
                                        leading: Semantics(
                                            label: l.ruleEnabled,
                                            child: Switch(
                                                key: ValueKey(
                                                    'rule-toggle-${rule.id}'),
                                                value: rule.isEnabled,
                                                onChanged: (_) => _run(() =>
                                                    manager
                                                        .toggleRule(rule.id)))),
                                        onTap: () => showDialog<void>(
                                            context: context,
                                            builder: (_) => _RuleDialog(
                                                target: target,
                                                scopeName:
                                                    scopeLabel(l, _scope),
                                                rule: rule)),
                                        trailing: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (splitRuleTokens(rule
                                                          .expression)
                                                      .length >=
                                                  3)
                                                IconButton(
                                                    tooltip: _label(
                                                        context,
                                                        'Split into separate rules',
                                                        'Разбить на отдельные правила'),
                                                    icon: const Icon(Icons
                                                        .call_split_rounded),
                                                    onPressed: () => _run(() =>
                                                        splitExistingRule(
                                                            ref.read(
                                                                blacklistsDaoProvider),
                                                            rule))),
                                              IconButton(
                                                  tooltip: l.ruleDelete,
                                                  icon: const Icon(Icons
                                                      .delete_outline_rounded),
                                                  onPressed: () async {
                                                    final confirmed = await showDialog<
                                                            bool>(
                                                        context: context,
                                                        builder: (context) =>
                                                            AlertDialog(
                                                                title: Text(l
                                                                    .ruleDelete),
                                                                content: Text(l
                                                                    .ruleDeleteBody),
                                                                actions: [
                                                                  TextButton(
                                                                      onPressed: () => Navigator.pop(
                                                                          context,
                                                                          false),
                                                                      child: Text(
                                                                          l.actionCancel)),
                                                                  FilledButton(
                                                                      onPressed: () => Navigator.pop(
                                                                          context,
                                                                          true),
                                                                      child: Text(
                                                                          l.actionDelete)),
                                                                ]));
                                                    if (confirmed == true) {
                                                      await _run(() => manager
                                                          .deleteRule(rule.id));
                                                    }
                                                  }),
                                            ]),
                                      ),
                                      if (index < rules.length - 1)
                                        Divider(
                                            height: 1,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .outlineVariant
                                                .withOpacity(.45))
                                    ]);
                                  }))))),
        ],
      ])),
    );
  }
}

class _RuleDialog extends ConsumerStatefulWidget {
  const _RuleDialog({required this.target, required this.scopeName, this.rule});
  final BlacklistTarget target;
  final String scopeName;
  final BlacklistRule? rule;
  @override
  ConsumerState<_RuleDialog> createState() => _RuleDialogState();
}

class _RuleDialogState extends ConsumerState<_RuleDialog> {
  late final _text = TextEditingController(text: widget.rule?.expression);
  bool _busy = false;
  bool _invalid = false;
  bool _split = false;
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
        title: Text(widget.rule == null ? l.ruleAdd : l.ruleEdit),
        content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              key: const Key('rule-expression'),
              controller: _text,
              autofocus: true,
              maxLines: 3,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                  labelText: l.ruleExpression,
                  errorText: _invalid ? l.ruleInvalid : null)),
          if (widget.rule == null && hasCompoundLine(_text.text))
            _SplitChoice(
                split: _split, onChanged: (v) => setState(() => _split = v)),
        ])),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: Text(l.actionCancel)),
          FilledButton(
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() {
                        _busy = true;
                        _invalid = false;
                      });
                      try {
                        final manager = ref
                            .read(blacklistManagerControllerProvider.notifier);
                        if (widget.rule == null) {
                          final expressions = _split
                              ? splitRuleTokens(_text.text)
                              : [_text.text];
                          for (final expression in expressions) {
                            const BlacklistRuleParser().parse(expression);
                          }
                          for (final expression in expressions) {
                            await manager.addRule(widget.target, expression,
                                scopeName: widget.scopeName);
                          }
                        } else {
                          await manager.editRule(widget.rule!.id, _text.text);
                        }
                        if (context.mounted) Navigator.pop(context);
                      } catch (_) {
                        if (mounted) {
                          setState(() {
                            _busy = false;
                            _invalid = true;
                          });
                        }
                      }
                    },
              child: Text(l.actionSave)),
        ]);
  }
}

class _TransferDialog extends ConsumerStatefulWidget {
  const _TransferDialog(
      {required this.target,
      required this.scopeName,
      required this.rules,
      this.initialExport = false});
  final BlacklistTarget target;
  final String scopeName;
  final List<BlacklistRule> rules;
  final bool initialExport;
  @override
  ConsumerState<_TransferDialog> createState() => _TransferDialogState();
}

class _TransferDialogState extends ConsumerState<_TransferDialog> {
  final _text = TextEditingController();
  static const _transfer = BlacklistImportExport();
  bool _json = false;
  bool _busy = false;
  bool _split = false;
  String? _message;
  @override
  void initState() {
    super.initState();
    if (widget.initialExport) _export();
  }

  void _export() {
    final rules = widget.rules.map(
        (r) => BlacklistTransferRule(r.expression, isEnabled: r.isEnabled));
    _text.text =
        _json ? _transfer.exportJson(rules) : _transfer.exportPlainText(rules);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
        title: Text(l.rulesTransfer),
        content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(l.rulesTransferHelp),
              SwitchListTile(
                  title: Text(l.rulesJson),
                  subtitle: Text(l.rulesText),
                  value: _json,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() {
                            _json = value;
                            _split = false;
                          })),
              TextField(
                  key: const Key('rules-data'),
                  controller: _text,
                  onChanged: (_) => setState(() {}),
                  minLines: 3,
                  maxLines: 8,
                  decoration: InputDecoration(labelText: l.rulesData)),
              if (hasCompoundLine(_text.text) &&
                  !_json &&
                  !_looksJson(_text.text))
                _SplitChoice(
                    split: _split,
                    onChanged: (v) => setState(() => _split = v)),
              if (_message != null) Text(_message!),
              Wrap(children: [
                TextButton.icon(
                    onPressed: _busy
                        ? null
                        : () async {
                            try {
                              final data =
                                  await Clipboard.getData(Clipboard.kTextPlain);
                              if (mounted && data?.text != null) {
                                setState(() {
                                  _text.text = data!.text!;
                                  _json = _looksJson(_text.text);
                                  _split = false;
                                });
                              }
                            } catch (_) {
                              if (mounted) {
                                setState(() => _message = l.errorStorage);
                              }
                            }
                          },
                    icon: const Icon(Icons.content_paste_rounded),
                    label: Text(_label(context, 'Paste', 'Вставить'))),
                TextButton.icon(
                    onPressed: _busy
                        ? null
                        : () async {
                            try {
                              final picked = await FilePicker.pickFiles(
                                  type: FileType.custom,
                                  allowedExtensions: ['txt', 'json'],
                                  withData: true);
                              if (picked == null || picked.files.isEmpty) {
                                return;
                              }
                              final file = picked.files.single;
                              final bytes = file.bytes ??
                                  (file.path == null
                                      ? null
                                      : await File(file.path!).readAsBytes());
                              if (bytes == null) throw const FormatException();
                              final text =
                                  utf8.decode(bytes).replaceFirst('\uFEFF', '');
                              if (mounted) {
                                setState(() {
                                  _text.text = text;
                                  _json = file.name
                                          .toLowerCase()
                                          .endsWith('.json') ||
                                      _looksJson(text);
                                  _split = false;
                                  _message = null;
                                });
                              }
                            } catch (_) {
                              if (mounted) {
                                setState(
                                    () => _message = l.rulesTransferInvalid);
                              }
                            }
                          },
                    icon: const Icon(Icons.folder_open_rounded),
                    label:
                        Text(_label(context, 'Choose file', 'Выбрать файл'))),
                TextButton(
                    onPressed: _busy
                        ? null
                        : () {
                            try {
                              _export();
                              setState(() => _message = null);
                            } catch (_) {
                              setState(() => _message = l.rulesTransferInvalid);
                            }
                          },
                    child: Text(l.rulesExport)),
                TextButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            try {
                              await Clipboard.setData(
                                  ClipboardData(text: _text.text));
                            } catch (_) {
                              if (mounted) {
                                setState(() => _message = l.errorStorage);
                              }
                            }
                          },
                    child: Text(l.actionCopy)),
                TextButton.icon(
                    onPressed: _busy
                        ? null
                        : () async {
                            try {
                              final extension = _json ? 'json' : 'txt';
                              await FilePicker.saveFile(
                                  fileName: 'kitsu_blacklist.$extension',
                                  type: FileType.custom,
                                  allowedExtensions: [extension],
                                  bytes: utf8.encode(_text.text));
                            } catch (_) {
                              if (mounted) {
                                setState(() => _message = l.errorStorage);
                              }
                            }
                          },
                    icon: const Icon(Icons.save_outlined),
                    label:
                        Text(_label(context, 'Save file', 'Сохранить файл'))),
              ]),
            ]))),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: Text(l.actionClose)),
          FilledButton(
              onPressed: _busy
                  ? null
                  : () async {
                      final isJson = _json || _looksJson(_text.text);
                      final result = parseBlacklistTransfer(_text.text,
                          json: isJson, split: !isJson && _split);
                      if (result.issues.isNotEmpty) {
                        setState(() => _message = l.rulesTransferInvalid);
                        return;
                      }
                      setState(() => _busy = true);
                      try {
                        final manager = ref
                            .read(blacklistManagerControllerProvider.notifier);
                        final existing = await manager.loadScope(widget.target);
                        final seen = existing.rules
                            .map((r) => const BlacklistRuleParser()
                                .normalize(r.expression))
                            .toSet();
                        var added = 0;
                        var duplicates = result.duplicateCount;
                        for (final rule in result.rules) {
                          if (!seen.add(rule.expression)) {
                            duplicates++;
                            continue;
                          }
                          await manager.addRule(widget.target, rule.expression,
                              scopeName: widget.scopeName,
                              isEnabled: rule.isEnabled);
                          added++;
                        }
                        if (mounted) {
                          setState(() =>
                              _message = l.rulesImported(added, duplicates));
                        }
                      } catch (_) {
                        if (mounted) setState(() => _message = l.errorStorage);
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              child: Text(l.rulesImport)),
        ]);
  }
}

bool _looksJson(String text) =>
    text.trimLeft().startsWith('{') || text.trimLeft().startsWith('[');

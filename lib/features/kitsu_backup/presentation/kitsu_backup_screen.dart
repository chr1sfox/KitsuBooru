import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../providers/kitsu_backup_provider.dart';
import '../service/kitsu_backup_crypto.dart';
import '../../privacy/presentation/pin_setup_dialog.dart';
import '../../privacy/providers/privacy_providers.dart';
import '../../settings/providers/settings_providers.dart';

class KitsuBackupScreen extends ConsumerStatefulWidget {
  const KitsuBackupScreen({super.key});

  @override
  ConsumerState<KitsuBackupScreen> createState() => _KitsuBackupScreenState();
}

String backupErrorText(AppLocalizations l, Object error) {
  if (error is! KitsuBackupException) return l.backupErrorUnexpected;
  return switch (error.code) {
    BackupErrorCode.fileTooLarge => l.backupFileTooLargeError,
    BackupErrorCode.unsupportedParams => l.backupUnsupportedParamsError,
    BackupErrorCode.wrongPassword => l.backupDecryptWrongPassword,
    BackupErrorCode.passwordRequired => l.backupPasswordRequired,
    BackupErrorCode.authUnavailable => l.backupCredentialsAuthUnavailable,
    BackupErrorCode.authenticationRequired => l.backupCredentialsAuthReason,
    BackupErrorCode.plaintextConfirmationRequired =>
      l.backupPlaintextCredentialsBody,
    BackupErrorCode.invalidBackup => l.backupErrorUnsupportedFormat,
  };
}

class _BackupDecryptDialog extends ConsumerStatefulWidget {
  const _BackupDecryptDialog();
  @override
  ConsumerState<_BackupDecryptDialog> createState() =>
      _BackupDecryptDialogState();
}

class _BackupDecryptDialogState extends ConsumerState<_BackupDecryptDialog> {
  final _input = TextEditingController();
  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _decrypt() async {
    await ref
        .read(kitsuBackupControllerProvider.notifier)
        .decryptPending(_input.text);
    if (!mounted) return;
    _input.clear();
    if (!ref.read(kitsuBackupControllerProvider).needsPassword) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = ref.watch(kitsuBackupControllerProvider);
    return PopScope(
        canPop: !state.isBusy,
        child: AlertDialog(
          title: Text(l.backupDecryptTitle),
          content: SingleChildScrollView(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                Text(l.backupDecryptPrompt),
                const SizedBox(height: 12),
                TextField(
                    key: const Key('backup-decrypt-password'),
                    controller: _input,
                    obscureText: true,
                    autofocus: true,
                    enabled: !state.isBusy,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: InputDecoration(
                        labelText: l.backupPasswordLabel,
                        errorMaxLines: 4,
                        errorText: state.error == null
                            ? null
                            : backupErrorText(l, state.error!)),
                    onSubmitted: (_) {
                      if (!state.isBusy) _decrypt();
                    }),
                if (state.isBusy) const LinearProgressIndicator(),
              ])),
          actions: [
            TextButton(
                onPressed: state.isBusy ? null : () => Navigator.pop(context),
                child:
                    Text(MaterialLocalizations.of(context).cancelButtonLabel)),
            FilledButton(
                onPressed: state.isBusy ? null : _decrypt,
                child: Text(l.backupDecryptAction)),
          ],
        ));
  }
}

class _KitsuBackupScreenState extends ConsumerState<KitsuBackupScreen> {
  bool _includeCredentials = false;
  bool _encryptBackup = false;
  bool _exporting = false;
  final _password = TextEditingController();
  final _confirmation = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  BackupExportPrompts _prompts() {
    final l = AppLocalizations.of(context);
    return BackupExportPrompts(
      localizations: l,
      verifyKitsuLock: () async {
        final preferences =
            await ref.read(kitsuSettingsControllerProvider.future);
        if (!mounted) return false;
        final service = ref.read(appLockServiceProvider);
        final controller = ref.read(appLockControllerProvider.notifier);
        return showPinVerifyDialog(context,
            verifyPin: service.verifyPin,
            verifyPinAttempt: service.verifyPinAttempt,
            verifyBiometric: preferences.biometricUnlockEnabled
                ? () => controller.authenticateWithBiometrics(
                    title: l.backupCredentialsAuthRequiredTitle,
                    subtitle: l.backupCredentialsAuthReason,
                    negativeText:
                        MaterialLocalizations.of(context).cancelButtonLabel)
                : null);
      },
      confirmPlaintextCredentials: () async =>
          await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(l.backupPlaintextCredentialsTitle),
              content: Text(l.backupPlaintextCredentialsBody),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(
                        MaterialLocalizations.of(context).cancelButtonLabel)),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(l.backupPlaintextCredentialsConfirm)),
              ],
            ),
          ) ??
          false,
    );
  }

  Future<void> _export(
      Future<void> Function(BackupExportPrompts) action) async {
    if (_exporting) return;
    final l = AppLocalizations.of(context);
    if (_encryptBackup && _password.text.isEmpty) {
      _message(l.backupPasswordRequired);
      return;
    }
    if (_encryptBackup && _password.text != _confirmation.text) {
      _message(l.backupPasswordMismatch);
      return;
    }
    setState(() => _exporting = true);
    try {
      await action(_prompts());
    } catch (error) {
      if (mounted) _message(backupErrorText(l, error));
    } finally {
      if (mounted) {
        _password.clear();
        _confirmation.clear();
        setState(() => _exporting = false);
      }
    }
  }

  Future<void> _pickBackup() async {
    final controller = ref.read(kitsuBackupControllerProvider.notifier);
    await controller.pickBackup();
    if (!mounted || !ref.read(kitsuBackupControllerProvider).needsPassword) {
      return;
    }
    await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const _BackupDecryptDialog());
    controller.cancelDecryption();
  }

  String tr(String en, String ru) =>
      Localizations.localeOf(context).languageCode == 'ru' ? ru : en;

  Future<void> _share() async {
    final controller = ref.read(kitsuBackupControllerProvider.notifier);
    await _export((prompts) async {
      final output = await controller.export(
          includeCredentials: _includeCredentials,
          encryptBackup: _encryptBackup,
          password: _password.text,
          prompts: prompts);
      try {
        if (!mounted) {
          return;
        }
        await ref.read(appLockControllerProvider.notifier).runWithoutAutoLock(
            () => SharePlus.instance
                .share(ShareParams(files: [XFile(output.fileName)])));
      } finally {
        await deleteTemporaryArchive(output);
      }
    });
  }

  Future<void> _saveToBackupsFolder() async {
    await _export((prompts) async {
      final path = await ref
          .read(kitsuBackupControllerProvider.notifier)
          .saveToBackupsFolder(
              includeCredentials: _includeCredentials,
              encryptBackup: _encryptBackup,
              password: _password.text,
              prompts: prompts);
      if (mounted && path != null) {
        _message(tr(
          'Backup saved to Downloads/Kitsu/Backups.',
          'Резервная копия сохранена в Downloads/Kitsu/Backups.',
        ));
      }
    });
  }

  Future<void> _save() async {
    await _export((prompts) async {
      final path = await ref
          .read(kitsuBackupControllerProvider.notifier)
          .saveToFile(
              includeCredentials: _includeCredentials,
              encryptBackup: _encryptBackup,
              password: _password.text,
              prompts: prompts);
      if (mounted && path != null) {
        _message(tr('Backup saved.', 'Резервная копия сохранена.'));
      }
    });
  }

  void _message(String value) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(value)));

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(kitsuBackupControllerProvider);
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final preview = state.preview;
    final result = state.result;
    final busy = state.isBusy || _exporting;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsBackupAndImport)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('Export backup', 'Создать копию'),
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      Text(tr(
                          'Save your servers, profiles, bookmarks, folders, blacklists and settings.',
                          'Сохраните серверы, профили, закладки, папки, чёрные списки и настройки.')),
                      SwitchListTile(
                        key: const Key('backup-include-credentials'),
                        contentPadding: EdgeInsets.zero,
                        value: _includeCredentials,
                        onChanged: busy
                            ? null
                            : (value) => setState(() {
                                  _includeCredentials = value;
                                  if (value) _encryptBackup = true;
                                }),
                        title: Text(l10n.backupIncludeCredentialsTitle),
                        subtitle: Text(l10n.backupIncludeCredentialsSubtitle),
                      ),
                      SwitchListTile(
                        key: const Key('backup-encrypt'),
                        contentPadding: EdgeInsets.zero,
                        value: _encryptBackup,
                        onChanged: busy
                            ? null
                            : (value) => setState(() {
                                  _encryptBackup = value;
                                  if (!value) {
                                    _password.clear();
                                    _confirmation.clear();
                                  }
                                }),
                        title: Text(l10n.backupEncryptTitle),
                        subtitle: Text(l10n.backupEncryptSubtitle),
                      ),
                      if (_encryptBackup) ...[
                        TextField(
                            key: const Key('backup-password'),
                            controller: _password,
                            obscureText: true,
                            enabled: !busy,
                            enableSuggestions: false,
                            autocorrect: false,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                                labelText: l10n.backupPasswordLabel)),
                        const SizedBox(height: 12),
                        TextField(
                            key: const Key('backup-password-confirm'),
                            controller: _confirmation,
                            obscureText: true,
                            enabled: !busy,
                            enableSuggestions: false,
                            autocorrect: false,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                                labelText: l10n.backupPasswordConfirmLabel,
                                errorText: _confirmation.text.isNotEmpty &&
                                        _confirmation.text != _password.text
                                    ? l10n.backupPasswordMismatch
                                    : null)),
                        if (_password.text.isNotEmpty &&
                            isWeakBackupPassword(_password.text))
                          Text(l10n.backupPasswordWeakWarning,
                              style: TextStyle(color: scheme.error)),
                        const SizedBox(height: 8),
                        Text(l10n.backupPasswordUnrecoverableWarning),
                      ],
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        key: const Key('backup-save-dedicated-folder'),
                        onPressed: busy ? null : _saveToBackupsFolder,
                        icon: const Icon(Icons.folder_special_rounded),
                        label: Text(tr('Save to Kitsu/Backups',
                            'Сохранить в Kitsu/Backups')),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: busy ? null : _save,
                        icon: const Icon(Icons.save_alt),
                        label: Text(
                            tr('Choose folder…', 'Сохранить в другую папку…')),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: busy ? null : _share,
                        icon: const Icon(Icons.ios_share),
                        label: Text(tr('Create & Share Backup',
                            'Создать и отправить копию')),
                      ),
                    ]),
              )),
          const SizedBox(height: 12),
          Card(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('Restore backup', 'Восстановить копию'),
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      Text(l10n.backupSupportsBothHint),
                      Text(l10n.backupFormatEncrypted),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        key: const Key('backup-select-file'),
                        onPressed: busy ? null : _pickBackup,
                        icon: const Icon(Icons.folder_open_rounded),
                        label: Text(l10n.backupSelectAnyFile),
                      ),
                      if (preview != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                              color: scheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(16)),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (state.detectedKind != null) ...[
                                  Chip(
                                    label: Text(state.detectedKind ==
                                            DetectedBackupKind.kitsu
                                        ? (state.isEncrypted
                                            ? l10n.backupFormatEncrypted
                                            : 'Kitsu')
                                        : 'Boorusama'),
                                    backgroundColor: scheme.primaryContainer,
                                    side: BorderSide.none,
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                Text(tr('Backup contents', 'Содержимое копии'),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                                const SizedBox(height: 8),
                                _count(
                                    tr('Servers', 'Серверы'), preview.servers),
                                _count(tr('Profiles', 'Профили'),
                                    preview.profiles),
                                _count(tr('Bookmarks', 'Закладки'),
                                    preview.bookmarks),
                                _count(tr('Folders', 'Папки'), preview.folders),
                                _count(tr('Blacklists', 'Чёрные списки'),
                                    preview.blacklists),
                                _count(
                                    tr('Blacklist rules',
                                        'Правила чёрного списка'),
                                    preview.blacklistRules),
                                Text(preview.includesCredentials
                                    ? tr('Credentials included',
                                        'Учётные данные включены')
                                    : tr('Credentials not included',
                                        'Учётные данные не включены')),
                              ]),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: state.isBusy || result != null
                              ? null
                              : () => ref
                                  .read(kitsuBackupControllerProvider.notifier)
                                  .restore(),
                          child: Text(tr('Restore', 'Восстановить')),
                        ),
                      ],
                      if (state.isBusy) ...[
                        const SizedBox(height: 16),
                        const LinearProgressIndicator(),
                        const SizedBox(height: 8),
                        Text(tr('Working…', 'Выполняется…')),
                      ],
                      if (result != null) ...[
                        const SizedBox(height: 12),
                        Text(tr('Restore complete', 'Восстановление завершено'),
                            style: Theme.of(context).textTheme.titleMedium),
                        Text(tr(
                            '${result.servers} servers, ${result.profiles} profiles, ${result.bookmarks} bookmarks added; ${result.credentials} credential sets stored securely.',
                            'Добавлено серверов: ${result.servers}, профилей: ${result.profiles}, закладок: ${result.bookmarks}; учётных данных защищённо сохранено: ${result.credentials}.')),
                      ],
                      if (state.error != null) ...[
                        const SizedBox(height: 12),
                        Text(backupErrorText(l10n, state.error!),
                            style: TextStyle(color: scheme.error)),
                      ],
                    ]),
              )),
        ],
      ),
    );
  }

  Widget _count(String label, int value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [Expanded(child: Text(label)), Text('$value')]),
      );
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../providers/kitsu_backup_provider.dart';

class KitsuBackupScreen extends ConsumerStatefulWidget {
  const KitsuBackupScreen({super.key});

  @override
  ConsumerState<KitsuBackupScreen> createState() => _KitsuBackupScreenState();
}

class _KitsuBackupScreenState extends ConsumerState<KitsuBackupScreen> {
  bool _includeCredentials = false;

  String tr(String en, String ru) =>
      Localizations.localeOf(context).languageCode == 'ru' ? ru : en;

  Future<void> _share() async {
    final controller = ref.read(kitsuBackupControllerProvider.notifier);
    try {
      final output =
          await controller.export(includeCredentials: _includeCredentials);
      if (!mounted) {
        return;
      }
      await SharePlus.instance
          .share(ShareParams(files: [XFile(output.fileName)]));
    } catch (_) {
      if (mounted) {
        _message(tr('Backup could not be created.',
            'Не удалось создать резервную копию.'));
      }
    }
  }

  Future<void> _saveToBackupsFolder() async {
    try {
      final path = await ref
          .read(kitsuBackupControllerProvider.notifier)
          .saveToBackupsFolder(includeCredentials: _includeCredentials);
      if (mounted && path != null) {
        _message(tr(
          'Backup saved to Downloads/Kitsu/Backups.',
          'Резервная копия сохранена в Downloads/Kitsu/Backups.',
        ));
      }
    } catch (_) {
      if (mounted) {
        _message(tr('Backup could not be saved.',
            'Не удалось сохранить резервную копию.'));
      }
    }
  }

  Future<void> _save() async {
    try {
      final path = await ref
          .read(kitsuBackupControllerProvider.notifier)
          .saveToFile(includeCredentials: _includeCredentials);
      if (mounted && path != null) {
        _message(tr('Backup saved.', 'Резервная копия сохранена.'));
      }
    } catch (_) {
      if (mounted) {
        _message(tr('Backup could not be saved.',
            'Не удалось сохранить резервную копию.'));
      }
    }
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
                        contentPadding: EdgeInsets.zero,
                        value: _includeCredentials,
                        onChanged: state.isBusy
                            ? null
                            : (value) =>
                                setState(() => _includeCredentials = value),
                        title: Text(tr('Include logins & API keys',
                            'Включить логины и API-ключи')),
                        subtitle: Text(tr(
                          'Off by default. When enabled, passwords and tokens are added to the ZIP. Keep it private.',
                          'По умолчанию выключено. При включении пароли и токены попадут в ZIP. Храните файл в безопасном месте.',
                        )),
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        key: const Key('backup-save-dedicated-folder'),
                        onPressed: state.isBusy ? null : _saveToBackupsFolder,
                        icon: const Icon(Icons.folder_special_rounded),
                        label: Text(tr('Save to Kitsu/Backups',
                            'Сохранить в Kitsu/Backups')),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: state.isBusy ? null : _save,
                        icon: const Icon(Icons.save_alt),
                        label: Text(
                            tr('Choose folder…', 'Сохранить в другую папку…')),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: state.isBusy ? null : _share,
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
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        key: const Key('backup-select-file'),
                        onPressed: state.isBusy
                            ? null
                            : () => ref
                                .read(kitsuBackupControllerProvider.notifier)
                                .pickBackup(),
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
                                        ? 'Kitsu'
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
                        Text(state.error!,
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

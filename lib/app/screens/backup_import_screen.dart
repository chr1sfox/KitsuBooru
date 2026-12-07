import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/backup_import/backup_import.dart';
import '../../l10n/generated/app_localizations.dart';
import '../router/app_router.dart';

class BackupImportScreen extends ConsumerWidget {
  const BackupImportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(backupImportControllerProvider);

    return PopScope(
      canPop: !state.isBusy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.backupImportTitle),
        ),
        body: SafeArea(
          child: switch (state.stage) {
            ImportStage.idle => _IdleView(
                onSelectFiles: () => ref
                    .read(backupImportControllerProvider.notifier)
                    .pickAndPreviewBackup(),
              ),
            ImportStage.parsing => _ParsingView(
                fileNames: state.selectedFileNames,
              ),
            ImportStage.previewReady => _PreviewView(
                state: state,
                onConfirm: () => ref
                    .read(backupImportControllerProvider.notifier)
                    .confirmImport(),
                onReset: () =>
                    ref.read(backupImportControllerProvider.notifier).reset(),
              ),
            ImportStage.importing => _ImportingView(
                progress: state.progress,
              ),
            ImportStage.completed => _CompletedView(
                report: state.report!,
                onImportAnother: () =>
                    ref.read(backupImportControllerProvider.notifier).reset(),
                onDone: () {
                  ref.read(backupImportControllerProvider.notifier).reset();
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go(AppRoutes.home);
                  }
                },
              ),
            ImportStage.failed => _FailedView(
                errorCode:
                    state.errorCode ?? BackupImportErrorCode.unexpectedError,
                errorSourceFile: state.errorSourceFile,
                onSelectOther: () {
                  final notifier =
                      ref.read(backupImportControllerProvider.notifier);
                  notifier.reset();
                  notifier.pickAndPreviewBackup();
                },
                onReset: () =>
                    ref.read(backupImportControllerProvider.notifier).reset(),
              ),
          },
        ),
      ),
    );
  }
}

class _IdleView extends StatelessWidget {
  const _IdleView({required this.onSelectFiles});

  final VoidCallback onSelectFiles;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.archive_outlined,
                  size: 40,
                  color: colorScheme.primary,
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.backupImportIntroTitle,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.backupImportIntroBody,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: onSelectFiles,
                  icon: const Icon(Icons.folder_open_outlined),
                  label: Text(l10n.backupImportSelectFilesButton),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const _SecurityNoticeCard(),
      ],
    );
  }
}

class _ParsingView extends StatelessWidget {
  const _ParsingView({required this.fileNames});

  final List<String> fileNames;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 20),
                  Text(
                    l10n.backupImportParsingTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.backupImportParsingBody,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (fileNames.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      fileNames.join(', '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewView extends StatelessWidget {
  const _PreviewView({
    required this.state,
    required this.onConfirm,
    required this.onReset,
  });

  final BackupImportState state;
  final VoidCallback onConfirm;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final preview = state.preview!;

    final sourceDisplay = preview.sourceName?.isNotEmpty == true
        ? preview.sourceName!
        : state.selectedFileNames.join(', ');

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.preview_outlined, color: colorScheme.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l10n.backupImportPreviewTitle,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (sourceDisplay.isNotEmpty)
                  _MetricRow(
                    label: l10n.backupImportSourceLabel,
                    value: sourceDisplay,
                  ),
                if (preview.exportVersion != null &&
                    preview.exportVersion!.isNotEmpty)
                  _MetricRow(
                    label: l10n.backupImportVersionLabel,
                    value: preview.exportVersion!,
                  ),
                const Divider(height: 24),
                _MetricRow(
                  label: l10n.backupImportProfilesLabel,
                  value: '${preview.profileCount}',
                ),
                _MetricRow(
                  label: l10n.backupImportCredentialsCountLabel,
                  value: '${preview.profilesWithCredentialsCount}',
                ),
                _MetricRow(
                  label: l10n.backupImportBookmarksLabel,
                  value: '${preview.bookmarkCount}',
                ),
                _MetricRow(
                  label: l10n.backupImportGlobalBlacklistLabel,
                  value: '${preview.globalBlacklistRuleCount}',
                ),
                _MetricRow(
                  label: l10n.backupImportProfileBlacklistLabel,
                  value: '${preview.profileBlacklistRuleCount}',
                ),
                _MetricRow(
                  label: l10n.backupImportSettingsLabel,
                  value: preview.hasSettings
                      ? l10n.backupImportYes
                      : l10n.backupImportNo,
                ),
                if (preview.favoriteTagCount > 0)
                  _MetricRow(
                    label: l10n.backupImportFavoriteTagsLabel,
                    value: '${preview.favoriteTagCount}',
                  ),
                if (preview.deferredSections.isNotEmpty)
                  _MetricRow(
                    label: l10n.backupImportDeferredSectionsLabel,
                    value: preview.deferredSections
                        .map((s) => _localizeSection(l10n, s))
                        .join(', '),
                  ),
                if (!preview.hasImportableData) ...[
                  const SizedBox(height: 12),
                  Text(
                    l10n.backupImportPreviewEmpty,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const _SecurityNoticeCard(),
        if (preview.warnings.isNotEmpty) ...[
          const SizedBox(height: 16),
          _WarningsCard(warnings: preview.warnings),
        ],
        if (preview.skippedItems.isNotEmpty) ...[
          const SizedBox(height: 16),
          _SkippedItemsCard(skippedItems: preview.skippedItems),
        ],
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: state.canConfirmImport ? onConfirm : null,
          icon: const Icon(Icons.download_done_outlined),
          label: Text(l10n.backupImportConfirmButton),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: onReset,
          icon: const Icon(Icons.refresh),
          label: Text(l10n.backupImportChooseAnotherButton),
        ),
      ],
    );
  }
}

class _ImportingView extends StatelessWidget {
  const _ImportingView({required this.progress});

  final ImportProgress? progress;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final currentProgress = progress;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.backupImportImportingTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  LinearProgressIndicator(value: currentProgress?.fraction),
                  if (currentProgress?.currentSection != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      l10n.backupImportProgressSection(
                        _localizeSection(
                            l10n, currentProgress!.currentSection!),
                      ),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (currentProgress != null &&
                      currentProgress.totalItems > 0) ...[
                    const SizedBox(height: 8),
                    Text(
                      l10n.backupImportProgressCount(
                        currentProgress.processedItems,
                        currentProgress.totalItems,
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompletedView extends StatelessWidget {
  const _CompletedView({
    required this.report,
    required this.onImportAnother,
    required this.onDone,
  });

  final ImportReport report;
  final VoidCallback onImportAnother;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final blacklistDuplicates = report.globalBlacklistRulesSkippedDuplicate +
        report.profileBlacklistRulesSkippedDuplicate;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 32,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.backupImportReportTitle,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n.backupImportReportSubtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                _MetricRow(
                  label: l10n.backupImportServersCreatedLabel,
                  value: l10n.backupImportServersCreatedValue(
                    report.serversCreated,
                    report.serversReused,
                  ),
                ),
                _MetricRow(
                  label: l10n.backupImportProfilesResultLabel,
                  value: l10n.backupImportProfilesResultValue(
                    report.profilesCreated,
                    report.profilesUpdated,
                    report.stubProfilesCreated,
                  ),
                ),
                _MetricRow(
                  label: l10n.backupImportCredentialsStoredLabel,
                  value: '${report.credentialsStored}',
                ),
                _MetricRow(
                  label: l10n.backupImportBookmarksResultLabel,
                  value: l10n.backupImportBookmarksResultValue(
                    report.bookmarksImported,
                    report.bookmarksSkippedDuplicate,
                  ),
                ),
                _MetricRow(
                  label: l10n.backupImportBlacklistsResultLabel,
                  value: l10n.backupImportBlacklistsResultValue(
                    report.totalBlacklistRulesImported,
                    blacklistDuplicates,
                  ),
                ),
                _MetricRow(
                  label: l10n.backupImportSettingsLabel,
                  value: report.settingsImported
                      ? l10n.backupImportYes
                      : l10n.backupImportNo,
                ),
                if (report.favoriteTagsImported > 0)
                  _MetricRow(
                    label: l10n.backupImportFavoriteTagsLabel,
                    value: '${report.favoriteTagsImported}',
                  ),
                if (report.favoriteTagsDeferred > 0)
                  _MetricRow(
                    label: l10n.backupImportFavoriteTagsDeferredLabel,
                    value: '${report.favoriteTagsDeferred}',
                  ),
                _MetricRow(
                  label: l10n.backupImportDurationLabel,
                  value: l10n.backupImportDurationMs(
                    report.duration.inMilliseconds,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (report.warnings.isNotEmpty) ...[
          const SizedBox(height: 16),
          _WarningsCard(warnings: report.warnings),
        ],
        if (report.skippedItems.isNotEmpty) ...[
          const SizedBox(height: 16),
          _SkippedItemsCard(skippedItems: report.skippedItems),
        ],
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: onDone,
          icon: const Icon(Icons.check),
          label: Text(l10n.backupImportDoneButton),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: onImportAnother,
          icon: const Icon(Icons.file_upload_outlined),
          label: Text(l10n.backupImportResetButton),
        ),
      ],
    );
  }
}

class _FailedView extends StatelessWidget {
  const _FailedView({
    required this.errorCode,
    required this.errorSourceFile,
    required this.onSelectOther,
    required this.onReset,
  });

  final BackupImportErrorCode errorCode;
  final String? errorSourceFile;
  final VoidCallback onSelectOther;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          color: colorScheme.errorContainer,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      color: colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l10n.errorGenericTitle,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  _localizeError(l10n, errorCode),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onErrorContainer,
                  ),
                ),
                if (errorSourceFile != null && errorSourceFile!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.backupImportErrorSourceFile(errorSourceFile!),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onErrorContainer,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: onSelectOther,
          icon: const Icon(Icons.folder_open_outlined),
          label: Text(l10n.backupImportChooseAnotherButton),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: onReset,
          child: Text(l10n.actionCancel),
        ),
      ],
    );
  }
}

class _SecurityNoticeCard extends StatelessWidget {
  const _SecurityNoticeCard();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      color: colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.verified_user_outlined,
              color: colorScheme.onSecondaryContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                l10n.backupImportSecurityNote,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSecondaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WarningsCard extends StatelessWidget {
  const _WarningsCard({required this.warnings});

  final List<ImportWarning> warnings;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      color: colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.warning_amber_outlined,
                  color: colorScheme.onTertiaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.backupImportWarningsTitle(warnings.length),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onTertiaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final warning in warnings) ...[
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '• ${_localizeWarning(l10n, warning)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onTertiaryContainer,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SkippedItemsCard extends StatelessWidget {
  const _SkippedItemsCard({required this.skippedItems});

  final List<ImportSkippedItem> skippedItems;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final grouped = <ImportSkipReason, int>{};
    for (final item in skippedItems) {
      grouped[item.reason] = (grouped[item.reason] ?? 0) + 1;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.info_outline,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.backupImportSkippedTitle(skippedItems.length),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final entry in grouped.entries)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '• ${l10n.backupImportSkippedItemSummary(_localizeSkipReason(l10n, entry.key), entry.value)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _localizeError(AppLocalizations l10n, BackupImportErrorCode code) {
  return switch (code) {
    BackupImportErrorCode.fileNotFound => l10n.backupErrorFileNotFound,
    BackupImportErrorCode.fileReadError => l10n.backupErrorFileRead,
    BackupImportErrorCode.emptyInput => l10n.backupErrorEmptyInput,
    BackupImportErrorCode.invalidZipArchive => l10n.backupErrorInvalidZip,
    BackupImportErrorCode.invalidJson => l10n.backupErrorInvalidJson,
    BackupImportErrorCode.unsupportedFileFormat =>
      l10n.backupErrorUnsupportedFormat,
    BackupImportErrorCode.storageFailure => l10n.backupErrorStorageFailure,
    BackupImportErrorCode.unexpectedError => l10n.backupErrorUnexpected,
  };
}

String _localizeSection(AppLocalizations l10n, BackupSectionKind section) {
  return switch (section) {
    BackupSectionKind.manifest => l10n.backupSectionManifest,
    BackupSectionKind.profiles => l10n.backupSectionProfiles,
    BackupSectionKind.bookmarks => l10n.backupSectionBookmarks,
    BackupSectionKind.blacklistedTags => l10n.backupSectionBlacklistedTags,
    BackupSectionKind.settings => l10n.backupSectionSettings,
    BackupSectionKind.favoriteTags => l10n.backupSectionFavoriteTags,
    BackupSectionKind.searchHistories => l10n.backupSectionSearchHistories,
    BackupSectionKind.downloads => l10n.backupSectionDownloads,
    BackupSectionKind.unknown => l10n.backupSectionUnknown,
  };
}

String _localizeWarning(AppLocalizations l10n, ImportWarning warning) {
  return switch (warning.code) {
    ImportWarningCode.trailingBytesRecovered =>
      l10n.backupWarningTrailingBytes(warning.byteCount ?? 0),
    ImportWarningCode.unknownBooruEngine =>
      l10n.backupWarningUnknownBooruEngine,
    ImportWarningCode.deferredSectionSkipped =>
      l10n.backupWarningDeferredSection(
        _localizeSection(l10n, warning.section ?? BackupSectionKind.unknown),
      ),
    ImportWarningCode.manifestEntryMissingInArchive =>
      l10n.backupWarningManifestMissingEntry,
    ImportWarningCode.manifestReportedExportFailure =>
      l10n.backupWarningManifestExportFailure,
    ImportWarningCode.postIdExtractedFromSourceUrl =>
      l10n.backupWarningPostIdFromSourceUrl(warning.count),
    ImportWarningCode.postIdFallbackToMd5 =>
      l10n.backupWarningPostIdFallbackMd5(warning.count),
    ImportWarningCode.profileStubAutoCreated =>
      l10n.backupWarningProfileStubAutoCreated(warning.count),
    ImportWarningCode.unsupportedSectionFile =>
      l10n.backupWarningUnsupportedSectionFile,
    ImportWarningCode.invalidRecordFieldFallback =>
      l10n.backupWarningInvalidRecordFieldFallback,
  };
}

String _localizeSkipReason(AppLocalizations l10n, ImportSkipReason reason) {
  return switch (reason) {
    ImportSkipReason.missingPostIdentity => l10n.backupSkipMissingPostIdentity,
    ImportSkipReason.malformedRecord => l10n.backupSkipMalformedRecord,
    ImportSkipReason.duplicateRecord => l10n.backupSkipDuplicateRecord,
    ImportSkipReason.emptyExpression => l10n.backupSkipEmptyExpression,
    ImportSkipReason.invalidUrl => l10n.backupSkipInvalidUrl,
    ImportSkipReason.unsupportedFileType => l10n.backupSkipUnsupportedFileType,
    ImportSkipReason.deferredForFutureStage =>
      l10n.backupSkipDeferredForFutureStage,
  };
}

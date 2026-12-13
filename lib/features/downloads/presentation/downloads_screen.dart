import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../core/network/booru_media_headers.dart';
import '../../../core/models/booru_api_type.dart';
import '../../settings/presentation/device_qa_labels.dart';
import 'filename_template_editor.dart';
import '../../settings/providers/settings_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/download_models.dart';
import '../providers/download_queue_provider.dart';

@immutable
class DownloadsLabels {
  const DownloadsLabels({
    required this.title,
    required this.active,
    required this.queued,
    required this.completed,
    required this.failed,
    required this.cancel,
    required this.retry,
    required this.clearCompleted,
    required this.settings,
    required this.subfolder,
    required this.perProfile,
    required this.filenameTemplate,
    required this.skipExisting,
    required this.wifiOnly,
    required this.sidecar,
    required this.save,
    required this.cancelSettings,
    required this.empty,
    required this.profile,
    required this.paused,
    required this.skippedExists,
    required this.cancelled,
    required this.none,
    required this.json,
    required this.txt,
    required this.wifiRequired,
    required this.insufficientSpace,
    required this.networkError,
    required this.storageError,
    required this.missingUrl,
  });
  final String title,
      active,
      queued,
      completed,
      failed,
      cancel,
      retry,
      clearCompleted,
      settings,
      subfolder,
      perProfile,
      filenameTemplate,
      skipExisting,
      wifiOnly,
      sidecar,
      save,
      cancelSettings,
      empty,
      profile,
      paused,
      skippedExists,
      cancelled,
      none,
      json,
      txt,
      wifiRequired,
      insufficientSpace,
      networkError,
      storageError,
      missingUrl;
}

class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key, required this.labels});
  final DownloadsLabels labels;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(downloadQueueControllerProvider);
    final controller = ref.read(downloadQueueControllerProvider.notifier);
    final active = state.tasks
        .where((t) => t.status == DownloadStatus.downloading)
        .toList();
    final queued = state.tasks
        .where((t) =>
            t.status == DownloadStatus.queued ||
            t.status == DownloadStatus.paused)
        .toList();
    final waiting =
        queued.where((t) => t.status == DownloadStatus.queued).length;
    final completed = state.tasks
        .where((t) =>
            t.status == DownloadStatus.completed ||
            t.status == DownloadStatus.skippedExists)
        .toList();
    final failed = state.tasks
        .where((t) =>
            t.status == DownloadStatus.failed ||
            t.status == DownloadStatus.cancelled)
        .toList();
    return Scaffold(
        appBar: AppBar(title: Text(labels.title), actions: [
          IconButton(
              tooltip: labels.settings,
              onPressed: () async {
                try {
                  final settings =
                      (await ref.read(kitsuSettingsControllerProvider.future))
                          .downloadSettings;
                  if (context.mounted) {
                    await _showSettings(context, ref, settings);
                  }
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(labels.storageError)));
                  }
                }
              },
              icon: const Icon(Icons.settings)),
          IconButton(
              tooltip: labels.clearCompleted,
              onPressed: controller.clearCompleted,
              icon: const Icon(Icons.delete_sweep))
        ]),
        body: SafeArea(
          bottom: false,
          child: state.tasks.isEmpty
              ? Center(child: Text(labels.empty))
              : Column(children: [
                  if (active.length + waiting > 1)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Text(
                          '${labels.active} ${active.length} \u00b7 ${labels.queued} $waiting',
                          style: Theme.of(context).textTheme.titleSmall),
                    ),
                  Expanded(
                      child: CustomScrollView(slivers: [
                    _section(context, ref, labels.active, active, controller),
                    _section(context, ref, labels.queued, queued, controller),
                    _section(
                        context, ref, labels.completed, completed, controller),
                    _section(context, ref, labels.failed, failed, controller),
                    const SliverToBoxAdapter(child: SizedBox(height: 108)),
                  ])),
                ]),
        ));
  }

  Widget _section(
    BuildContext context,
    WidgetRef ref,
    String title,
    List<DownloadTaskItem> tasks,
    DownloadQueueController controller,
  ) {
    return SliverList.builder(
      itemCount: tasks.isEmpty ? 0 : tasks.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(title,
                style: const TextStyle(fontWeight: FontWeight.bold)),
          );
        }
        final task = tasks[index - 1];
        final canCancel = task.status == DownloadStatus.downloading ||
            task.status == DownloadStatus.queued;
        final canRetry = task.status == DownloadStatus.failed ||
            task.status == DownloadStatus.cancelled ||
            task.status == DownloadStatus.paused;
        final canOpen = task.status == DownloadStatus.completed &&
            (task.savedUriOrPath?.isNotEmpty ?? false);
        return ListTile(
          key: ValueKey('download-${task.taskId}'),
          leading: _thumbnail(context, task),
          onTap: canOpen ? () => _openFile(context, ref, task) : null,
          title:
              Text(task.fileName, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${task.profileName} · ${_status(task.status)}'),
              if (task.errorCode != null)
                Text(
                    '${_error(task.errorCode!)}${task.httpStatusCode == null ? '' : ' (HTTP ${task.httpStatusCode})'}'),
              if (task.status == DownloadStatus.downloading)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: LinearProgressIndicator(
                    value:
                        task.totalBytes > 0 ? task.progress.clamp(0, 1) : null,
                  ),
                ),
            ],
          ),
          trailing: canCancel
              ? IconButton(
                  tooltip: labels.cancel,
                  onPressed: () => controller.cancelTask(task.taskId),
                  icon: const Icon(Icons.close))
              : canRetry
                  ? IconButton(
                      tooltip: labels.retry,
                      onPressed: () => controller.retryTask(task.taskId),
                      icon: const Icon(Icons.refresh))
                  : canOpen
                      ? IconButton(
                          tooltip: DeviceQaLabels.of(context).downloadsOpenFile,
                          onPressed: () => _openFile(context, ref, task),
                          icon: Icon(Icons.open_in_new_rounded,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              size: 20),
                        )
                      : null,
        );
      },
    );
  }

  Widget _thumbnail(BuildContext context, DownloadTaskItem task) {
    final colors = Theme.of(context).colorScheme;
    final url = task.thumbnailUrl;
    final fallback = ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(child: Icon(Icons.image_outlined, color: colors.onSurfaceVariant)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 56,
        height: 56,
        child: url == null || url.isEmpty
            ? fallback
            : CachedNetworkImage(
                imageUrl: url,
                httpHeaders: buildMediaRequestHeaders(
                  apiType: task.apiType ?? BooruApiType.unknown,
                  baseUrl: task.baseUrl,
                  mediaUrl: url,
                ),
                fit: BoxFit.cover,
                memCacheWidth: (56 * MediaQuery.devicePixelRatioOf(context)).ceil(),
                placeholder: (_, __) => fallback,
                errorWidget: (_, __, ___) => fallback,
              ),
      ),
    );
  }

  Future<void> _openFile(BuildContext context, WidgetRef ref, DownloadTaskItem task) async {
    final saved = task.savedUriOrPath;
    final uri = Uri.tryParse(saved ?? '');
    var opened = false;
    try {
      opened = await ref.read(mediaStoreBridgeProvider).openSavedFile(
        contentUri: uri?.scheme == 'content' ? saved : null,
        filePath: uri?.scheme == 'file' ? uri!.toFilePath() : saved,
        mimeType: task.savedMimeType,
      );
    } catch (_) {
      // Platform paths and exception details must not reach UI or logs.
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(DeviceQaLabels.of(context).downloadsCannotOpenFile),
      ));
    }
  }

  String _status(DownloadStatus status) => switch (status) {
        DownloadStatus.queued => labels.queued,
        DownloadStatus.downloading => labels.active,
        DownloadStatus.paused => labels.paused,
        DownloadStatus.completed => labels.completed,
        DownloadStatus.skippedExists => labels.skippedExists,
        DownloadStatus.cancelled => labels.cancelled,
        DownloadStatus.failed => labels.failed,
      };
  String _error(DownloadErrorCode code) => switch (code) {
        DownloadErrorCode.wifiRequired => labels.wifiRequired,
        DownloadErrorCode.insufficientSpace => labels.insufficientSpace,
        DownloadErrorCode.networkError => labels.networkError,
        DownloadErrorCode.storageError => labels.storageError,
        DownloadErrorCode.missingUrl => labels.missingUrl,
        DownloadErrorCode.cancelled => labels.cancelled,
      };

  Future<void> _showSettings(
      BuildContext context, WidgetRef ref, DownloadSettings settings) async {
    final folder = TextEditingController(text: settings.baseSubfolder);
    final template = TextEditingController(text: settings.filenameTemplate);
    var perProfile = settings.separateFolderPerProfile;
    var skip = settings.skipExisting;
    var wifi = settings.wifiOnly;
    var sidecar = settings.sidecarFormat;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                16, 16, 16, MediaQuery.viewInsetsOf(context).bottom + 16),
            child: ListView(
              shrinkWrap: true,
              children: [
                Text(labels.settings,
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                TextField(
                    controller: folder,
                    decoration: InputDecoration(labelText: labels.subfolder)),
                const SizedBox(height: 12),
                SwitchListTile(
                    title: Text(labels.perProfile),
                    value: perProfile,
                    onChanged: (v) => setState(() => perProfile = v)),
                const SizedBox(height: 12),
                FilenameTemplateEditor(
                    controller: template, label: labels.filenameTemplate),
                const SizedBox(height: 12),
                SwitchListTile(
                    title: Text(labels.skipExisting),
                    value: skip,
                    onChanged: (v) => setState(() => skip = v)),
                const SizedBox(height: 12),
                SwitchListTile(
                    title: Text(labels.wifiOnly),
                    value: wifi,
                    onChanged: (v) => setState(() => wifi = v)),
                const SizedBox(height: 12),
                DropdownButtonFormField<SidecarMetadataFormat>(
                  value: sidecar,
                  decoration: InputDecoration(labelText: labels.sidecar),
                  items: SidecarMetadataFormat.values
                      .map((f) => DropdownMenuItem(
                          value: f,
                          child: Text(switch (f) {
                            SidecarMetadataFormat.none => labels.none,
                            SidecarMetadataFormat.json => labels.json,
                            SidecarMetadataFormat.txt => labels.txt
                          })))
                      .toList(),
                  onChanged: (v) => setState(() => sidecar = v ?? sidecar),
                ),
                const SizedBox(height: 12),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Expanded(child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(labels.cancelSettings))),
                  const SizedBox(width: 12),
                  Expanded(child: FilledButton(
                    onPressed: () async {
                      final next = settings.copyWith(
                          baseSubfolder: folder.text,
                          separateFolderPerProfile: perProfile,
                          filenameTemplate: template.text,
                          skipExisting: skip,
                          wifiOnly: wifi,
                          sidecarFormat: sidecar);
                      try {
                        await ref
                            .read(kitsuSettingsControllerProvider.notifier)
                            .setDownloadSettings(next);
                        ref
                            .read(downloadQueueControllerProvider.notifier)
                            .updateSettings(next);
                        if (context.mounted) Navigator.pop(context);
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(labels.storageError)));
                        }
                      }
                    },
                    child: Text(labels.save),
                  )),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
    folder.dispose();
    template.dispose();
  }
}

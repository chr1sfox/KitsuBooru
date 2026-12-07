import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/models/models.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../feed/presentation/feed_labels.dart';
import '../models/booru_site_presets.dart';
import '../providers/profile_manager_provider.dart';
import 'profile_editor_dialog.dart';
import 'profile_editor_screen.dart';

class ProfilesManagerScreen extends ConsumerWidget {
  const ProfilesManagerScreen({super.key, required this.labels});
  final ProfilesLabels labels;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profiles = ref.watch(managedProfilesProvider);
    final servers = ref.watch(serversDaoProvider).watchAllServers();
    final settings = ref.watch(settingsDaoProvider).watchSettings();
    final manager = ref.read(profileManagerProvider);
    final strings = AppLocalizations.of(context);
    void editor({profile, BooruSitePreset? preset}) =>
        Navigator.of(context).push(MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (_) => ProfileEditorScreen(
                labels: labels, profile: profile, preset: preset)));
    return Scaffold(
      appBar: AppBar(title: Text(labels.title)),
      floatingActionButton: FloatingActionButton(
          onPressed: () => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              builder: (sheet) => SafeArea(
                      child: ListView(shrinkWrap: true, children: [
                    for (final p in booruSitePresets)
                      ListTile(
                          title: Text(p.name),
                          subtitle: Text(Uri.parse(p.baseUrl).host),
                          onTap: () {
                            Navigator.pop(sheet);
                            editor(preset: p);
                          }),
                    ListTile(
                        title: Text(labels.customSite),
                        onTap: () {
                          Navigator.pop(sheet);
                          editor();
                        }),
                    ListTile(
                        title: Text(strings.profileImportBoorusama),
                        onTap: () {
                          Navigator.pop(sheet);
                          context.push('/import');
                        })
                  ]))),
          child: const Icon(Icons.add)),
      body: profiles.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => Center(child: Text(labels.error)),
          data: (items) => StreamBuilder(
              stream: servers,
              builder: (context, serverSnapshot) => StreamBuilder(
                  stream: settings,
                  builder: (context, settingSnapshot) {
                    final all = serverSnapshot.data ?? [];
                    return ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final p = items[index];
                          final server =
                              all.where((s) => s.id == p.serverId).firstOrNull;
                          final active =
                              settingSnapshot.data?.activeProfileId == p.id;
                          final color = Theme.of(context).colorScheme;
                          int tagCount = 0;
                          try {
                            tagCount =
                                (jsonDecode(p.alwaysIncludeTagsJson ?? '[]')
                                        as List)
                                    .length;
                          } catch (_) {}
                          return Card(
                              color: color.surfaceContainerLow,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18),
                                  side: BorderSide(
                                      color: active
                                          ? color.primary
                                          : color.outlineVariant)),
                              child: InkWell(
                                  borderRadius: BorderRadius.circular(18),
                                  onTap: () => ref
                                      .read(settingsDaoProvider)
                                      .setActiveProfileId(p.id),
                                  child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            CircleAvatar(
                                                backgroundColor:
                                                    color.primaryContainer,
                                                child: Text(server == null
                                                    ? '?'
                                                    : engineLabel(
                                                            AppLocalizations.of(
                                                                context),
                                                            server.apiType)
                                                        .substring(0, 1))),
                                            const SizedBox(width: 12),
                                            Expanded(
                                                child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                  Text(p.name,
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .titleMedium
                                                          ?.copyWith(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .bold)),
                                                  Text(
                                                      server == null
                                                          ? ''
                                                          : Uri.tryParse(server
                                                                      .baseUrl)
                                                                  ?.host ??
                                                              server.baseUrl,
                                                      style: TextStyle(
                                                          color: color
                                                              .onSurfaceVariant)),
                                                  if (server?.apiUrl != null &&
                                                      Uri.tryParse(server!
                                                                  .apiUrl!)
                                                              ?.host !=
                                                          Uri.tryParse(server
                                                                  .baseUrl)
                                                              ?.host)
                                                    Text(
                                                        'API: ${Uri.tryParse(server.apiUrl!)?.host ?? ''}'),
                                                  Wrap(spacing: 6, children: [
                                                    if (server != null)
                                                      Chip(
                                                          label: Text(engineLabel(
                                                              AppLocalizations
                                                                  .of(context),
                                                              server.apiType))),
                                                    Chip(
                                                        label: Text(p
                                                                    .authType ==
                                                                AuthType
                                                                    .anonymous
                                                            ? strings
                                                                .authAnonymous
                                                            : switch (
                                                                p.authType) {
                                                                AuthType
                                                                      .apiKey =>
                                                                  strings
                                                                      .authApiKey,
                                                                AuthType
                                                                      .basic =>
                                                                  strings
                                                                      .authBasic,
                                                                AuthType
                                                                      .passHash =>
                                                                  strings
                                                                      .authPassHash,
                                                                AuthType
                                                                      .cookie =>
                                                                  strings
                                                                      .authCookie,
                                                                AuthType
                                                                      .oauth =>
                                                                  strings
                                                                      .authOauth,
                                                                AuthType
                                                                      .anonymous =>
                                                                  strings
                                                                      .authAnonymous,
                                                              })),
                                                    if (tagCount > 0)
                                                      Chip(
                                                          label: Text(
                                                              '${labels.tags}: $tagCount')),
                                                    if (active)
                                                      Chip(
                                                          label: Text(strings
                                                              .profileActive))
                                                  ])
                                                ])),
                                            IconButton(
                                                tooltip: labels.edit,
                                                onPressed: () =>
                                                    editor(profile: p),
                                                icon: const Icon(
                                                    Icons.edit_outlined)),
                                            PopupMenuButton<String>(
                                                onSelected: (action) async {
                                                  try {
                                                    if (action == 'duplicate') {
                                                      await manager
                                                          .duplicateProfile(
                                                              p.id);
                                                    }
                                                    if (action == 'delete') {
                                                      await manager
                                                          .deleteProfile(p.id);
                                                    }
                                                    if (action == 'test') {
                                                      final status = await manager
                                                          .testProfileConnection(
                                                              p.id);
                                                      if (context.mounted) {
                                                        ScaffoldMessenger.of(
                                                                context)
                                                            .showSnackBar(SnackBar(
                                                                content: Text(status ==
                                                                        ProfileConnectionStatus
                                                                            .success
                                                                    ? labels
                                                                        .success
                                                                    : labels
                                                                        .failure)));
                                                      }
                                                    }
                                                  } catch (_) {
                                                    if (context.mounted) {
                                                      ScaffoldMessenger.of(
                                                              context)
                                                          .showSnackBar(SnackBar(
                                                              content: Text(
                                                                  labels
                                                                      .error)));
                                                    }
                                                  }
                                                },
                                                itemBuilder: (_) => [
                                                      PopupMenuItem(
                                                          value: 'test',
                                                          child: Text(
                                                              labels.test)),
                                                      PopupMenuItem(
                                                          value: 'duplicate',
                                                          child: Text(labels
                                                              .duplicate)),
                                                      PopupMenuItem(
                                                          value: 'delete',
                                                          child: Text(
                                                              labels.delete))
                                                    ]),
                                          ]))));
                        });
                  }))),
    );
  }
}

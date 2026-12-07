import 'package:flutter/material.dart';
import '../../../core/database/kitsu_database.dart';
import 'bookmark_site_badge.dart';
import 'bookmarks_labels.dart';

class BookmarkFoldersBar extends StatelessWidget {
  const BookmarkFoldersBar(
      {super.key,
      required this.folders,
      required this.selectedFolderId,
      this.servers = const [],
      this.selectedServerId,
      this.serverBookmarkCounts = const {},
      required this.labels,
      required this.onSelect,
      this.onSelectServer,
      required this.onAdd,
      required this.onRename,
      required this.onDelete});

  final List<BookmarkFolder> folders;
  final int? selectedFolderId;
  final List<Server> servers;
  final int? selectedServerId;
  final Map<int, int> serverBookmarkCounts;
  final BookmarksLabels labels;
  final ValueChanged<int?> onSelect;
  final ValueChanged<int?>? onSelectServer;
  final VoidCallback onAdd;
  final ValueChanged<BookmarkFolder> onRename, onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selectedFolder =
        folders.where((folder) => folder.id == selectedFolderId).firstOrNull;
    final selectedServer =
        servers.where((server) => server.id == selectedServerId).firstOrNull;
    final name = selectedFolder?.name ?? labels.all;
    final isFiltered = selectedServer != null || selectedFolderId != null;
    return ActionChip(
      key: const Key('bookmark-folder-chip'),
      avatar: selectedServer == null
          ? Icon(Icons.layers_rounded, size: 18, color: colors.primary)
          : BookmarkSiteIcon(
              serverBaseUrl: selectedServer.baseUrl,
              apiType: selectedServer.apiType),
      label: Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis)),
        const SizedBox(width: 2),
        const Icon(Icons.keyboard_arrow_down_rounded, size: 16),
      ]),
      backgroundColor: isFiltered ? colors.secondaryContainer : null,
      side: isFiltered
          ? BorderSide(color: colors.primary.withOpacity(0.45))
          : null,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        useSafeArea: true,
        showDragHandle: true,
        isScrollControlled: true,
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.78),
        builder: (sheetContext) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(labels.sitesAndFolders,
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ),
              if (servers.length > 1 && onSelectServer != null) ...[
                _sectionHeading(context, Icons.layers_rounded, labels.server),
                _sectionCard(context, [
                  ListTile(
                    key: const Key('bookmark-server-chip-all'),
                    leading: const Icon(Icons.layers_rounded),
                    title: Text(labels.allSites),
                    selected: selectedServerId == null,
                    trailing: _siteTrailing(
                        selected: selectedServerId == null,
                        count: serverBookmarkCounts.isEmpty
                            ? null
                            : serverBookmarkCounts.values
                                .fold<int>(0, (total, count) => total + count)),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      onSelectServer!(null);
                    },
                  ),
                  for (final server in servers)
                    ListTile(
                      key: ValueKey('bookmark-server-chip-${server.id}'),
                      leading: BookmarkSiteIcon(
                          serverBaseUrl: server.baseUrl,
                          apiType: server.apiType),
                      title: Text(
                          bookmarkSiteName(server.baseUrl,
                              fallbackName: server.name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      selected: selectedServerId == server.id,
                      trailing: _siteTrailing(
                          selected: selectedServerId == server.id,
                          count: serverBookmarkCounts[server.id]),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        onSelectServer!(server.id);
                      },
                    ),
                ]),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
                child: Row(children: [
                  Expanded(
                      child: _sectionHeadingRow(
                          context, Icons.folder_outlined, labels.folders)),
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    key: const Key('bookmark-add-folder-button'),
                    style: FilledButton.styleFrom(
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.create_new_folder_outlined),
                    label: Text(labels.addFolder),
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      onAdd();
                    },
                  ),
                ]),
              ),
              _sectionCard(context, [
                ListTile(
                  key: const Key('bookmark-folder-option-all'),
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(labels.all),
                  selected: selectedFolderId == null,
                  trailing: selectedFolderId == null
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    onSelect(null);
                  },
                ),
                for (final folder in folders)
                  ListTile(
                    key: ValueKey('bookmark-folder-option-${folder.id}'),
                    leading: const Icon(Icons.folder_outlined),
                    title: Text(folder.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    selected: selectedFolderId == folder.id,
                    onTap: () {
                      Navigator.pop(sheetContext);
                      onSelect(folder.id);
                    },
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                          tooltip: labels.renameFolder,
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            onRename(folder);
                          }),
                      IconButton(
                          tooltip: labels.deleteFolder,
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            onDelete(folder);
                          }),
                    ]),
                  ),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionHeading(BuildContext context, IconData icon, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: _sectionHeadingRow(context, icon, title),
    );
  }

  Widget _sectionHeadingRow(BuildContext context, IconData icon, String title) {
    final theme = Theme.of(context);
    return Row(children: [
      Icon(icon, size: 20, color: theme.colorScheme.primary),
      const SizedBox(width: 8),
      Text(title, style: theme.textTheme.titleSmall),
    ]);
  }

  Widget _sectionCard(BuildContext context, List<Widget> children) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.outlineVariant.withOpacity(0.4))),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }

  Widget? _siteTrailing({required bool selected, int? count}) {
    if (count == null && !selected) return null;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (count != null) Text('$count'),
      if (count != null && selected) const SizedBox(width: 8),
      if (selected) const Icon(Icons.check_rounded),
    ]);
  }
}

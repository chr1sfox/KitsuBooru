import 'package:flutter/material.dart';
import '../../../core/database/kitsu_database.dart';
import 'bookmarks_labels.dart';
import 'bookmark_site_badge.dart';

/// Horizontal Boorusama-style quick site/server filter strip for bookmarks.
class BookmarkServersBar extends StatelessWidget {
  const BookmarkServersBar({
    super.key,
    required this.servers,
    required this.selectedServerId,
    required this.labels,
    required this.onSelect,
    this.bookmarkCounts = const {},
  });

  final List<Server> servers;
  final int? selectedServerId;
  final BookmarksLabels labels;
  final ValueChanged<int?> onSelect;
  final Map<int, int> bookmarkCounts;

  @override
  Widget build(BuildContext context) {
    if (servers.length <= 1) return const SizedBox.shrink();
    return SizedBox(
      height: 38,
      child: SingleChildScrollView(
        key: const Key('bookmark-servers-bar'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          children: [
            ChoiceChip(
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              key: const Key('bookmark-server-chip-all'),
              showCheckmark: false,
              label: Text(labels.all),
              selected: selectedServerId == null,
              onSelected: (_) => onSelect(null),
            ),
            for (final server in servers)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  key: ValueKey('bookmark-server-chip-${server.id}'),
                  showCheckmark: false,
                  label: Row(mainAxisSize: MainAxisSize.min, children: [
                    BookmarkSiteIcon(
                        serverBaseUrl: server.baseUrl, apiType: server.apiType),
                    const SizedBox(width: 6),
                    Text(_serverLabel(server)),
                  ]),
                  selected: selectedServerId == server.id,
                  onSelected: (selected) =>
                      onSelect(selected ? server.id : null),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _serverLabel(Server server) {
    final count = bookmarkCounts[server.id];
    final name = bookmarkSiteName(server.baseUrl, fallbackName: server.name);
    return count != null ? '$name ($count)' : name;
  }
}

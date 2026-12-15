import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../app/router/download_feedback.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../viewer/presentation/https_link.dart';

Future<void> copyPostLinks(BuildContext context, Iterable<String?> urls) async {
  final links = {
    for (final url in urls)
      if (httpsLink(url) case final link?) link.toString(),
  };
  final l = AppLocalizations.of(context);
  var message = l.viewerActionError;
  if (links.isNotEmpty) {
    try {
      await Clipboard.setData(ClipboardData(text: links.join('\n')));
      message = links.length == 1 ? l.linkCopied : l.linksCopied(links.length);
    } on PlatformException {
      message = l.viewerActionError;
    }
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..removeCurrentSnackBar()
    ..showSnackBar(SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        margin: collectionFeedbackMargin));
}

class SelectionActionBar extends StatelessWidget {
  const SelectionActionBar(
      {super.key,
      required this.count,
      required this.onSelectAll,
      required this.onClear,
      required this.onDownload,
      this.onBookmark,
      this.onCopyLinks,
      this.onMove,
      this.onDelete,
      this.downloadLabel,
      this.moveLabel,
      this.deleteLabel});
  final int count;
  final VoidCallback onSelectAll, onClear, onDownload;
  final VoidCallback? onBookmark, onCopyLinks, onMove, onDelete;
  final String? downloadLabel, moveLabel, deleteLabel;

  // The shell extends its body behind the dock, so padding includes the dock.
  static const height = 72.0;
  static double bottomInset(BuildContext context) =>
      MediaQuery.paddingOf(context).bottom + height;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    Widget action(IconData icon, String label, VoidCallback callback) =>
        IconButton(
          tooltip: label,
          onPressed: callback,
          constraints: const BoxConstraints.tightFor(width: 48, height: 48),
          icon: Icon(icon),
        );
    return Center(
        heightFactor: 1,
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Material(
                color: colors.surfaceContainerHighest,
                elevation: 4,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                    side: BorderSide(
                        color: colors.outlineVariant.withOpacity(.55))),
                clipBehavior: Clip.antiAlias,
                child: SizedBox(
                    height: 56,
                    child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Material(
                              color: colors.primaryContainer,
                              shape: const StadiumBorder(),
                              child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 6),
                                  child: Text(l.selectionCount(count),
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge
                                          ?.copyWith(
                                              color:
                                                  colors.onPrimaryContainer)))),
                          action(Icons.select_all, l.selectAll, onSelectAll),
                          action(Icons.clear, l.selectionClear, onClear),
                          if (onBookmark != null)
                            action(Icons.bookmark_add_outlined, l.bulkBookmark,
                                onBookmark!),
                          action(Icons.download_rounded,
                              downloadLabel ?? l.bulkDownload, onDownload),
                          if (onCopyLinks != null)
                            action(
                                Icons.link_rounded, l.copyLinks, onCopyLinks!),
                          if (onMove != null)
                            action(Icons.drive_file_move_outlined, moveLabel!,
                                onMove!),
                          if (onDelete != null)
                            action(
                                Icons.delete_outline, deleteLabel!, onDelete!),
                        ]))))));
  }
}

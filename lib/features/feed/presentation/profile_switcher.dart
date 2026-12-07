import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/router/app_router.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../search/search.dart';
import 'feed_labels.dart';

Future<void> showProfileSwitcher(BuildContext context) =>
    showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => const _ProfileSheet());

class _ProfileSheet extends ConsumerWidget {
  const _ProfileSheet();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final active = ref.watch(activeProfileProvider).valueOrNull;
    return SafeArea(
        child: ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .75),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(title: Text(l.profilesTitle)),
        Flexible(
            child: ref.watch(allProfilesWithServersProvider).when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => ListTile(
                    title: Text(l.errorStorage),
                    onTap: () =>
                        ref.invalidate(allProfilesWithServersProvider)),
                data: (profiles) => ListView(shrinkWrap: true, children: [
                      for (final item in profiles)
                        ListTile(
                          title: Text(item.profile.name),
                          subtitle: Text(item.server.name),
                          leading: Chip(
                              label: Text(engineLabel(l, item.server.apiType))),
                          trailing: active?.profile.id == item.profile.id
                              ? const Icon(Icons.check_rounded)
                              : null,
                          onTap: () async {
                            try {
                              await ref
                                  .read(activeProfileProvider.notifier)
                                  .switchProfile(item.profile.id);
                              if (context.mounted) Navigator.pop(context);
                            } catch (_) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(l.errorStorage)));
                              }
                            }
                          },
                        ),
                    ]))),
        ListTile(
            leading: const Icon(Icons.manage_accounts_rounded),
            title: Text(l.manageSitesProfiles),
            onTap: () {
              Navigator.pop(context);
              context.push(AppRoutes.profiles);
            }),
        ListTile(
            leading: const Icon(Icons.file_upload_rounded),
            title: Text(l.openBackupImport),
            onTap: () {
              Navigator.pop(context);
              context.push(AppRoutes.importBackup);
            }),
      ]),
    ));
  }
}

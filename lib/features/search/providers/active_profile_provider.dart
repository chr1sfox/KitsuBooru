import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../models/search_models.dart';
import '../utils/search_query_utils.dart';

final allProfilesWithServersProvider =
    StreamProvider<List<ProfileWithServer>>((ref) {
  final profiles = ref.watch(profilesDaoProvider).watchAllProfiles();
  final servers = ref.watch(serversDaoProvider).watchAllServers();
  late StreamController<List<ProfileWithServer>> controller;
  var currentProfiles = <dynamic>[];
  var currentServers = <dynamic>[];
  var profilesReady = false;
  var serversReady = false;
  void emit() {
    if (!profilesReady || !serversReady) return;
    final byId = {for (final server in currentServers) server.id: server};
    controller.add([
      for (final profile in currentProfiles)
        if (byId[profile.serverId] != null)
          ProfileWithServer(
              profile: profile,
              server: byId[profile.serverId],
              alwaysIncludeTags:
                  parseAlwaysIncludeTags(profile.alwaysIncludeTagsJson))
    ]);
  }

  late StreamSubscription<dynamic> p;
  late StreamSubscription<dynamic> s;
  controller = StreamController(onListen: () {
    p = profiles.listen((value) {
      currentProfiles = value;
      profilesReady = true;
      emit();
    }, onError: controller.addError);
    s = servers.listen((value) {
      currentServers = value;
      serversReady = true;
      emit();
    }, onError: controller.addError);
  }, onCancel: () async {
    await Future.wait([p.cancel(), s.cancel()]);
  });
  return controller.stream;
});

final activeProfileProvider =
    AsyncNotifierProvider<ActiveProfileController, ProfileWithServer?>(
        ActiveProfileController.new);

class ActiveProfileController extends AsyncNotifier<ProfileWithServer?> {
  @override
  Future<ProfileWithServer?> build() async {
    final profiles = await ref.watch(allProfilesWithServersProvider.future);
    final settings = await ref.watch(_settingsProvider.future);
    for (final profile in profiles) {
      if (profile.profile.id == settings.activeProfileId) return profile;
    }
    return profiles.isEmpty ? null : profiles.first;
  }

  Future<void> switchProfile(int profileId) async {
    final profile =
        await ref.read(profilesDaoProvider).getProfileById(profileId);
    if (profile == null) throw ArgumentError.value(profileId, 'profileId');
    await ref.read(settingsDaoProvider).setActiveProfileId(profileId);
  }
}

final _settingsProvider =
    StreamProvider((ref) => ref.watch(settingsDaoProvider).watchSettings());

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/kitsu_database.dart';
import '../../../core/models/models.dart';
import '../../../core/providers/core_providers.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../feed/presentation/feed_labels.dart';
import '../../settings/models/kitsu_settings_models.dart';
import '../../settings/providers/settings_providers.dart';
import '../models/booru_site_presets.dart';
import '../providers/profile_manager_provider.dart';
import '../utils/booru_engine_detector.dart';
import 'profile_editor_dialog.dart';

class ProfileEditorScreen extends ConsumerStatefulWidget {
  const ProfileEditorScreen(
      {super.key, required this.labels, this.profile, this.preset});
  final ProfilesLabels labels;
  final Profile? profile;
  final BooruSitePreset? preset;
  @override
  ConsumerState<ProfileEditorScreen> createState() => _EditorState();
}

class _EditorState extends ConsumerState<ProfileEditorScreen> {
  final name = TextEditingController(),
      url = TextEditingController(),
      api = TextEditingController(),
      login = TextEditingController(),
      secret = TextEditingController(),
      tag = TextEditingController();
  final tags = <String>[];
  BooruSitePreset? preset;
  String? autoFilledName;
  BooruApiType engine = BooruApiType.danbooru;
  AuthType auth = AuthType.anonymous;
  FeedLayoutType? layout;
  int? columns;
  ProfileCredentials? savedCredentials;
  Server? _originalServer;
  bool secretEdited = false;
  bool obscure = true,
      busy = false,
      clear = false,
      loading = false,
      detecting = false;
  String? diagnostic;
  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    preset = widget.preset ?? (p == null ? booruSitePresets.first : null);
    if (p == null) {
      name.text = preset?.name ?? '';
      autoFilledName = preset?.name;
      url.text = preset?.baseUrl ?? '';
      engine = preset?.apiType ?? engine;
    } else {
      name.text = p.name;
      auth = p.authType;
      try {
        tags.addAll((jsonDecode(p.alwaysIncludeTagsJson ?? '[]') as List)
            .whereType<String>());
      } catch (_) {}
      final overrides =
          SettingsOverrideLayer.fromJsonString(p.customSettingsJson);
      layout = overrides.feed.layoutType;
      columns = overrides.feed.columnCount;
      loading = true;
      _load(p);
    }
  }

  Future<void> _load(Profile p) async {
    try {
      final server =
          await ref.read(serversDaoProvider).getServerById(p.serverId);
      final credentials =
          await ref.read(profileManagerProvider).loadProfileCredentials(p.id);
      if (!mounted) return;
      setState(() {
        _originalServer = server;
        url.text = server?.baseUrl ?? '';
        api.text = server?.apiUrl ?? '';
        engine = server?.apiType ?? engine;
        savedCredentials = credentials;
        login.text = credentials?.login ?? '';
        secret.text = savedSecret(auth);
        loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          diagnostic = widget.labels.error;
        });
      }
    }
  }

  @override
  void dispose() {
    savedCredentials = null;
    for (final c in [name, url, api, login, secret, tag]) {
      c.dispose();
    }
    super.dispose();
  }

  List<AuthType> get allowed => switch (engine) {
        BooruApiType.danbooru => [
            AuthType.anonymous,
            AuthType.apiKey,
            AuthType.basic,
            AuthType.cookie
          ],
        BooruApiType.gelbooru || BooruApiType.gelbooruV2 => [
            AuthType.anonymous,
            AuthType.apiKey,
            AuthType.cookie
          ],
        BooruApiType.e621 => [
            AuthType.anonymous,
            AuthType.apiKey,
            AuthType.basic
          ],
        BooruApiType.moebooru => [
            AuthType.anonymous,
            AuthType.passHash,
            AuthType.cookie
          ],
        BooruApiType.sankaku => [
            AuthType.anonymous,
            AuthType.basic,
            AuthType.oauth
          ],
        BooruApiType.shimmie2 => [AuthType.anonymous, AuthType.cookie],
        _ => [AuthType.anonymous],
      };
  String authLabel(AuthType a) {
    final l = AppLocalizations.of(context);
    return switch (a) {
      AuthType.anonymous => l.authAnonymous,
      AuthType.apiKey => l.authApiKey,
      AuthType.basic => l.authBasic,
      AuthType.passHash => l.authPassHash,
      AuthType.oauth => l.authOauth,
      AuthType.cookie => l.authCookie
    };
  }

  String savedSecret(AuthType type) =>
      switch (type) {
        AuthType.apiKey => savedCredentials?.apiKey,
        AuthType.basic => savedCredentials?.password,
        AuthType.passHash => savedCredentials?.passHash,
        AuthType.cookie => savedCredentials?.cookie,
        AuthType.oauth => savedCredentials?.oauthAccessToken,
        AuthType.anonymous => null,
      } ??
      '';

  void changeAuth(AuthType type) {
    if (!secretEdited && !clear) secret.text = savedSecret(type);
    auth = type;
    obscure = true;
  }

  void onSiteUrlChanged(String value) {
    final detected = detectBooruEngineLocally(value);
    if (detected == null) return;
    if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(value.trim())) {
      url.value = TextEditingValue(
        text: detected.normalizedBaseUrl,
        selection:
            TextSelection.collapsed(offset: detected.normalizedBaseUrl.length),
      );
    }
    setState(() {
      final canReplaceName = name.text.trim().isEmpty ||
          (autoFilledName != null && name.text == autoFilledName);
      engine = detected.apiType;
      if (!allowed.contains(auth)) changeAuth(AuthType.anonymous);
      if (api.text.trim().isEmpty && detected.suggestedApiUrl != null) {
        api.text = detected.suggestedApiUrl!;
      }
      if (canReplaceName) {
        name.text = detected.suggestedName;
        autoFilledName = detected.suggestedName;
      }
    });
  }

  Future<void> autoDetectEngine() async {
    final strings = AppLocalizations.of(context);
    setState(() => detecting = true);
    try {
      final detected = detectBooruEngineLocally(url.text);
      final type = detected?.apiType ?? await probeBooruEngineForUrl(url.text);
      if (!mounted) return;
      if (type != null) {
        setState(() {
          engine = type;
          if (!allowed.contains(auth)) changeAuth(AuthType.anonymous);
        });
      }
      final message = type == null
          ? strings.profileAutoDetectNotFound
          : strings.profileAutoDetectFound(engineLabel(strings, type));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(strings.profileAutoDetectFailed),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ));
      }
    } finally {
      if (mounted) setState(() => detecting = false);
    }
  }

  void clearCredentials(bool value) {
    clear = value;
    if (clear) {
      secret.clear();
      secretEdited = false;
    } else if (!secretEdited) {
      secret.text = savedSecret(auth);
    }
    obscure = true;
  }

  ProfileCredentials? credentials() {
    final changedLogin = login.text != (savedCredentials?.login ?? '');
    final changedAuth =
        auth != (widget.profile?.authType ?? AuthType.anonymous);
    final changedSecret = secret.text != savedSecret(auth);
    if (!clear && !changedLogin && !changedSecret && !changedAuth) return null;
    // A blank secret keeps the saved value unless clearing was requested.
    final value = auth == AuthType.anonymous ||
            secret.text.isEmpty ||
            (!clear && !changedSecret && !changedAuth)
        ? null
        : secret.text;
    if (clear && value == null) return null;
    return ProfileCredentials(
        login: clear || changedLogin ? login.text : null,
        apiKey: auth == AuthType.apiKey ? value : null,
        password: auth == AuthType.basic ? value : null,
        passHash: auth == AuthType.passHash ? value : null,
        cookie: auth == AuthType.cookie ? value : null,
        oauthAccessToken: auth == AuthType.oauth ? value : null);
  }

  Future<void> save() async {
    setState(() => busy = true);
    try {
      final m = ref.read(profileManagerProvider);
      final int id;
      if (widget.profile == null) {
        id = await m.createProfile(
            baseUrl: url.text,
            apiUrl: api.text,
            apiType: engine,
            name: name.text,
            authType: auth,
            credentials: credentials(),
            alwaysIncludeTags: tags);
      } else {
        id = widget.profile!.id;
        final server = _originalServer;
        if (server == null) throw StateError('Missing site');
        if (widget.profile!.secureStorageKey != null &&
            ProfileManager.changesOrigin(server, url.text, api.text)) {
          final l = AppLocalizations.of(context);
          final accepted = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                      title: Text(l.profileClearSavedCredentials),
                      content: Text(l.profileOriginWarning),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: Text(l.actionCancel)),
                        FilledButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: Text(l.actionSave)),
                      ]));
          if (!mounted || accepted != true) return;
        }
        await m.updateProfile(
            profileId: id,
            name: name.text,
            baseUrl: url.text,
            apiUrl: api.text,
            apiType: engine,
            authType: auth,
            credentials: credentials(),
            keepExistingCredentials: !clear,
            alwaysIncludeTags: tags);
      }
      await ref.read(settingsOverrideStoreProvider).updateProfile(id, (old) {
        final feed = old.feed.toJson();
        if (layout == null) {
          feed.remove('layoutType');
        } else {
          feed['layoutType'] = layout!.name;
        }
        if (columns == null) {
          feed.remove('columnCount');
        } else {
          feed['columnCount'] = columns;
        }
        return SettingsOverrideLayer(
            feed: FeedSettingsOverrides.fromJson(feed),
            viewer: old.viewer,
            download: old.download);
      });
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(widget.labels.error)));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget card(List<Widget> children) => Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: 14),
              children[i],
            ],
          ])));
  @override
  Widget build(BuildContext context) {
    final l = widget.labels;
    final strings = AppLocalizations.of(context);
    return DefaultTabController(
        length: 3,
        child: Scaffold(
            appBar: AppBar(
                leading: const CloseButton(),
                title: Text(widget.profile == null ? l.add : l.edit),
                actions: [
                  TextButton(
                      onPressed: busy || loading ? null : save,
                      child: Text(l.save))
                ],
                bottom: TabBar(isScrollable: true, tabs: [
                  Tab(text: strings.profileSiteAndAuth),
                  Tab(text: strings.profileSearchAndContent),
                  Tab(text: strings.profileDisplay)
                ])),
            body: loading
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(children: [
                    ListView(padding: const EdgeInsets.all(12), children: [
                      card([
                        if (widget.profile == null)
                          DropdownButtonFormField<BooruSitePreset?>(
                              value: preset,
                              decoration: InputDecoration(labelText: l.site),
                              items: [
                                for (final p in booruSitePresets)
                                  DropdownMenuItem(
                                      value: p, child: Text(p.name)),
                                DropdownMenuItem(
                                    value: null, child: Text(l.customSite))
                              ],
                              onChanged: (p) => setState(() {
                                    preset = p;
                                    if (p != null) {
                                      name.text = p.name;
                                      autoFilledName = p.name;
                                      url.text = p.baseUrl;
                                      engine = p.apiType;
                                      changeAuth(AuthType.anonymous);
                                    }
                                  })),
                        TextField(
                            controller: name,
                            decoration: InputDecoration(labelText: l.name)),
                        TextField(
                            controller: url,
                            keyboardType: TextInputType.url,
                            onChanged: onSiteUrlChanged,
                            decoration: InputDecoration(
                                labelText: strings.profileSiteUrl,
                                suffixIcon: IconButton(
                                  tooltip: strings.profileAutoDetectEngine,
                                  onPressed:
                                      detecting ? null : autoDetectEngine,
                                  icon: detecting
                                      ? const SizedBox.square(
                                          dimension: 20,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2))
                                      : const Icon(Icons.auto_fix_high_rounded),
                                ))),
                        TextField(
                            controller: api,
                            keyboardType: TextInputType.url,
                            decoration: InputDecoration(
                                labelText: strings.profileApiUrlOptional)),
                        DropdownButtonFormField<BooruApiType>(
                            value: engine,
                            decoration: InputDecoration(labelText: l.engine),
                            items: [
                              for (final e in BooruApiType.values
                                  .where((e) => e != BooruApiType.unknown))
                                DropdownMenuItem(
                                    value: e,
                                    child: Text(engineLabel(
                                        AppLocalizations.of(context), e)))
                            ],
                            onChanged: (v) => setState(() {
                                  engine = v!;
                                  if (!allowed.contains(auth)) {
                                    changeAuth(AuthType.anonymous);
                                  }
                                })),
                      ]),
                      card([
                        DropdownButtonFormField<AuthType>(
                            value: allowed.contains(auth)
                                ? auth
                                : AuthType.anonymous,
                            decoration: InputDecoration(labelText: l.auth),
                            items: [
                              for (final a in allowed)
                                DropdownMenuItem(
                                    value: a, child: Text(authLabel(a)))
                            ],
                            onChanged: (v) => setState(() => changeAuth(v!))),
                        if (savedCredentials?.isNotEmpty == true)
                          CheckboxListTile(
                              value: clear,
                              onChanged: (v) =>
                                  setState(() => clearCredentials(v!)),
                              title: Text(strings.profileClearSavedCredentials),
                              subtitle: Text(strings.profileKeepSecretHint)),
                        if (auth != AuthType.anonymous) ...[
                          if (auth != AuthType.cookie && auth != AuthType.oauth)
                            TextField(
                                controller: login,
                                decoration: InputDecoration(
                                    labelText: engine ==
                                                BooruApiType.gelbooru ||
                                            engine == BooruApiType.gelbooruV2
                                        ? strings.profileUserId
                                        : engine == BooruApiType.danbooru ||
                                                engine == BooruApiType.e621
                                            ? strings.profileUsername
                                            : l.login)),
                          TextField(
                              controller: secret,
                              onChanged: (_) => secretEdited = true,
                              autocorrect: false,
                              enableSuggestions: false,
                              obscureText: obscure,
                              decoration: InputDecoration(
                                  labelText: switch (auth) {
                                    AuthType.apiKey => strings.authApiKey,
                                    AuthType.passHash => strings.authPassHash,
                                    AuthType.cookie => strings.authCookie,
                                    AuthType.oauth => strings.authOauth,
                                    _ => strings.profilePassword
                                  },
                                  suffixIcon: IconButton(
                                      tooltip: obscure ? l.show : l.hide,
                                      icon: Icon(obscure
                                          ? Icons.visibility
                                          : Icons.visibility_off),
                                      onPressed: () =>
                                          setState(() => obscure = !obscure)))),
                          if (engine == BooruApiType.sankaku &&
                              auth == AuthType.basic)
                            Text(strings.profileSankakuTokenHint),
                        ],
                      ]),
                      if (widget.profile != null)
                        card([
                          OutlinedButton.icon(
                              onPressed: busy
                                  ? null
                                  : () async {
                                      final watch = Stopwatch()..start();
                                      setState(() =>
                                          diagnostic = strings.profileTesting);
                                      final result = await ref
                                          .read(profileManagerProvider)
                                          .testProfileConnection(
                                              widget.profile!.id);
                                      if (mounted) {
                                        setState(() => diagnostic =
                                            '${result == ProfileConnectionStatus.success ? l.success : l.failure} • ${watch.elapsedMilliseconds} ms');
                                      }
                                    },
                              icon: const Icon(Icons.network_check),
                              label: Text(l.test)),
                          if (diagnostic != null) Text(diagnostic!),
                          Text(strings.profileTestsSavedProfile)
                        ]),
                    ]),
                    ListView(padding: const EdgeInsets.all(12), children: [
                      card([
                        Text(l.tags),
                        Wrap(spacing: 8, children: [
                          for (final t in tags)
                            InputChip(
                                label: Text(t),
                                onDeleted: () => setState(() => tags.remove(t)))
                        ]),
                        TextField(
                            controller: tag,
                            decoration: InputDecoration(
                                labelText: strings.profileAddTags,
                                suffixIcon: IconButton(
                                    icon: const Icon(Icons.add),
                                    onPressed: addTags)),
                            onSubmitted: (_) => addTags())
                      ])
                    ]),
                    ListenableBuilder(
                        listenable: url,
                        builder: (_, __) => Consumer(builder: _displayTab)),
                  ])));
  }

  Widget _displayTab(BuildContext context, WidgetRef ref, Widget? child) {
    final strings = AppLocalizations.of(context);
    final settings = ref.watch(kitsuSettingsControllerProvider);
    final servers = ref.watch(managedServersProvider);
    if (settings.hasError || servers.hasError) {
      return Center(child: Text(strings.errorStorage));
    }
    final global = settings.valueOrNull?.feedConfig;
    final sites = servers.valueOrNull;
    if (global == null || sites == null) {
      return const Center(child: CircularProgressIndicator());
    }

    // Preview the site that saving the current URL will select. A sole
    // profile keeps its server row when moving to a previously unused URL.
    String? normalized;
    try {
      normalized = ProfileManager.normalizeUrl(url.text);
    } on ArgumentError {
      // The URL may still be incomplete while creating a profile.
    }
    var site = sites.where((s) => s.baseUrl == normalized).firstOrNull;
    final previous = widget.profile?.serverId;
    if (site == null && previous != null) {
      final profiles = ref.watch(managedProfilesProvider);
      if (profiles.hasError) return Center(child: Text(strings.errorStorage));
      if (!profiles.hasValue) {
        return const Center(child: CircularProgressIndicator());
      }
      if (profiles.requireValue.where((p) => p.serverId == previous).length ==
          1) {
        site = sites.where((s) => s.id == previous).firstOrNull;
      }
    }
    final layer = SettingsOverrideLayer.fromServer(site);
    final defaults = const SettingsInheritanceResolver()
        .resolveFeed(global: global, server: layer);
    String inheritedLabel(FeedSettingField field, String value) =>
        layer.feed.isOverridden(field)
            ? strings.profileUseSite(value)
            : strings.profileUseGlobal(value);
    String layoutLabel(FeedLayoutType v) => v == FeedLayoutType.masonry
        ? strings.settingsMasonry
        : strings.settingsGrid;
    return ListView(padding: const EdgeInsets.all(12), children: [
      card([
        DropdownButtonFormField<FeedLayoutType?>(
            isExpanded: true,
            isDense: false,
            itemHeight: null,
            value: layout,
            decoration: InputDecoration(labelText: strings.profileFeedLayout),
            items: [
              DropdownMenuItem(
                  value: null,
                  child: Text(inheritedLabel(FeedSettingField.layoutType,
                      layoutLabel(defaults.layoutType)))),
              for (final v in FeedLayoutType.values)
                DropdownMenuItem(value: v, child: Text(layoutLabel(v)))
            ],
            onChanged: (v) => setState(() => layout = v)),
        DropdownButtonFormField<int?>(
            isExpanded: true,
            isDense: false,
            itemHeight: null,
            value: columns,
            decoration: InputDecoration(labelText: strings.profileColumns),
            items: [
              DropdownMenuItem(
                  value: null,
                  child: Text(inheritedLabel(FeedSettingField.columnCount,
                      defaults.columnCount.toString()))),
              for (final v in [2, 3, 4])
                DropdownMenuItem(value: v, child: Text('$v'))
            ],
            onChanged: (v) => setState(() => columns = v)),
      ])
    ]);
  }

  void addTags() {
    setState(() {
      for (final t
          in tag.text.split(RegExp(r'\s+')).where((t) => t.isNotEmpty)) {
        if (!tags.contains(t)) tags.add(t);
      }
      tag.clear();
    });
  }
}

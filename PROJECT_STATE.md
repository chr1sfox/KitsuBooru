# PROJECT_STATE.md — Living State of Kitsu

> **Purpose:** Single source of truth for the current implementation status so any AI agent can resume work accurately without chat history. Reconcile against actual source code and `git status` / `git log` at the start of every session.

- **Last Updated:** 2026-12-12
- **Current Release:** **`1.0.0-rc.3+3`** (Security Hardening, Audited Argon2id Cryptography, Fail-Closed PIN Lock & Android System Recovery, Optional Argon2id + AES-256-GCM Encrypted Backups, Recent Apps Privacy Screen, Push-Based Tag Navigation Stack & Persistent Tag Category Cache).
- **Application ID / Package:** `com.kitsubooru.kitsu` (`kitsu`, Android-only)
- **Toolchain:** Flutter `3.24.3` (stable), Dart `3.5.3`
- **Git Remote Status:** `https://github.com/chr1sfox/KitsuBooru` (`main` branch; never `git push` without explicit user confirmation)

---

### Local fixes for RC4 testing (2026-12-12)

- Profile display menus show the site or global value for each field. Feed and Settings reset buttons preview the value that will apply. A site-wide reset still requires confirmation.
- Regression tests cover the 3 → 2 → 4 column sequence, nested bookmark toggles, filtered bookmark refresh, swipe history, tag gestures, hidden pages, raw search text, sorted pagination, reduced motion and scroll compensation in both grid layouts.
- Profile origin changes require a fresh sign-in when credentials were saved. Download attempts resolve current credentials, retries reload policy, and App Lock handles either completion order for external dialogs.
- Android 14+ supplies light and dark Material color roles through the existing channel. On Android 12–13 neutral swatches select the monochrome fallback. The system palette is refreshed on resume.
- Flutter analysis reported no issues and all 1,050 tests passed in the RC4 working tree, including Russian profile labels on a 360-pixel-wide screen and the two-step reset from profile to site to global settings. The signed release APK was installed in place over version code 4 via ADB and its SHA-256 matched the local build. Manual UI verification, including Monochrome on a device with that style selected, is pending. No remote release or tag has been created.

### Nothing Phone 2 verification and sorting fixes (2026-12-11, working tree after `78bcad7`)

- Partially cached posts keep **Sorting tags... / Show unsorted** until category loading finishes; fully categorized posts render immediately. Verification appears only after loading ends with unresolved tags.
- The visible, user-initiated Android WebView permits HTTPS CDN resources and standard `data:`/`blob:` subresources, while blocking unsafe schemes, cleartext, and external main-frame navigation. Main-frame HTTPS navigation stays under the configured site (including its subdomains) or the Cloudflare challenge host. System-bar/cutout insets protect the toolbar on Android 14/15.
- Done accepts a clean original post on the bare/www host with a nonempty OS WebView User-Agent, even without cookies. Cookies from the current/target/root URLs are deduplicated and the native browser jar is scrubbed before returning; the retained session lives exclusively in secure storage. Read-only inspection returns all sidebar categories and optional Statistics rating; it never clicks or solves challenges.
- Public post HTML uses the stored browser identity or the device's default WebView User-Agent (cached in memory), browser Accept/Accept-Language headers, and at most two manually validated HTTPS bare/www redirects. API keys/user IDs stay out of HTML URLs; exact-host profile auth and foreign-domain protections remain enforced. Verification cookies are limited to the configured site's bare/www HTML endpoint.
- Verified post metadata immediately seeds the persistent server cache, viewer memory/current post and bookmarked metadata. Complete sidebar results need no subsequent Dart request, avoiding dependence on Dart's TLS fingerprint for that post. Synthetic regressions cover 160 tags without a parser cap, cookie-free sessions, unsafe redirects, and loading/banner behavior.
- Final verification: `C:\src\flutter\bin\flutter.bat analyze` exit `0`, **No issues found! (ran in 30.7s)**; requested Gelbooru/viewer/secure-store/bookmarks selection exit `0`, **256/256 passed** (`00:40 +256: All tests passed!`); `flutter test test/core/network/` exit `0`, **38/38 passed**; JBR-backed `android/gradlew.bat --no-daemon :app:compileDebugKotlin` exit `0`, **BUILD SUCCESSFUL in 4m 24s** (existing `saveFormData`/Gradle deprecation warnings); `git diff --check` exit `0`. No temporary command logs were created. Full suite and Nothing Phone 2 rendering/challenge completion were not rerun. No commit or push.

### Viewer sorting, manual site verification & bookmark ratings (2026-12-11, baseline `78bcad7`)

- The baseline info sheet showed **Show unsorted** only while all tags were unknown, exposing partially cached posts before sorting finished; the working-tree fix above reconciles this device-reported behavior.
- The baseline native WebView restricted all resources to the exact host, required cookies for completion and disabled all HTML redirects. The working-tree fix above replaces those restrictions while keeping visible manual challenge interaction, secure session storage, and the Settings cleanup control. No CAPTCHA automation or bypass.
- Bookmark ratings accept full names, engine-specific short codes and legacy metadata fields. Boorusama imports retain available ratings; opening info recovers missing ratings through HTML Statistics or post lookup and merges them into bookmark metadata without losing categories.
- Final verification: `C:\src\flutter\bin\flutter.bat gen-l10n` exit `0`; `flutter analyze` exit `0`, **No issues found! (ran in 4.6s)**; requested Gelbooru/viewer/secure-store/bookmarks/Boorusama-parser selection exit `0`, **256/256 passed** (`00:21 +256: All tests passed!`); `git diff --check` exit `0`. Removed temporary verification logs. Full suite and live-device verification were not rerun; no commit or push.

## 1. Completed Milestones & Commits

### Stage 1 — Foundation, Database, Security & Boorusama Import
| Commit | Scope | Summary |
|---|---|---|
| `a91ded1` | Project Scaffold & Security | Initialized Flutter Android app (`com.kitsubooru.kitsu`), dependencies, `.gitignore`, Android security configs (`allowBackup="false"`, `fullBackupContent="false"`, `data_extraction_rules.xml`, `network_security_config.xml`), Material 3 warm fox-orange theme (`Light`/`Dark`/`AMOLED`), `go_router`, `en`/`ru` l10n (`synthetic-package: false`). |
| `ea96b3f` | Database, Models & Security | Implemented domain enums/models (`BooruApiType`, `AuthType`, `BlacklistScope`, `ProfileCredentials`), `SecureCredentialStore` (`FlutterSecureCredentialStore` + `InMemorySecureCredentialStore`), Drift `KitsuDatabase` (schema v1, 9 tables, 6 DAOs, `PRAGMA foreign_keys = ON`), `ProfileRepository`, and Riverpod `core_providers.dart`. |
| `dc3f4ff` | Boorusama 4.6.3 Importer | Implemented read-only `.zip` / `.json` Boorusama 4.6.3 parser (`tolerantJsonDecode`, `extractBookmarkPostId`, `Isolate.run`), transactional batched `BoorusamaBackupImporter` (with compensating SQLite + `SecureCredentialStore` rollback), `BackupImportController` (`backupImportControllerProvider`), and synthetic test suites. |
| `3b9b2b9` | `/import` UI & Localization | Wired `/import` (`lib/app/screens/backup_import_screen.dart`) to `backupImportControllerProvider` across all stages (`idle`, `parsing`, `previewReady`, `importing`, `completed`, `failed`), completed `en`/`ru` ARB strings, narrowed `.gitignore` backup rules, and expanded widget tests. |
| `98ca566` | Cross-Agent Docs | Added `AGENTS.md`, `PROJECT_SPEC.md`, `PROJECT_STATE.md`, `CHANGELOG.md`, and `README.md` reconciled against Stage 1 code and checks. |

### Stage 1.5 — Importer & Database Hardening
| Commit | Scope | Summary |
|---|---|---|
| `b3da72f` | Multi-File Import & Isolate | Switched multi-file import `sourceName` to locale-neutral formatting and ensured off-main-thread `Isolate` parsing. |
| `1198c9d` | Import & DAO Hardening | Scoped `sourceProfileId` matching to `(serverId, sourceProfileId)` (`ProfilesDao.getProfileByServerAndSourceProfileId`), preventing cross-server profile collisions and credential overwrites; rewrote `tolerantJsonDecodeBytes` with raw-byte root scanning (`_findRootJsonEndByteIndex`) and strict UTF-8 decoding (`allowMalformed: false`) on the recovered prefix; wrapped `BookmarksDao.insertBookmarkOrIgnore` and `insertBookmarksBatchIgnore` in transactions for atomic count deltas. |

### Stage 2 — Network Layer, All 8 Booru Adapters, Gelbooru Fix & Sankaku Fix
| Commit | Scope | Summary |
|---|---|---|
| `3445de1` | Network Layer & Adapter Contracts | Added `lib/core/network/` (`KitsuHttpClient`, `DomainScopedAuthInterceptor`, `RetryInterceptor`, `SafeLogSanitizer`, `KitsuNetworkException`) and `lib/core/booru/` (`BooruAdapter`, `BooruCapabilities`, `BooruPost`, `BooruTagSuggestion`, `FeedPageRequest`, `FeedPageResult`, `RefreshedPostMedia`, `BooruSiteContext`, `BooruAdapterRegistry`). |
| `834f098` | Core Booru Adapters + Gelbooru Fix | Implemented `DanbooruAdapter`, `GelbooruAdapter` (0.2.5 + V2/Rule34) with mandatory `GelbooruCursorPaginator` ID-cursor fix, `E621Adapter`, and `MoebooruAdapter` in `lib/features/booru_adapters/`. |
| `050886e` | Sankaku Fix, Zerochan, Shimmie2 & Registry | Implemented `SankakuAdapter` (v2 keyset API + `/auth/token` refresh into `SecureCredentialStore`), mandatory `SankakuMediaRefreshService` CDN refresh service, `ZerochanAdapter`, `Shimmie2Adapter` (+ `Shimmie2XmlParser`), and Riverpod wiring for all 8 engines (`booru_adapter_providers.dart`). |
| `cb572ca` | Anonymous Auth Guard Hardening | Enforced `siteContext.authType == AuthType.anonymous` guard in `buildSankakuScopedAuthConfig`, `ZerochanAdapter.buildScopedAuthConfig`, `Shimmie2Adapter.buildScopedAuthConfig`, and `SankakuAdapter.validateCredentials` (+3 regression tests). |
| `49f47b7` | Gelbooru Bounds & `rawMinPostId` Hardening | Fixed `GelbooruCursorPaginator._rewriteTagsWithUpperBound` to preserve intersected `constraints.inclusiveLowerBound` regardless of `id:<N`/`id:>M`/`id:M..N` tag ordering, and guarded positive `id > 0` for `rawMinPostId` across core adapters (+3 regression tests). |

---

### Stage 3 — Feed, Search, Blacklists & Profile Switching (Completed)

| Commit | Scope | Summary |
|---|---|---|
| `b5bbe51` | Stage 2 follow-up | Sankaku token/cache/cancellation and Gelbooru cursor hardening. |
| `e99fc4a` | Blacklists | Three-level evaluator, unique hidden counts, scoped reactive rules, import/export. |
| `3ab9fe4` | Search & profiles | Raw tag query utilities, debounced autocomplete, active profile state. |
| `c98ba2b` | Feed foundation | Riverpod feed controller, RAM/ImageCache budgets, session persistence. |
| `baeb4d7` | Stage 3 UI | Masonry/grid feed, search/rating/sort controls, blacklist manager, profile switcher, English/Russian labels. |

### Stage 4 — Viewer, Bookmarks/Folders & Downloads (Completed)

| Commit | Scope | Summary |
|---|---|---|
| `18ae7db` | Brand & dependencies | Adaptive fox launcher icon; video_player, share_plus, url_launcher, connectivity_plus. |
| `5c629bf` | Stage 4 integration | Fullscreen viewer, paginated bookmarks/folders, streamed download queue and native storage bridge, routes and callbacks, complete en/ru labels and regression tests. |
| `cf157b1` | Stage 3/4 docs | Reconciled `PROJECT_STATE.md`, `CHANGELOG.md`, and `README.md`. |

### Stage 5 — Android Build, Live Fixes, Profiles, Settings & UI Declutter (Completed)

| Commit | Scope | Summary |
|---|---|---|
| `5bf8600` | Android Gradle/SDK 36 | Upgraded Android toolchain to Gradle `8.13`, AGP `8.13.2`, Kotlin `2.3.10`, Java 17 bytecode, `minSdk 23`, SDK 36 + Flutter 3.24 `compileSdkVersion` bridge; first real-device debug APK built and launched on a physical Android device with 0 startup crashes. |
| `3f1a67b` | Live Sankaku/Gelbooru & CDN Headers | Switched `defaultSankakuApiBaseUrl` from blocked `capi-v2.sankakucomplex.com` (403) to live `sankakuapi.com` (200); added `BooruMediaHeaders` (`User-Agent` + HTTPS-origin `Referer`, zero credentials); upgraded `http://` Gelbooru/Rule34 media URLs to `https://`. |
| `3fc94e5` | Profile & Server Manager | Built 1-tap presets for all 8 engines + custom URL, profile create/edit/duplicate/delete, SecureStorage-only credential editor, and live `validateCredentials` connection test (`lib/features/profiles/`). |
| `ab39d9f` | Stage 5 Settings & Cache | Built persisted `KitsuAppPreferences` (Drift `AppSettings`), `SettingsInheritanceResolver` (`Profile > Server > Global` + reset), `StorageCacheService` (clear image/disk cache without touching DB/Keystore), and Material 3 `SettingsScreen` (`lib/features/settings/`). |
| `e216bdd` | UI Declutter, Bottom Nav & Wiring | Added 4-tab `StatefulShellRoute.indexedStack` `NavigationBar` (`Feed`/`Bookmarks`/`Downloads`/`Settings`), replaced cramped 4-row Feed chrome with a sleek single-row search header + unified Filter/Display sheet, hid 0-hidden blacklist pill, added primary "Add Site" button on Welcome screen alongside Boorusama import, wired `BooruMediaHeaders` across Feed/Viewer/Bookmarks, connected live persisted theme/palette/locale/feed/viewer/download settings, and completed `en`/`ru` l10n (`flutter gen-l10n`). |
| `398c016` | Stage 5 Docs Sync | Reconciled `PROJECT_STATE.md` and `CHANGELOG.md` for Stage 5 completion. |
| `2b49069` | Stage 5.5 Cross-Review & Real-Device UX Fixes | Fixed all 9 Stage 3–5 cross-review findings (download CDN headers + proactive/1x Sankaku refresh, stale Sankaku OAuth token clearing on credential edits, live Feed adapter refresh on auth edit, bookmark `rating`/`score`/`isAnimated`/`isVideo` persistence, numeric `postId` bookmark sorting, manual Sankaku retry window reset, contiguous session snapshot + cursor, anchor-aware RAM trimming) plus real-device UX fixes (zero Welcome flash on cold start, inline scrollable Feed footer replacing pinned `Load more`, fresh cold-start feed load preserving query/sort/rating, non-destructive refresh error banner with non-secret HTTP status codes, 1-tap Site/Server chip strip + live Drift `tableUpdates` reactivity in Bookmarks, and reusable Boorusama-style `showTagSearchComposer` with multi-tag & `-tag` chips in both Feed and Bookmarks). |
| `0710d58` | Stage 5.5 Docs Sync | Reconciled `PROJECT_STATE.md` and `CHANGELOG.md` for Stage 5.5 fixes. |
| `72340c2` | Stage 6.1 Material You, MD3 Settings, Profiles Redesign & Downloads Fix | Added native Android 12+ Material You wallpaper colors (`com.kitsubooru.kitsu/dynamic_color` in `MainActivity.kt` + `DynamicColorService` + AMOLED tinted container surfaces); fixed MD3 Switch animation hitch via synchronous optimistic updates in `KitsuSettingsController` + `.select()` theme isolation in `KitsuApp`; grouped Settings into elevated Material 3 cards with tinted leading badges; redesigned Profile Manager cards (showing domain/host, engine badge, auth status, tag count, active pill) + fullscreen 3-tab Boorusama-style `ProfileEditorScreen` (pre-loaded SecureStorage login, URL/API/engine editing with shared-server protection, tag chips, per-profile overrides); fixed broken Android downloads (`http://` -> `https://` upgrade, `originalUrl` fallback, URL-based extension + AVIF/MKV/M4V/AVI MIME detection, strict `Images`/`Movies`/`Downloads` MediaStore routing, Sankaku refreshed filename/MIME update, VPN-over-Wi-Fi detection, SnackBar feedback + HTTP code display); extended Boorusama backup mapping (`theme`, `defaultListedTags`, `imageDetaisQuality`, `pageMode`) and synced `en`/`ru` l10n. |
| `04d8c63` | Stage 6.1 Docs Sync | Reconciled `PROJECT_STATE.md` and `CHANGELOG.md` for Stage 6.1. |
| `53960c1` | Stage 6.2 Danbooru CDN 403 Fix, Masked Secret Reveal, Download Notifications & Engine Auto-Detect | Switched `BooruMediaHeaders` to genuine `Kitsu/0.1 (Android)` UA (fixing live Cloudflare 403 on `cdn.donmai.us`); preloaded saved secrets masked in `ProfileEditorScreen` with eye-icon reveal + 14 px field / 12 px card spacing + OAuth preservation on unchanged saves; added native Android download progress/completion/failure notifications (`POST_NOTIFICATIONS` + `MainActivity.kt` channel + `DownloadNotificationService` opening saved `content://` URI); added instant local + read-only HTTPS live Booru engine auto-detection (`BooruEngineDetector`) in `ProfileEditorScreen` (**474/474 tests passed**, `flutter analyze` 0 issues). |
| `316732f` | Stage 6.2 Docs Sync | Reconciled `PROJECT_STATE.md` and `CHANGELOG.md` for Stage 6.2. |
| `2a218cd` | Stage 6.3 Real-Device QA Polish (12 items) | Enabled true Android Edge-to-Edge (`WindowCompat.setDecorFitsSystemWindows(false)`, transparent system nav bar, dynamic `SystemUiOverlayStyle`); unified Settings palette controls (Material You + single swatch strip); added clickable variable chips, presets & live preview in Filename Template editor; added `NsfwBlurMode` (`off`/`explicitOnly`/`questionableAndExplicit`) with `NsfwBlurOverlay` in Feed & Bookmarks; fixed Feed thumbnail sharpness (`PostGridCard` using `sampleUrl` + fallback + live `ViewerQuality` wiring); updated `showTagSearchComposer` with `useRootNavigator: true` and compact Boorusama-style suggestions; added site badge icons + `http:// -> https://` + accurate per-server headers on Bookmarks; added `sample -> original -> preview` fallback & non-secret error reason in `ViewerMediaPage`, `0:12 / 1:05` timestamps in `ViewerVideoPlayer`, unclipped drag-handle + categorized `Wrap` tag chips + inline related-post thumbnail carousel in `ViewerInfoSheet`; added Downloads thumbnail previews, tap-to-open saved files (`ACTION_VIEW`), and Android SAF custom folder picker (`ACTION_OPEN_DOCUMENT_TREE`) (**489/489 tests passed**, `flutter analyze` 0 issues, Kotlin compile exit 0). |
| `0c3c857` | Stage 6.3 Docs Sync | Reconciled `PROJECT_STATE.md` and `CHANGELOG.md` for Stage 6.3. |
| `a92f86c` | Stage 6.4 Gelbooru Tag Categories, Info Link Buttons, Bookmark Favicons & Kitsu Native Backup | Added `TagCategoryResolver` + Gelbooru DAPI `s=tag` lookup with LRU cache so Gelbooru/Rule34 tags categorize into Artist/Character/Copyright/General/Meta in `ViewerInfoSheet`; replaced raw URL text wall with sleek clickable Post & Source link buttons; added `BookmarkSiteBadge` with real HTTPS site favicons + readable site names (`Gelbooru`, `Danbooru`, `Safebooru`, `Rule34`, `Sankaku`, etc.) on Bookmarks tiles and server chips; implemented full native Kitsu Backup Export & Import (`.kitsu.zip` with servers, profiles, bookmarks, folders, blacklists, settings, opt-in credentials off by default, device-SAF stripping, compensating rollback) wired into `/kitsu-backup` and Settings (**508/508 tests passed**, `flutter analyze` 0 issues). |
| `3d0f814` | Stage 6.4 Docs Sync | Reconciled `PROJECT_STATE.md` and `CHANGELOG.md` for Stage 6.4. |
| `62a6a79` | Stage 6.5 Crisp Bookmarks, Enter Search, Blacklist Import/Split & Material 3 Expressive Shell | Reordered `BookmarkScreenTile` to prefer sharp `sampleUrl` over blurry `thumbnailUrl` with 14 px corners; made keyboard Enter/Search in `showTagSearchComposer` immediately submit combined tags; polished `ViewerInfoSheet` related thumbnails (dark scrim + `#postId`, removed duplicate top child-posts button) and glass capsule bottom action dock in `FullscreenViewerScreen`; redesigned `BlacklistScreen` in elevated Material 3 cards with explicit Import/Export (text/clipboard/TXT/Boorusama JSON) and smart space-separated tag split (OR vs AND + one-tap split on existing multi-tag rules); shortened Feed hidden-posts pill to compact `Hidden: N` / `Скрыто: N`; rebuilt Feed Filters & Display sheet with `ChoiceChip`/`SegmentedButton` cards matching `SettingsScreen`, sleek 14 px Feed cards, and a Floating Capsule Bottom Dock in `app_router.dart` (100% pure Material vector icons, zero emojis; **520/520 tests passed**, `flutter analyze` 0 issues). |
| `0eb40fb` | Stage 6.5 Docs Sync | Reconciled `PROJECT_STATE.md` and `CHANGELOG.md` for Stage 6.5. |
| `4a90d6a` | Stage 6.6 Bookmarks Masonry, Aspect Ratio Fix, Collapsing Header & Frosted Floating Dock | Removed square `memCacheHeight` distortion in `BookmarkScreenTile` (preserving true image aspect ratios); switched `BookmarksScreen` to `CustomScrollView` + `SliverMasonryGrid.count` matching Feed's `FeedViewConfig` layout/columns/spacing with a compact floating auto-hiding sliver header (keeping selection bar pinned during multi-select); enabled `extendBody: true` and `BackdropFilter` frosted glass on `_NavigationShell`'s Floating Dock with 104–108 px bottom scroll clearance across Feed, Bookmarks, Downloads, and Settings (**522/522 tests passed**, `flutter analyze` 0 issues). |
| `7295bbb` | Stage 6.7 Auto-Hide Dock & Feed Header, Clean Bookmarks Header, Oldest Sort, Blacklist UX & Outlined Inputs | Added scroll-driven auto-hide (`UserScrollNotification` + `AnimatedSlide`) to the Floating Capsule Dock in `app_router.dart` and floating collapsing `SliverAppBar` to `FeedScreen`; restored `PostSortOrder.oldest` sort chip; added `useRootNavigator: true` across Feed/Bookmarks/ProfileSwitcher modal sheets so the dock never overlaps sheets; unified Bookmarks header to match Feed with short readable site names in `BookmarkServersBar`; fixed Blacklist `SegmentedButton` text shrink (`showSelectedIcon: false`) and clearer scope target label; fixed overlapping floating labels on filled inputs globally in `KitsuTheme.inputDecorationTheme` (**525/525 tests passed**, `flutter analyze` 0 issues). |
| `eab3ef9` | Stage 6.8 Single-Row Feed-Twin Bookmarks Header, Unified Sites & Folders Sheet & Blacklist Scope Clarity | Replaced the 2-row Bookmarks header with a single Feed-twin row (`ConstrainedBox` site-icon + folder-name pill + `Expanded` 44 px search pill + badged tune icon), eliminated duplicate "All" controls and awkward gaps, upgraded `BookmarkFoldersBar` into a Material 3 Expressive **Sites & Folders** bottom sheet (with favicons, per-site counts, folder CRUD, and compatible profile-filter preservation), and added clear localized subtitles for all three Blacklist scopes (**529/529 tests passed**, `flutter analyze` 0 issues). |
| `1775916` | Stage 6.9 Bookmarks Sheet/Filters Polish, Downloads Sheet Safe-Area & Notification Filenames | Fixed vertical title squeezing in the Sites & Folders sheet caused by full-width `FilledButtonTheme` (full-width sheet title + compact add-folder button beside Folders); removed redundant Profile/Server dropdowns from Bookmarks Filters sheet and redesigned it with M3 Expressive Sort chips + Blacklist switch; fixed inverted default `applyBlacklist` red badge indicator; fixed Download Settings bottom sheet (`useRootNavigator`, `useSafeArea`, `showDragHandle`, bounded height, visible Cancel/Save buttons under `KitsuTheme`); added rendered filename (and percentage) to Android download progress/completion/failure notifications without leaking URLs/secrets (**533/533 tests passed**, `flutter analyze` 0 issues). |
| `544300b` | Stage 6.10 Recent Search Tags, Viewer Tag Action Sheet & Floating Pill Toasts | Added persistent `RecentSearchTagsController` (`AppSettings.searchSettingsJson`, max 20 deduplicated raw tags, backed up automatically) and rendered clickable Recent Tags chips with individual delete & clear-all inside `showTagSearchComposer`; replaced the slow fixed-position `showMenu` and wrong `Поиск правил` label in `ViewerInfoSheet` with a crisp Material 3 bottom action sheet showing the raw tag header and localized `Search tag` / `Искать тег` (plus fixed em-dash mojibake); configured floating translucent pill `SnackBarThemeData` and elevated download-queued toast (`bottom: 88`) hovering cleanly above both the Floating Capsule Dock and FullscreenViewer bottom controls (**544/544 tests passed**, `flutter analyze` 0 issues). |
| `44ab84e` | Stage 7.1 Background Downloads Foreground Service & Separate Site Account Blacklist Layer | Added native Android `DownloadForegroundService` (`dataSync` + bounded partial `WakeLock`) wired via `syncBackgroundService` from `DownloadQueueController` so queued/active downloads keep running when minimized or screen-locked and stop automatically when idle; fixed corrupted Cyrillic notification channel names in `MainActivity.kt` and bumped `ndkVersion = "27.0.12077973"`; added `AccountBlacklistResolver` for `DanbooruAdapter` (`/profile.json`) and `E621Adapter` (`/users/me.json`), persisted cached non-secret account rules & toggle separately in `Profile.customSettingsJson` (leaving Kitsu local `Blacklists`/`BlacklistRules` tables untouched), layered them into `EffectiveBlacklistEngine` with negative synthetic IDs, and added a dedicated Material 3 **Site account blacklist** card with sync & rule preview in `BlacklistScreen` (**566/566 tests passed**, `flutter analyze` 0 issues). |
| `e26821f` | Stage 7.2 Boorusama-Style Gestures, Smart Home Tab & Unified Kitsu/Boorusama Backup | Added persisted gesture preferences (`FeedLongPressAction`: `select`/`bookmark`/`download`/`info`; `FeedBookmarkButtonMode`: `always`/`bookmarkedOnly`/`hidden`; `ViewerLongPressAction`: `none`/`bookmark`/`download`/`info`) in `KitsuAppPreferences`, a Material 3 **Gestures** section in `SettingsScreen`, haptic + toast feedback across Feed & FullscreenViewer, and a `Select posts` action in Feed's Filters sheet; added smart Home tab tap (scroll-to-top) and double-tap (reset active search tags & return to main feed) via `feedNavCommandProvider`; unified Kitsu (`.kitsu.zip`) and Boorusama (`.zip`/`.json`) backup restore/import into a single auto-detecting `KitsuBackupScreen` (distinguishing archives via manifest `format` field) and consolidated Settings into one **Backup & Import** row (**589/589 tests passed**, `flutter analyze` 0 issues). |
| `55fd335` | Stage 7.3 Bookmarks Scroll Preservation, GIF/Video Badges & Compact Video Controls | Fixed Bookmarks jumping to top (`offset = 0`) on background DB updates/viewer bookmark toggles by making `BookmarksController._reload()` perform atomic in-place reloads preserving loaded page count (never emitting `entries: []`) alongside a persistent `ScrollController` in `BookmarksScreen`; added crisp dark-scrim `GIF`/`Video`/`Anim` badges with URL-extension fallback in both `BookmarkScreenTile` and `PostGridCard`; redesigned `ViewerVideoPlayer` controls into a single vertically centered row (`play`, `mute`, `position`, compact `Slider`, `duration`) offset by `MediaQuery.paddingOf(context).bottom + 84` cleanly above the viewer bottom capsule (**599/599 tests passed**, `flutter analyze` 0 issues). |
| `30d78e7` | Stage 7.4 Video/GIF Auto-Play, Video Loading Poster & Sankaku Zero-Flicker / Links Fix | Fixed `ViewerMediaSource.chainForPost` so videos and GIFs play immediately in default `ViewerQuality.sample` (without requiring a manual tap on Original) and never silently fall back to static JPG previews on video error; added `posterUrl` and a translucent `Loading video...` / `Загрузка видео…` pill in `ViewerVideoPlayer` while initializing/buffering; fixed Sankaku grid flicker and video-as-image errors by excluding `.mp4`/`.webm` and placeholder URLs from `CachedNetworkImage`, preferring standard image formats over `.avif`, proactively refreshing expired Sankaku signed URLs before requesting them, publishing bookmark media + entry updates atomically in one state emit, and normalizing Sankaku post web links to `/posts/<id>` (**611/611 tests passed**, `flutter analyze` 0 issues). |
| `7bcd238` | Stage 7.5 Sankaku OAuth Recovery, CDN Anti-Hotlink Referer Fix & Clean Unavailable Tile UI | Fixed `SankakuAdapter` to run coalesced `_ensureAuthenticated()` and 1-time 401/expired-token `_withAuthRecovery()` across `fetchPosts`, `fetchPostById`, `autocompleteTags`, and `validateCredentials` (fixing bookmarks failing anonymously after password updates); mapped `redirect_to_signup: true` posts with null URLs to `RefreshedPostMedia(requiresAuth: true)` -> `SankakuMediaResolutionStatus.authRequired` instead of falsely marking them deleted; switched Sankaku CDN media `Referer` in `buildMediaRequestHeaders` from `https://chan.sankakucomplex.com/` (which triggered the 16 KB Sankaku hotlink banner / 302 redirect) to verified `https://sankaku.app/`; cleared `SankakuMediaRefreshService` and `BookmarksController` media states on profile credential updates and evicted stale post cache keys on explicit Retry; redesigned `BookmarkScreenTile`'s unavailable/error overlay into a full-card soft M3 surface keeping `BookmarkSiteBadge` anchored at the bottom alongside a compact circular Retry pill (**647/647 tests passed**, `flutter analyze` 0 issues). |
| `060fc7b` | Stage 7.6 Sankaku `Api-Version: 2` Hash URLs, Multi-Adapter Auth Hardening & Human-Readable Storage Sizes | Added `Api-Version: 2` header on Sankaku `GET /posts/keyset` and `GET /posts/<id>` so Feed and refreshed bookmarks receive canonical 11-character alphanumeric hash IDs (fixing "content not found" errors on legacy numeric post links), propagated & persisted upgraded `sourceUrl` in-place via `BookmarksDao.updateCachedUrls` and `SankakuMediaRefreshService`, and added bounded on-demand legacy-link resolution in `FullscreenViewerScreen` (Open / Copy / Share / Info); hardened `DanbooruAdapter`, `GelbooruAdapter`, and `MoebooruAdapter` `buildAuthConfig` to strictly isolate `AuthType.cookie` from leftover Basic/`api_key`/`password_hash` credentials and updated authenticated `MoebooruAdapter.validateCredentials` to verify against `/dmail.json` instead of public `/post.json`; added `formatStorageBytes` with localized `en`/`ru` `B`/`KB`/`MB`/`GB` (`Б`/`КБ`/`МБ`/`ГБ`) units in Settings Data & Storage (**667/667 tests passed**, `flutter analyze` 0 issues). |
| `4dcfa04` | Stage 7.7 Configurable LRU Disk Cache Limit, Orphan File Sweep & Expanded RAM Limits | Added persisted `maxDiskCacheBytes` (default `512 MB`, options `256 MB / 512 MB / 1 GB / 2 GB / 4 GB`) in `KitsuAppPreferences` and `StorageCacheService.enforceDiskCacheLimit()` (strictly scoped LRU byte-size pruning of `libCachedImageData` with 90% target hysteresis, automatically enforced on app startup, pause, and limit changes); updated `StorageCacheService.clearImageCaches()` to also sweep orphaned image cache files not tracked by `DefaultCacheManager`'s metadata index; expanded Settings RAM cache limit options up to `512 MB` (`32 / 80 / 160 / 256 / 512 MB`), clarified disk vs RAM labels in `en`/`ru`, and added tap-to-refresh on the disk cache size tile (**669/669 tests passed**, `flutter analyze` 0 issues). |
| `6b01b4d` | Stage 7.8 Settings Chevron Alignment & Bookmark Tag Categorization (All Category-Capable Engines) | Unified `contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 6)` across all `ListTile`s in `SettingsScreen` (eliminating the 8 px horizontal chevron jitter caused by mixed explicit `end: 16` vs M3 default `end: 24`, and styling NSFW blur subtitle with the same tonal pill); extended `FullscreenViewerScreen` tag category lookup beyond Gelbooru/Rule34 so uncategorized Danbooru, e621, and Sankaku bookmarks automatically fetch & cache Artist/Character/Copyright/Species/Meta/General categories via `fetchPostById` in `ViewerInfoSheet` with case-insensitive lookup (**671/671 tests passed**, `flutter analyze` 0 issues). |
| `43e210d` | Stage 8.1 Favorite Tags & Boorusama Favorite-Tag Import | Added `FavoriteTagsController` persisting up to 200 ordered, whitespace-normalized, case-insensitively deduplicated favorite tags/queries inside `AppSettings.searchSettingsJson` (preserving `recentTags` and native `.kitsu.zip` backup round-trip without schema migration), wired Favorites section + star toggle in `showTagSearchComposer` and `ViewerInfoSheet`, and activated Boorusama `favorite_tags.json` import with idempotent merge (**741/741 tests passed**). |
| `Stage 8.2` | Pools / Comics / Series (Danbooru, e621, Moebooru) | Added `BooruPool`, `PoolPageResult`, and `PoolCapableAdapter` verified against live Danbooru (`/pools.json`), e621 (`/pools.json` + `post.pools`), and Moebooru (`/pool.json`, `/pool/show.json`, `/post.json?api_version=2&include_pools=1`) contracts; built Material 3 searchable `/pools` browser (`PoolsScreen`, accessible from Feed Filters & Display sheet on pool-capable sites) and clickable Pool cards inside `ViewerInfoSheet`, opening ordered comic/series pages directly into `FullscreenViewerScreen` starting at page 1 (**761/761 tests passed**, `flutter analyze` 0 issues). |
| `Stage 8.3` | Privacy Controls (`FLAG_SECURE` + PIN / Biometric App Lock) | Switched Android `MainActivity` to `FlutterFragmentActivity` with `androidx.biometric:biometric:1.1.0` and `com.kitsubooru.kitsu/privacy` channel (`setFlagSecure`, `canCheckBiometrics`, `authenticateBiometric`); added PIN lock service, non-secret privacy preferences, Material 3 `PrivacyLockOverlay` & `PinSetupDialog`, Settings Privacy section, and cold-start/background lifecycle locking in `KitsuApp` (**761/761 tests passed**, `flutter analyze` 0 issues). |
| `b6046dd` | Block A — Library Cryptography & Argon2id | Removed all hand-rolled SHA-256/HMAC/PBKDF2 code from `AppLockService` and replaced with audited `package:cryptography` (`2.9.0`): Argon2id (`19 MiB`, `t=2`, `p=1`, versioned `v:2` JSON format) running in `Isolate.run`, CSPRNG 16B salt, library `Pbkdf2(Hmac.sha256())` verification for legacy `v:1` PINs with transparent auto-migration to Argon2id on successful unlock. |
| `9bb539a` | Block B — PIN Lock Hardening & Android Recovery | Added persistent escalating PIN lockout backoff (`kitsu.privacy.lockout.v1` in `flutter_secure_storage`, surviving restarts, with clock-skew & write-failure guards), fail-closed `PinStorageHealth` (never auto-unlocks on missing/corrupted PIN or Keystore error), and opt-in forgotten-PIN recovery via native Android `DEVICE_CREDENTIAL` (`BiometricPrompt` API 30+ / `setDeviceCredentialAllowed` API 23–29) resetting PIN inline without data loss and zero backdoors when disabled. |
| `dc70841` | Block C — Optional Encrypted Kitsu Backups | Implemented `KitsuBackupCrypto` (versioned `KTSUENC1` binary envelope using `Argon2id` + `AES-256-GCM` with header bound as AAD in `Isolate.run`, zeroizing key material) + `KitsuBackupSafety` (strict ZIP CRC-32 `verify: true`, 128 MiB archive / 256 MiB payload / 1000-entry anti-zip-bomb bounds, KDF param caps); supported all 4 export combinations, zero plaintext temp files on encrypted export/import, mandatory re-auth before exporting credentials, explicit plaintext-credentials confirmation, content-based format auto-detection (`.kitsu.enc` / `.kitsu.zip` / Boorusama), and local App Lock flag preservation on export and import. |
| `79f3031` | Block D — Recent Apps Privacy Screen | Added `PrivacyRecentsCurtain` triggered immediately on `AppLifecycleState.inactive`/`hidden`/`paused` (preserving underlying route/viewer/scroll state via `Offstage`) and native Android 13+ `setRecentsScreenshotEnabled(false)` (with API < 33 `onPause`/`onWindowFocusChanged` `FLAG_SECURE` fallback) via `setRecentsPrivacy`. |
| `3bd9d38` | Block E — Tag Navigation Stack & <100ms Search | Added push-based `AppRoutes.tagFeed` (`TagSearchFeedScreen` + `autoDispose` `TagSearchFeedController` capped at 8 stacked sessions and RAM post budget), replacing `router.go(AppRoutes.home)` so `Feed -> Viewer -> Tag -> Viewer -> Tag -> Back...` preserves original feed/query/scroll/artwork with instant <100ms navigation and async request cancellation. |
| `808be97` | Block F — Persistent Tag Category Cache & Viewer Prefetch | Added `PersistentTagCategoryCache` (server-scoped by `(apiType, host, port, path)`, 14-day TTL, 4000-tag LRU cap, sub-ms warm synchronous lookup), bounded ±1 adjacent post prefetch with cancellation/coalescing in `FullscreenViewerScreen`, and deterministic scroll-preserving tag grouping in `ViewerInfoSheet`. |

---

## 2. Verified Implementation Inventory

### Rule34 / Gelbooru V2 Intermittent Category Follow-up (2026-12-11, working tree after `e0b6023`)

- Reconciled the earlier claim below against the actual code: `e0b6023` retained successful single-tag lookups only inside the adapter when a peer hit 429; the thrown error prevented those partial results from reaching the viewer, persistent cache, and bookmark metadata. Single-tag 429 now returns accumulated successes, throws only when nothing resolved, and starts a per-adapter 60-second cooldown across foreground calls. Batches use three requests with an injectable 80 ms gap; the 120-tag cap remains.
- Single-tag misses/unknown categories are retryable, XML accepts both quote styles, and JSON arrays/envelopes are supported. XML batch auth/error responses no longer negative-cache misses; a server ignoring `names=` retains any matched tags before fallback. Partially parsed HTML now falls back for remaining foreground tags, and HTML 429 activates the HTML failure cooldown.
- All three Rule34 base hosts (`rule34.xxx`, `www.rule34.xxx`, `api.rule34.xxx`) use canonical web HTML/post-page links and DAPI origins. `DomainScopedAuthInterceptor` was audited without changing exact-host credential or redirect isolation; no verified evidence justified User-Agent/Accept-Language changes.
- Foreground info loading recovers from failed/cancelled in-flight background requests, matches known categories with case/space normalization, and retains earlier categories when remaining enrichment fails. Successful results returned during cancellation still reach the shared cache. Synthetic integration verifies partial 429 results render, merge into bookmark metadata while preserving other fields, and retry only missing tags after cooldown.
- The requested `lib/app/screens/bookmarks_tab_screen.dart` does not exist at this revision. Audited `BookmarksScreen` -> `_BookmarksRoute` -> `collectionViewerArgs`: posts are grouped by their bookmark profile, then the matching server supplies `apiType` and `baseUrl`; no launch metadata mismatch was found. `PersistentTagCategoryCache` already normalizes tags and stores only known categories; no cache schema/storage changes were needed.
- Verification: final `C:\src\flutter\bin\flutter.bat analyze` exit `0`, `No issues found! (ran in 4.9s)`; final requested adapter/viewer test command exit `0`, `00:14 +148: All tests passed!`. Additional full suite (`flutter test --reporter expanded`) exit `1`, `01:29 +947 -2: Some tests failed.` Both failures are unchanged Settings version assertions at `test/features/settings/settings_screen_test.dart:389` and `:417`, expecting `1.0.0-rc.2+2` while the existing app displays `1.0.0-rc.3+3`; left outside this fix. No release APK build or Nothing Phone 2 verification; no commits or pushes.

### Previous Rule34 / Gelbooru V2 Tag Category Regression Fix (`e0b6023`, 2026-12-11)

- Reconciled against `19827e2`: Rule34 (`rule34.xxx`) and Safebooru (`safebooru.org`) ignore DAPI `names=`. Both now use one post HTML request first, including background loads, with a web-origin Referer. Other/custom hosts retain batch DAPI detection.
- HTTP failures or HTML with no parsed tags start a per-adapter five-minute HTML cooldown with an injectable clock. Foreground fallback uses official DAPI (`api.rule34.xxx` for Rule34), at most five concurrent single-tag requests and 120 tags per call. Background calls never use single-tag DAPI. Cancellation and 429 stop later batches; successful peers remain cached, and 429 propagates to the viewer's existing 60-second background host cooldown.
- Sidebar parsing falls back to visible tag text for missing/malformed URLs and query parameters, skips wiki/account/action/count links, and normalizes spaces. Existing one-pass decimal/hex entity decoding is covered for `&#039;`, `&#39;`, and `&#x27;` in HTML and XML.
- Foreground info loading recomputes missing tags after awaiting a partial/empty background request. Successful returned partial results enter `PersistentTagCategoryCache`; however, 429 still threw away the caller's result in this revision (corrected in the follow-up above). Per-post merges preserve earlier results. Tests verify immediate warm lookups and zero extra requests when reopening a post or viewing shared tags.
- Current prefetch behavior (from `b33fb6e`, superseding the original `808be97` adjacent network prefetch): only the current post is fetched after 450 ms settled; neighbors seed existing categories locally. No adjacent network prefetch is introduced by this fix.
- Verification: `C:\src\flutter\bin\flutter.bat analyze` exit `0`, `No issues found! (ran in 4.5s)`; `C:\src\flutter\bin\flutter.bat test test/features/booru_adapters/gelbooru_adapter_test.dart test/features/viewer/viewer_screen_test.dart` exit `0`, `00:14 +120: All tests passed!`. Full test suite and real-device timing were not run in this session. No commits or pushes.

### Stage 8.1 Favorite Tags (2026-12-07)

- `FavoriteTagsController` stores up to 200 ordered, whitespace-normalized queries with case-insensitive deduplication in `AppSettings.searchSettingsJson.favoriteTags`. Serialized mutations read settings inside the transaction and preserve `recentTags` and other keys. Schema remains v1; native `.kitsu.zip` backups carry favorites in the existing settings payload.
- The search composer displays favorites above recent tags, inserts every token from a saved query, supports individual removal, and stars/unstars the joined current query including pending input. The viewer tag menu adds a localized favorite action when a ProviderScope is available and remains usable without one. Its scrollable bottom sheet accommodates the extra action on short screens.
- Boorusama favorite tags are now importable on their own, merge after existing Kitsu favorites, respect the 200-query cap, report actual additions, and emit import progress. Re-imports are idempotent; `favoriteTagsDeferred` remains available with a zero default. Successful imports invalidate the favorites provider so open app sessions see imported tags.
- Added synthetic persistence/widget tests, updated Boorusama parser/importer expectations, and extended native backup round-trip coverage. English/Russian localizations are generated; raw Booru tags and operators remain unchanged.
- Verification: `C:\src\flutter\bin\flutter.bat gen-l10n` exit `0`; `flutter analyze` exit `0` with no issues; requested favorite/parser/importer/viewer test selection exit `0`, **106/106 passing**; full `flutter test --reporter expanded` exit `0`, **741/741 passing**, including recent-tag, feed, viewer, and native backup round-trip regressions.
- No Git commands were run, following the user's explicit session instruction.

### Stage 6.1 Live-Device Regression Fixes (2026-12-06, working tree)

- Public media headers now use `KitsuHttpClient.defaultUserAgent` (`Kitsu/0.1 (Android)`) instead of a spoofed Chrome agent, retaining the sanitized HTTPS-origin Referer and zero credentials. This addresses the Danbooru CDN 403 reported in the user's device probes; the updated APK still needs device verification.
- `ProfileManager.loadProfileCredentials` reads through `ProfileRepository`/`SecureCredentialStore` for in-memory editing; `loadProfileCredentialSummary` remains available. The editor preloads login and the selected API key/password/pass hash/cookie/OAuth access token, masks it initially, and supports eye-button reveal.
- Auth selection loads the matching saved secret unless the user has typed or cleared the field. Unchanged credentials (including edits reverted to their original values) pass `credentials: null` with preservation enabled, retaining OAuth access/refresh tokens without rewriting secure storage. Credential edits still invalidate stale OAuth tokens; explicit clearing empties the prefilled secret and removes saved credentials.
- Profile editor fields have 14 px gaps and cards have 12 px gaps. Profile tabs, fields, hints, layout controls, import shortcut, auth badges, and active badges use generated English/Russian localizations. Username and user ID labels are also localized.
- Added widget regressions for all five secret types, mask/reveal, auth switching, user edits, OAuth preservation/invalidation, explicit clearing, and absence of secrets in SQLite profile fields. Media/download regressions assert the genuine User-Agent; the download header test waits for asynchronous temp-file cleanup before asserting that its directory is empty.

### Resolved Key Dependencies (`pubspec.yaml` / `pubspec.lock`)
- `flutter_riverpod 2.6.1`, `go_router 15.1.2`, `dio 5.11.1`
- `drift 2.23.1`, `drift_dev 2.23.1`, `build_runner 2.4.13`, `sqlite3 2.9.4`, `sqlite3_flutter_libs 0.5.42`
- `flutter_secure_storage 10.3.4`
- `cached_network_image 3.4.1`, `flutter_staggered_grid_view 0.7.0`
- `file_picker 11.0.3`, `archive 4.7.1`, `path_provider 2.1.5`, `path 1.9.0`, `intl 0.19.0`
- `video_player 2.9.5`, `share_plus 12.0.2`, `url_launcher 6.3.1`, `connectivity_plus 7.3.1`
- `mocktail 1.0.5`, `flutter_lints ^4.0.0`

### Source Modules
- **App Shell (`lib/app/` & `lib/main.dart`):**
  - `lib/main.dart`, `lib/app/app.dart` (`ProviderScope`, `MaterialApp.router`, `AppLocalizations`, `KitsuTheme`)
  - `lib/app/theme/kitsu_theme.dart` (fox-orange `#FF6D00`, Light/Dark/AMOLED + `kitsuThemeModeProvider`)
  - `lib/app/router/app_router.dart` (`/` -> `HomeScreen` / active `FeedScreen`, `/import`, `/blacklists`, `/bookmarks`, `/downloads`, `/viewer`; missing viewer arguments redirect to `/`)
  - `lib/app/screens/home_screen.dart`, `lib/app/screens/backup_import_screen.dart`
- **Localization (`l10n.yaml`, `lib/l10n/`):**
  - `lib/l10n/app_en.arb`, `lib/l10n/app_ru.arb`
  - Generated output (`synthetic-package: false`): `lib/l10n/generated/app_localizations.dart`, `app_localizations_en.dart`, `app_localizations_ru.dart`
- **Core Domain, Security & Data (`lib/core/`):**
  - Models (`lib/core/models/`): `booru_api_type.dart`, `auth_type.dart`, `blacklist_scope.dart`, `profile_credentials.dart` (redacted `toString()`)
  - Security (`lib/core/security/`): `secure_credential_store.dart` (`kitsu.profile.<uuid>.creds`), `flutter_secure_credential_store.dart` (Android Keystore, `storageNamespace: 'kitsu_credentials'`), `in_memory_secure_credential_store.dart`
  - Database (`lib/core/database/`): `kitsu_database.dart` (`schemaVersion => 1`, `kitsu.sqlite`, `PRAGMA foreign_keys = ON`), 9 tables (`Servers`, `Profiles`, `Bookmarks`, `BookmarkFolders`, `BookmarkFolderItems`, `AppSettings`/`settings`, `Blacklists`, `BlacklistRules`, `FeedSessions`), 6 DAOs (`ServersDao`, `ProfilesDao`, `BookmarksDao`, `BlacklistsDao`, `SettingsDao`, `FeedSessionsDao`)
  - Repositories & Providers: `lib/core/repositories/profile_repository.dart`, `lib/core/providers/core_providers.dart`
- **Core Network Layer (`lib/core/network/`):**
  - `network.dart` (barrel), `kitsu_http_client.dart` (`KitsuHttpClient.createDio`, `KitsuHttpClient.guard`, default UA `'Kitsu/0.1 (Android)'`)
  - `domain_scoped_auth_interceptor.dart` (`ScopedAuthConfig`, `DomainScopedAuthInterceptor`)
  - `retry_interceptor.dart` (`RetryInterceptor`, `RetryDelayCallback`)
  - `network_exception.dart` (`NetworkErrorCode`, `KitsuNetworkException`, `parseRetryAfterHeader`, `mapDioException`)
  - `safe_log_sanitizer.dart` (`SafeLogSanitizer` redacting headers, cookies, and sensitive query params)
- **Core Booru Contracts & Registry (`lib/core/booru/`):**
  - `booru.dart` (barrel), `booru_models.dart` (`PostRating`, `TagCategory`, `PostSortOrder`, `BooruPaginationMode`, `BooruPost`, `BooruTagSuggestion`, `BooruCapabilities`, `FeedPageRequest`, `FeedPageResult`, `RefreshedPostMedia`, `BooruSiteContext`)
  - `booru_adapter.dart` (`abstract interface class BooruAdapter`)
  - `booru_adapter_registry.dart` (`BooruAdapterDependencies`, `BooruAdapterFactory`, `UnsupportedBooruApiException`, `BooruAdapterRegistry`)
- **Boorusama 4.6.3 Backup Importer (`lib/features/backup_import/`):**
  - Models: `boorusama_backup_bundle.dart`, `import_diagnostics.dart`, `import_report.dart`
  - Parser: `tolerant_json_decoder.dart` (raw-byte root end scanner + strict UTF-8 prefix recovery), `post_id_extractor.dart` (`sitePostId` -> `postId` -> 8 verified `sourceUrl` patterns -> `md5:` fallback), `boorusama_backup_parser.dart` (`Isolate.run`, ZIP & standalone JSON)
  - Service & State: `boorusama_backup_importer.dart` (server-scoped profile dedup, chunked transactional batch inserts, SQLite + `SecureCredentialStore` compensating rollback), `backup_import_provider.dart` (`backupImportControllerProvider`)
- **Verified Booru API Adapters (`lib/features/booru_adapters/`):**
  - `booru_adapters.dart` (barrel)
  - `danbooru/danbooru_adapter.dart` (`DanbooruAdapter`)
  - `gelbooru/gelbooru_adapter.dart` (`GelbooruAdapter` for 0.2.5 & V2/Rule34), `gelbooru/gelbooru_cursor_paginator.dart` (`GelbooruCursorPaginator`, `GelbooruIdConstraints`, `GelbooruPagePlan`, `GelbooruCursorPageOutcome`)
  - `e621/e621_adapter.dart` (`E621Adapter`)
  - `moebooru/moebooru_adapter.dart` (`MoebooruAdapter`)
  - `sankaku/sankaku_adapter.dart` (`SankakuAdapter`, `SankakuAuthTokenResult`), `sankaku/sankaku_media_refresh_service.dart` (`SankakuMediaRefreshService`), `sankaku/sankaku_url_utils.dart`
  - `zerochan/zerochan_adapter.dart` (`ZerochanAdapter`)
  - `shimmie2/shimmie2_adapter.dart` (`Shimmie2Adapter`), `shimmie2/shimmie2_xml_parser.dart` (`Shimmie2XmlParser`)
  - `providers/booru_adapter_providers.dart` (`createDefaultBooruAdapterRegistry`, `buildScopedAuthConfigForSite`, `createScopedDioForSite`, `buildSiteContextFromEntities`, `booruAdapterRegistryProvider`, `booruHttpClientAdapterProvider`, `booruAdapterForProfileProvider`, `sankakuMediaRefreshServiceProvider`)
- **Android Security (`android/app/src/main/`):**
  - `AndroidManifest.xml` (`label="Kitsu"`, `allowBackup="false"`, `fullBackupContent="false"`, `dataExtractionRules`, `usesCleartextTraffic="false"`, `networkSecurityConfig`)
  - `res/xml/network_security_config.xml` (`cleartextTrafficPermitted="false"`)
  - `res/xml/data_extraction_rules.xml` (disables cloud backup & device transfer for local DB/prefs)

---

### Stage 3 and 4 Source Modules

- `lib/features/blacklist/`: parser/evaluator, three-level effective rules, statistics, manager UI and rule transfer.
- `lib/features/search/`: per-profile query state, debounced tag autocomplete, capability checks and active profile switching.
- `lib/features/feed/`: persistent per-profile feed controllers, Masonry/grid UI, bounded image decoding and cache budgets, selection/bookmark/download actions.
- `lib/features/viewer/`: immutable launch snapshot, swipe/zoom, sample/original selection, image/GIF/video rendering, video lifecycle, immersive overlays, metadata/tag actions and Sankaku refresh on media errors.
- `lib/features/bookmarks/`: paginated SQL queries (60-row pages), tag/profile/server/folder filters, sorting, optional blacklist application, folder CRUD/membership/move/delete and multi-select actions. Viewer return refreshes entries while keeping the current filter.
- `lib/features/downloads/`: bounded concurrent Dio streams to temporary files, cancellation/retry/cleanup, original URLs, filename templates, skip-existing and Wi-Fi policy, sidecars and localized queue/settings UI.
- `lib/app/router/stage4_actions.dart` and `stage4_labels.dart`: collection callbacks and localized ViewerLabels/BookmarksLabels/DownloadsLabels at route boundaries. Feed pushes `/viewer`; closing it preserves the feed controller, query, posts and scroll position. Related posts use the existing adapter lookup contract.
- `MainActivity.kt`: background method-channel task queue, chunked writes, API 29+ MediaStore pending/commit/rollback, Pictures/Movies destinations, non-media sidecars under Downloads. Android 9 and earlier use app-owned external files without broad storage permissions or deprecated public-directory calls.

---

## 3. Adapter Capabilities & Key Architecture Decisions

### Verified Capability Matrix (All 8 `BooruApiType` Engines)

| Engine (`BooruApiType`) | Adapter Class | Pagination Mode | Supported Auth Types | Autocomplete | Tag Categories | Batch Lookup | Expiring URLs | Max Page / Tag Limit |
|---|---|---|---|---|---|---|---|---|
| `danbooru` | `DanbooruAdapter` | `idCursor` (`page=b<minId>`, 1-based page fallback) | `anonymous`, `apiKey`, `basic`, `cookie` | Yes | Yes | Yes | No | `200` / `2` anon, unlimited auth |
| `gelbooru` (0.2.5) | `GelbooruAdapter` | `idCursor` (`id:<rawMinPostId` + `pid=0`, `pid` fallback) | `anonymous`, `apiKey`, `cookie` | Yes | Yes | No | No | `100` / unlimited |
| `gelbooruV2` (Rule34) | `GelbooruAdapter` | `idCursor` (`id:<rawMinPostId` + `pid=0`, `pid` fallback) | `anonymous`, `apiKey`, `cookie` | Yes | Yes | No | No | `100` / unlimited |
| `moebooru` | `MoebooruAdapter` | `page` (1-based `GET /post.json`) | `anonymous`, `passHash`, `cookie` | Yes | No | No | No | `100` / unlimited |
| `e621` | `E621Adapter` | `idCursor` (`page=b<minId>`, 1-based page fallback) | `anonymous`, `apiKey`, `basic` | Yes (3+ chars) | Yes (`species`/`lore`/`meta`) | Yes | No | `320` / `40` |
| `zerochan` | `ZerochanAdapter` | `page` (`GET /?json`, `/<tags>?json`) | `anonymous` (mandatory descriptive UA) | No | No | No | No | `250` / unlimited |
| `sankaku` | `SankakuAdapter` | `tokenCursor` (`GET /posts/keyset` `meta.next`) | `anonymous`, `oauth`, `basic` | Yes | Yes | No | **Yes** | `100` / `4` anon, `10` auth |
| `shimmie2` | `Shimmie2Adapter` | `page` (`GET /api/danbooru/find_posts` XML) | `anonymous`, `cookie` | Yes (404-safe) | No | No | No | `100` / unlimited |

### Key Stage 2 Architecture Decisions
1. **Strict Domain-Scoped Network Security (Spec §6):**
   - `DomainScopedAuthInterceptor` enforces HTTPS by default, unconditionally blocks HTTPS->HTTP downgrades, matches canonical hosts strictly (no subdomain/suffix leakage to CDN or autocomplete hosts like `s.sankakucomplex.com` or `ac.rule34.xxx`), handles `301/302/303/307/308` redirects manually (max 5 hops), strips `Authorization`, `Cookie`, and auth query params (`api_key`, `user_id`, `password_hash`, `login`, Bearer) on cross-origin redirects, and prevents bounce-back credential re-attachment via `crossedOrigin`.
   - `RetryInterceptor` retries timeouts/connection errors and HTTP `429/500/502/503/504` with exponential backoff respecting `Retry-After` (capped at `maxDelay`), never retries `400/401/403/404/422/cancelled`, and wraps terminal failures in secret-safe `KitsuNetworkException`.
   - Zero `print`/`debugPrint`/`dart:developer` calls across `lib/core/network/`, `lib/core/booru/`, and `lib/features/booru_adapters/`.
   - All adapters enforce `siteContext.authType == AuthType.anonymous` before attaching any credentials.
2. **Gelbooru Pagination Fix (Spec §8 — `GelbooruCursorPaginator`):**
   - Computes `rawMinPostId` from raw API responses **before** local blacklist filtering (ignoring `id <= 0`), and paginates with constant `pid=0` plus `id:<rawMinPostId`.
   - Parses and tightens pre-existing `id:` constraints (`<`, `<=`, `>`, `>=`, `M..N`, exact, overlapping) while preserving intersected `inclusiveLowerBound` regardless of tag ordering.
   - Enforces post deduplication, strict monotonic cursor loop guard, empty-filtered-page cap, and automatic `pid` fallback for incompatible sorts (`score`, `oldest`, `random`, `sort:`/`order:`).
   - Automatically routes `rule34.xxx` DAPI requests to `https://api.rule34.xxx` while keeping `ac.rule34.xxx` autocomplete strictly unauthenticated.
3. **Sankaku Expiring CDN URL Fix (Spec §9 — `SankakuMediaRefreshService`):**
   - Uses permanent `(profileId, postId)` identity supporting both legacy numeric `chan.sankakucomplex.com` IDs and alphanumeric `sankaku.app` hash IDs.
   - Generates profile- and variant-isolated `buildStableMediaCacheKey` independent of expiring signed query params (`e=`, `Expires=`, `Signature=`).
   - Checks expiry with a 5-minute safety margin (`isUrlExpiredOrExpiring`): 0 API calls on valid cache; coalesces concurrent refreshes for the same post (`10 -> 1` API call); bounds concurrent network refreshes via a FIFO queue (`maxConcurrent = 2`); updates `Bookmarks` in-place via `BookmarksDao.updateCachedUrls` without duplicating bookmarks or breaking folders; enforces a bounded retry window on HTTP 403/404/410; maps errors to typed statuses (`authRequired`, `rateLimited` with cooldown, `deletedOrUnavailable`, `networkError`) and **never** deletes local bookmarks on refresh failure.
   - Persists `/auth/token` exchanges and refreshes exclusively to `SecureCredentialStore`.

---

## 4. Verification Status (Directly Observed at `72340c2`, 2026-12-06)

Current regression-fix checks (2026-12-06, working tree):

- `C:\src\flutter\bin\flutter.bat gen-l10n`: exit `0`; generated English/Russian username and user ID labels updated.
- `C:\src\flutter\bin\flutter.bat analyze lib/core/network lib/features/profiles test/core/network test/features/profiles`: exit `0`, no issues found.
- `C:\src\flutter\bin\flutter.bat test --timeout 30s test/core/network test/features/profiles test/features/downloads`: exit `0`, **82/82 passing**.
- Repository-wide `flutter analyze`: exit `0`, no issues found.
- Repository-wide `flutter test --timeout 30s`: exit `0`, **451/451 passing**, including the final download cleanup assertion fix.

Previous Stage 6.1 baseline:

- Toolchain observed: Flutter `3.24.3`, Dart `3.5.3`, Android Studio JBR OpenJDK `21.0.10`, Gradle `8.13`, AGP `8.13.2`, Kotlin `2.3.10`, Android SDK `34`/`35`/`36`/`36.1`/`37.0`.
- `flutter gen-l10n`: exit `0`; generated English and Russian output committed.
- `flutter analyze`: exit `0`, exact final result: `No issues found! (ran in 5.8s)`.
- `flutter test --timeout 30s`: exit `0`, **440/440 passing across all test suites**. Exact final line: `02:23 +440: All tests passed!`
- Android APK: Stage 5.5 release APK (`0710d58`, `62.6 MB`) verified live on a physical Android device (0 errors, `TOTAL PSS 60.3 MB`, `Native Heap 11.2 MB`); Stage 6.1 (`72340c2`) release APK build next.

---

## 5. Known Limitations & Deferred Items

- **Gelbooru live auth:** Verified live that `gelbooru.com` returns `401 Unauthorized` without a valid `api_key` + `user_id`; users can enter/test real credentials directly in `/profiles`.
- **Site account blacklists:** Implemented for Danbooru (`/profile.json`) and e621 (`/users/me.json`) as a separate toggleable layer; Gelbooru/Rule34/Moebooru/Zerochan/Shimmie2 expose no official account-blacklist API; Sankaku undocumented `/users/me` remains optional future work if verified against a live account.
- **Session-only download history:** Background transfers now run via native Android `DownloadForegroundService` (`dataSync` + bounded `WakeLock`), while the completed download list itself remains in-memory per app session.
- **Deferred features:** Alternative icon skins (`activity-alias` — paused per user preference), dedicated local release keystore, and optional sandboxed runtime parser plugins.
- **Privacy:** Zero personal backups, real credentials, or remote Git pushes; fresh installs remain 100% clean.

---

## 6. Next Tasks (Future Roadmap)

1. **App Icon Skins (`activity-alias`):** Selectable Kitsu launcher icon variants wired to `AppSettings.activeIconSkin` (deferred until user decides on icon variants).
2. **Release 1.0 Polish:** Dedicated local Release Keystore (strictly `.gitignore`'d) so future APKs upgrade cleanly in place, plus optional persistent download history.
3. **Future Idea — Sandboxed Runtime Parser Plugins (Deferred, do NOT build yet):** Optional loadable parser recipes/scripts (declarative JSON/YAML mapping or sandboxed QuickJS/Lua adapter plugged into `BooruAdapterRegistry`) so broken site parsers or non-Booru sources can be hot-fixed without rebuilding/updating the APK — with network & credentials strictly guarded by native `KitsuHttpClient` + `DomainScopedAuthInterceptor` (zero secret/filesystem access inside plugins).

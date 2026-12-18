# Changelog

All notable changes to **Kitsu** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.1] - 2026-12-18

### Fixed
- Replaced feed `SliverMasonryGrid` rebuilds with deterministic O(log N) `MasonrySliverGridDelegate` + `findChildIndexCallback` and column-offset preservation across front-window trims, eliminating deep-feed 2s UI freezes, column shifts, and post-pagination image starvation; reduced duplicate blacklist passes and debounced scroll anchor persistence.
- Made viewer video controls overlay-aware (sliding near the bottom inset when chrome is hidden) and compact in landscape alongside a tighter action pill and horizontal safe-area insets.
- Enabled automatic `adapter.refreshPostMedia` recovery (plus SQLite persistence and cache eviction) for failing/empty bookmarks and viewer items across all 8 Booru engines, prevented Sankaku proactive expiry checks from consuming error-retry windows, passed refreshed bookmark URLs into the viewer, and normalized `api.` Referer headers for Gelbooru/Rule34 CDN media.
- Bumped application version to `1.0.1+6` and backup manifest version to `1.0.1`.

## [1.0.0] - 2026-12-15

### Added & Improved
- Tag feeds paginate through a rolling window bounded by the configured RAM limit and preserve the visible grid position as earlier posts are removed. Bulk downloads start from the selection bar.
- The viewer fetches more posts as you swipe toward the end of Feed or Tag Search and keeps the current artwork in place when the window shifts. Feed, Tag Search and Bookmarks reveal the last viewed post when you return after swiping.
- Image loading shows a lightweight preview where available and preloads the next image after the viewer settles. Sankaku posters use stable cache keys.
- Viewer Post Info formats file sizes into localized human-readable units (B / KB / MB / GB) instead of raw bytes.

### Fixed
- Download and link-copy feedback follows the navigation dock and gesture inset. Viewer download feedback stays above the viewer controls and closes with the route. **Open** still takes you to Downloads.
- Feed grids stay visible during dependency reloads and offer a retry on failure. Across space-delimited engines, multiword tags use underscores. Zerochan preserves spaces within comma-separated tags. Sankaku prefers canonical tag names and continues only when the server supplies a cursor.
- Blacklist edits update the open viewer. Swiping preserves unread posts when the entire feed window rolls over, and viewer actions stay aligned with the artwork when a trim arrives during startup. Large and unknown-size originals load at full resolution when opened.
- Hidden-only trims preserve Masonry scroll position. Post Info and search composers preserve Zerochan multi-word tags in both feeds. Pool loading and errors appear inside the viewer, and bookmark download messages leave Move accessible.
- Bumped application version to `1.0.0+5` and backup manifest version to `1.0.0`.

## [1.0.0-rc.4] - 2026-12-11

### Added
- Copy a post page from the long-press menu or copy selected links in Feed, Tag Search and Bookmarks. Each unique HTTPS link appears on its own line in selection order.
- Long press opens `PostQuickActionsSheet` by default to open or copy the original file's HTTPS link. `ViewerInfoSheet` groups site, source, tag-copy and related-post actions in matching pills. Long-press either link to copy it.
- The `SelectionActionBar` follows the navigation dock in Feed and Bookmarks and stays above the system inset in Tag Search Feed. Feed selection survives page pruning. The bulk download SnackBar includes **Open**.
- `DownloadQueueController` batches by profile, deduplicates active downloads and retries once on connection errors, timeouts or HTTP 502/503/504. The queue resyncs the active service after `MainActivity` returns the notification permission result. `DownloadForegroundService` consolidates bulk notifications. `DownloadsScreen` shows active and queued counts.
- Localized **Sorting tags... / Show unsorted** in viewer info; fully categorized posts render immediately, while partially cached posts wait for sorting. Site verification appears only after loading ends with unresolved tags.
- User-initiated Material 3 `SiteVerificationBottomSheet` using `webview_flutter` replaces `SiteVerificationActivity.kt`. It includes safe-area layout, progress, Reload, Cancel/Close and reliable Done, plus read-only checks every 700 ms that auto-close after a clean site sidebar appears. Challenge interaction remains manual.
- Site-scoped verification sessions retain cookies and the browser User-Agent exclusively in secure storage, with a Settings cleanup control and native browser storage scrubbing. Done supports cookie-free sessions and optional sidebar metadata; matching post categories and Statistics rating immediately populate the viewer, persistent cache and bookmarks.

### Fixed
- Profile and feed settings show where layout, column count and visibility come from. Reset buttons preview the site or global value before applying it. Bookmarks follow the effective grid settings.
- Viewer swipes now count as views. Nested viewers track live bookmark changes, tag results respect long-press actions and a hidden first page allows loading more posts.
- Danbooru and e621 advance through sorted pages. Restored search text excludes automatic profile tags. Long feeds release old pages and compensate for the scroll offset.
- Bookmark refresh preserves the number of rows read before filtering and reapplies changed blacklist rules. Reduced motion also affects navigation and media transitions.
- Download retries reload Wi-Fi preferences and each transfer resolves current credentials. Basic sign-in uses the selected password. Changing the site or API origin clears saved credentials after confirmation.
- App Lock checks elapsed time when Android resumes before a long-running file picker finishes.
- Material You uses Android 14+ system color roles for the selected style, including Monochrome. Older Android palettes with gray accents stay neutral in light, dark and AMOLED themes.
- Video playback and seek positions survive metadata enrichment and nested tag navigation. Covered routes pause/resume the existing player without restarting it, and seek controls retain the requested position until seeking finishes.
- Faster feed grids select thumbnails by engine and column count, avoiding unnecessary large media downloads. Tag feeds reuse warm dependencies or load cold dependencies concurrently while retaining blacklist enforcement.
- HTTP 429 retries are limited to one for absent/short Retry-After; long server cooldowns return immediately. Category network prefetch is restricted to the current post after 450 ms settled; neighboring posts use local categories.
- Gelbooru, Rule34 and Safebooru resolve categories from one public post HTML request where supported. Rule34/Safebooru use HTML first instead of unsupported batch DAPI, with a five-minute cooldown after HTML failure/challenges. Other hosts retain batch XML detection.
- Foreground single-tag fallback handles up to 120 tags in batches of three with an 80 ms gap. A 429 stops later batches and starts a 60-second adapter cooldown while preserving successful partial results in the viewer/cache/bookmarks. Background loads never launch individual lookups; foreground loads recover after background errors/cancellation.
- Tag parsing supports visible sidebar text, decimal/hex entities, both XML quote styles and JSON fallback. Transient/auth/malformed misses remain retryable, and partial results preserve existing categories. Rule34 bare/www/api URLs use canonical web/API origins.
- Verification loads HTTPS CDN/Turnstile resources and standard browser assets while respecting system bars/cutouts and site-scoped main-frame navigation. Public HTML uses the saved/default WebView User-Agent and browser headers, permits at most two validated HTTPS bare/www redirects, and excludes API credentials. Verified sidebar metadata supports 160+ tags without a second Dart HTML request.
- Bookmark ratings parse full/short codes and legacy metadata, survive Boorusama import, and recover/persist from HTML Statistics or post lookup without losing category metadata.
- Updated app version to `1.0.0-rc.4+4`, backup export version to `1.0.0-rc.4`, and stale Settings/About version assertions.
- Updated feed and tag-navigation widget tests to allow SQLite category loading to complete while the sorting indicator animates, resolving info-sheet settlement timeouts without changing app behavior.

## [1.0.0-rc.3] - 2026-12-08

### Security
- **Audited Cryptography & Argon2id PIN Hashing (`b6046dd`):** Removed all custom SHA-256, HMAC-SHA256, and PBKDF2 code from `AppLockService` and replaced with `cryptography: ^2.7.0` (`2.9.0`). New PINs use `Argon2id` (`19 MiB`, `t=2`, `p=1`, versioned `v:2` record) off the UI isolate (`Isolate.run`) with CSPRNG 16-byte salts; legacy `v:1` PBKDF2-HMAC-SHA256 PINs verify via library `Pbkdf2(Hmac.sha256())` and auto-migrate to Argon2id on successful unlock.
- **Fail-Closed PIN Lock, Persistent Backoff & Android System Recovery (`9bb539a`):** Added persistent escalating cooldown delays after failed PIN attempts (`30s` / `60s` / `5m` / `15m`) stored in `flutter_secure_storage` with clock-skew and write-failure protection; enforced fail-closed locking when a PIN record is missing, corrupted, or Keystore fails; added opt-in forgotten-PIN recovery via native Android system authentication (`DEVICE_CREDENTIAL`) with inline PIN reset preserving all local data and zero backdoors when disabled.
- **Optional Encrypted Kitsu Backups (`dc70841`):** Added `Argon2id` + `AES-256-GCM` whole-archive encryption (`.kitsu.enc`, `KTSUENC1` format with header bound as AAD, zero plaintext temp files on disk, anti-zip-bomb & strict ZIP CRC-32 `verify: true` checks, KDF header bounds). Supports all 4 export combinations, mandatory re-authentication before exporting credentials, explicit confirmation for unencrypted credentials, content-based auto-detection (`.kitsu.enc` / `.kitsu.zip` / Boorusama), and strict preservation of local App Lock settings on both export and import.
- **Recent Apps Privacy Screen (`79f3031`):** Added opaque `PrivacyRecentsCurtain` on `AppLifecycleState.inactive`/`hidden`/`paused` paired with Android 13+ `setRecentsScreenshotEnabled(false)` (and API < 33 background `FLAG_SECURE` fallback) so feed/viewer frames never leak into Recent Apps while preserving exact screen/scroll position on resume.

### Fixed & Improved
- **Push-Based Tag Navigation Stack & Instant <100ms Search (`3bd9d38`):** Replaced destructive `router.go(AppRoutes.home)` tag search with a dedicated push route (`/tag-feed`, `TagSearchFeedScreen`) backed by auto-disposed, RAM-bounded sessions (max depth 8), preserving `Feed -> Viewer -> Tag -> Viewer -> Tag -> Back...` navigation, original feed query/scroll, and pausing covered viewer videos automatically.
- **Persistent Server-Scoped Tag Category Cache & Viewer ±1 Prefetch (`808be97`):** Added `PersistentTagCategoryCache` (14-day TTL, 4000-tag LRU cap per server, frame-0 warm synchronous lookup) and bounded ±1 adjacent post prefetch with cancellation/coalescing in `FullscreenViewerScreen`.

## [1.0.0-rc.2] - 2026-12-07

### Added
- **Dedicated Backup Folder (`Downloads/Kitsu/Backups`):** Added 1-tap `Save to Kitsu/Backups` export via Android `MediaStore.Downloads` alongside custom SAF folder picker and Share sheet in `KitsuBackupScreen`.
- **Cross-Engine Tag Categories & Persistence:**
  - Implemented `TagCategoryResolver` on `E621Adapter` (`/tags.json?search[name]=...` with bounded LRU cache) for e621/e926's updated flat-tag post schema.
  - Enabled `api_version=2&include_tags=1` in `MoebooruAdapter` (`yande.re`, `konachan`) for zero-extra-request tag categories.
  - Added XML single-tag fallback (`name=<tag>`) for Gelbooru 0.2.0 servers (`safebooru.org`) in `GelbooruAdapter`.
  - Indexed both `name` and canonical `tagName` on `SankakuAdapter` and added case/space-normalized category matching in `ViewerInfoSheet` so Sankaku & Boorusama-imported bookmarks group tags reliably.
  - Persisted resolved tag categories into `bookmarks.metadataJson` (and sibling same-server authenticated profile fallback) plus persisted `BookmarkSortMode` across restarts.

### Fixed
- **e621 / e926 Updated API Schema:** Updated `E621Adapter` to parse top-level JSON arrays in `/posts.json`, unwrapped `/posts/<id>.json` objects, `files.{meta,original,preview,sample,video}`, `stats.score.total`, `has.*`, and flat `tags` arrays while maintaining legacy schema compatibility.
- **Zerochan, Safebooru, Rule34 & First-Profile Auth:** Fixed first-profile creation Keystore race, switched Zerochan User-Agent + recovered valid `{"items":[...]}` from Zerochan's live HTTP 500 wrapper, updated Safebooru preset to `https://safebooru.org`, mapped Rule34 HTTP-200 `"Missing authentication"` to `unauthorized`, unified the Welcome screen Backup & Import CTA, and added feed auto-reload on profile adapter updates.
- **App Lock Privacy & Biometric Lifecycle:** Prevented feed content from mounting or flashing behind Android's `BiometricPrompt` (gating initial mount until unlocked, hiding backgrounded views with `Offstage` + immediate background lock when timeout is `0s`, clearing `backgroundedAt` on unlock, and ignoring lifecycle pause/resume events fired by the system biometric dialog itself).

## [1.0.0-rc.1] - 2026-12-07

### Added
- **Stage 8.3 — Privacy Controls (`FLAG_SECURE` & Optional PIN / Biometric App Lock):**
  - Switched Android `MainActivity` to `FlutterFragmentActivity`, added `androidx.biometric:biometric:1.1.0`, and implemented the native `com.kitsubooru.kitsu/privacy` channel (`setFlagSecure`, `canCheckBiometrics`, `authenticateBiometric`).
  - Implemented pure-Dart PBKDF2-HMAC-SHA256 `AppLockService` storing salted PIN hashes exclusively in Keystore-backed `flutter_secure_storage` (never plaintext SQLite, never logged, never exported), with non-secret privacy preferences (`flagSecureEnabled`, `appLockEnabled`, `biometricUnlockEnabled`, `appLockTimeoutSeconds`) persisted in `KitsuAppPreferences`.
  - Added Material 3 **Privacy** section in `SettingsScreen` (preserving chevron alignment), 2-step `PinSetupDialog`, and fullscreen `PrivacyLockOverlay` wired into `KitsuApp`'s cold-start and background-resume lifecycle (**761/761 tests passed**, `flutter analyze` 0 issues).
- **Stage 8.2 — Pools / Comics / Series Browser & Ordered Reader:**
  - Added `BooruPool`, `PoolPageResult`, and `PoolCapableAdapter` verified against live Danbooru, e621, and Moebooru APIs (with strict page ordering and direct Moebooru `/pool/show.json` preloading).
  - Built searchable, paginated `/pools` browser (`PoolsScreen`, accessible from Feed Filters & Display sheet on supported sites) and clickable Pool cards inside `ViewerInfoSheet`, opening ordered comic/series pages directly into `FullscreenViewerScreen` at page 1 with full `en`/`ru` localization.
- **Stage 8.1 — Favorite Tags (`43e210d`):** Persist up to 200 ordered favorite tags/queries in existing search settings, deduplicated case-insensitively with normalized whitespace. Add/remove favorites from the composer star and viewer tag menu; reuse multi-token queries from a Favorites section above Recent Tags. All new labels are localized in English and Russian.
- Boorusama favorite-tag imports now merge with existing Kitsu favorites, report new additions and progress, and support favorite-only backups and idempotent re-imports. Search history and other settings are preserved. Native `.kitsu.zip` backups retain favorites without a schema migration; synthetic round-trip coverage verifies this.
- Synthetic favorite persistence/UI tests and updated parser/importer regressions; requested test selection passes **106/106**, the full suite passes **741/741**, and static analysis reports no issues.

### Fixed
- **Stage 7.8 — Consistent Settings Chevron Alignment & Bookmark Tag Categorization:**
  - Standardized `contentPadding` across every `ListTile` in `SettingsScreen` (`horizontal: 16, vertical: 6`) so all trailing right arrows align on a single vertical column with zero 8 px horizontal drift, and styled the NSFW blur subtitle pill to match other selector rows.
  - Extended `FullscreenViewerScreen` + `ViewerInfoSheet` tag category resolution to Danbooru, e621, and Sankaku bookmarks (in addition to Gelbooru/Rule34), automatically fetching and caching Artist/Character/Copyright/Species/Meta/General tag categories via `fetchPostById` when bookmark posts lack stored category metadata (**671/671 tests passed**, `flutter analyze` 0 issues).
- **Stage 7.7 — Configurable Disk Cache Limit, Orphan Cache Cleanup & Expanded RAM Limits (`4dcfa04`):**
  - Added a real persisted **Disk cache limit** (`256 MB`, `512 MB`, `1 GB`, `2 GB`, `4 GB`, default `512 MB`) backed by `StorageCacheService.enforceDiskCacheLimit()` (strictly scoped LRU byte-cap trimming of `libCachedImageData` run automatically on startup, backgrounding, and limit changes).
  - Updated `StorageCacheService.clearImageCaches()` to also sweep orphaned image files left inside `libCachedImageData` outside `DefaultCacheManager`'s metadata index so clearing cache reliably resets disk usage to `0 B`.
  - Expanded Settings **RAM cache limit** options up to `512 MB` (`32 / 80 / 160 / 256 / 512 MB`), clarified disk vs RAM labels in `en`/`ru`, and made the disk cache size row tap-to-refresh (**669/669 tests passed**, `flutter analyze` 0 issues).
- **Stage 7.6 — Sankaku `Api-Version: 2` Alphanumeric Post URLs, Multi-Adapter Auth Hardening & Human-Readable Storage Sizes (`060fc7b`):**
  - Added `Api-Version: 2` header to `SankakuAdapter.fetchPosts` and `fetchPostById` so Sankaku returns canonical 11-character alphanumeric hash IDs instead of deprecated numeric IDs that cause "content not found" errors on `chan.sankakucomplex.com` / `sankaku.app`.
  - Propagated canonical `sourceUrl` through `RefreshedPostMedia`, `SankakuMediaRefreshService`, and `BookmarksDao.updateCachedUrls` (updating legacy bookmarks in-place without altering `(profileId, postId)`), plus bounded on-demand resolution in `FullscreenViewerScreen` when opening, copying, sharing, or inspecting a legacy numeric Sankaku bookmark.
  - Audited all 8 Booru adapters' authentication flows: strictly isolated `AuthType.cookie` from leftover Basic/`api_key`/`password_hash` secrets in `DanbooruAdapter`, `GelbooruAdapter`, and `MoebooruAdapter`, and switched authenticated `MoebooruAdapter.validateCredentials` from public `/post.json` to `/dmail.json` so invalid Moebooru credentials are accurately rejected.
  - Replaced raw byte counts in Settings **Data & storage** (`Disk cache size`, `RAM cache limit`) with localized human-readable `B`/`KB`/`MB`/`GB` (`Б`/`КБ`/`МБ`/`ГБ`) formatting via `formatStorageBytes` (**667/667 tests passed**, `flutter analyze` 0 issues).
- **Stage 7.5 — Sankaku OAuth Recovery, CDN Anti-Hotlink Referer Fix & Clean Unavailable Tile UI (`7bcd238`):**
  - Added coalesced `_ensureAuthenticated()` and automatic 1-time 401/expired-token `_withAuthRecovery()` (refresh token with fallback to login/password) across `SankakuAdapter.fetchPosts`, `fetchPostById`, `autocompleteTags`, and `validateCredentials`, fixing Sankaku bookmark refreshes running anonymously after a password edit and ensuring `validateCredentials` genuinely verifies login/password.
  - Mapped Sankaku `redirect_to_signup: true` posts returning null media URLs to `RefreshedPostMedia(requiresAuth: true)` -> `SankakuMediaResolutionStatus.authRequired` instead of falsely reporting `deletedOrUnavailable`.
  - Updated `buildMediaRequestHeaders` for Sankaku CDN (`v.sankakucomplex.com` / `s.sankakucomplex.com`) to send `Referer: https://sankaku.app/` instead of `https://chan.sankakucomplex.com/`, eliminating Sankaku's 16 KB hotlink-blocker placeholder banner and download 302 redirects.
  - Wired `ProfileManager.updateProfile` / `deleteProfile` to clear `SankakuMediaRefreshService` state and `BookmarksController` media states on credential changes (with automatic tile re-resolution), and evicted stale Sankaku post cache keys on explicit Retry.
  - Redesigned `BookmarkScreenTile`'s error/unavailable overlay into a full-card soft Material 3 surface with centered vector status icon + text, keeping `BookmarkSiteBadge` anchored at the bottom-left alongside a sleek compact circular Retry button (**647/647 tests passed**, `flutter analyze` 0 issues).
- **Stage 7.4 — Immediate Video/GIF Playback, Video Loading Overlay & Sankaku Zero-Flicker / Links Fix (`30d78e7`):**
  - Fixed `ViewerMediaSource.chainForPost` so video posts and GIFs with static `.jpg` samples play immediately in default `ViewerQuality.sample` without tapping Original, and video failures never silently fall back to a static image preview.
  - Added poster preview background and a compact translucent `Loading video...` / `Загрузка видео…` pill inside `ViewerVideoPlayer` while initializing or buffering (and dimmed poster + retry on failure).
  - Eliminated 2–3x Sankaku bookmark flicker and video-thumbnail crashes by skipping `.mp4`/`.webm` and known placeholder URLs in `BookmarkScreenTile` / `PostGridCard`, preferring `.webp`/`.jpg`/`.png` over `.avif`, proactively refreshing expired Sankaku signed URLs before image/video loading, and combining `media` + `entries` updates into a single atomic emit.
  - Updated `SankakuAdapter.buildPostPageUrl` and normalized legacy Sankaku bookmark `sourceUrl` links to modern `/posts/<id>` so copied/opened Sankaku links no longer 404 (**611/611 tests passed**, `flutter analyze` 0 issues).
- **Stage 7.3 — Bookmarks Scroll Preservation, GIF/Video Badges & Compact Video Player Bar (`55fd335`):**
  - Fixed Bookmarks resetting scroll position to the top on background DB updates or viewer bookmark toggles by switching `BookmarksController._reload()` to atomic in-place reloads preserving all loaded pages (no intermediate empty `entries: []` collapse) and retaining a persistent `ScrollController` in `BookmarksScreen`.
  - Added unified `GIF`/`Video`/`Animated` dark-scrim vector badges on `BookmarkScreenTile` and `PostGridCard` with URL-extension fallback when `mediaFormat` is absent (such as Boorusama imports).
  - Fixed `ViewerVideoPlayer` timestamp alignment and edge-to-edge overlap by placing play/mute/position/compact slider/duration in one vertically centered row positioned at `MediaQuery.paddingOf(context).bottom + 84` cleanly above the viewer glass dock (**599/599 tests passed**, `flutter analyze` 0 issues).

### Added
- **Stage 7.2 — Boorusama-Style Gestures, Smart Home Double-Tap & Unified Kitsu/Boorusama Backup (`e26821f`):**
  - Added configurable gesture settings (`FeedLongPressAction`: multi-select / bookmark / download / info, `FeedBookmarkButtonMode`: always / saved only / hidden, `ViewerLongPressAction`: off / bookmark / download / info) persisted in `KitsuAppPreferences`, exposed in a new **Gestures** section in `SettingsScreen`, with haptic + lightweight toast feedback and a **Select posts** entry in Feed's Filters sheet.
  - Added smart bottom-dock **Feed (Home)** tab gestures: single tap when already on Feed scrolls smoothly to top; double tap clears active search tags and returns to the unfiltered main feed.
  - Unified backup & import into a single **Backup & Import** entry in Settings and upgraded `KitsuBackupScreen` to accept both `.zip` and `.json`, automatically detecting Kitsu (`.kitsu.zip`) vs Boorusama (`.zip` / `.json`) backups via manifest inspection and restoring securely with format badges (**589/589 tests passed**, `flutter analyze` 0 issues).
- **Stage 7.1 — Background Downloads (`DownloadForegroundService`) & Separate Site Account Blacklist Layer (`44ab84e`):**
  - Added a native Android `DownloadForegroundService` (`foregroundServiceType="dataSync"` with bounded partial `WakeLock`) wired from `DownloadQueueController` via `syncBackgroundService`, keeping active/queued downloads running reliably when minimized or screen-locked and stopping automatically when the queue becomes idle.
  - Added `AccountBlacklistResolver` for authenticated **Danbooru** (`/profile.json`) and **e621** (`/users/me.json`) accounts, syncing their remote `blacklisted_tags` into a separate toggleable layer in `Profile.customSettingsJson` (never mixed into Kitsu's local Global/Server/Profile SQLite blacklist tables) with automatic feed filtering and a dedicated **Site account blacklist** card with manual sync & preview in `BlacklistScreen`.
  - Fixed corrupted Russian notification channel names in `MainActivity.kt` and set `ndkVersion = "27.0.12077973"` in `android/app/build.gradle` (**566/566 tests passed**, `flutter analyze` 0 issues).
- **Stage 6.10 — Recent Search Tags, Viewer Tag Action Sheet & Floating Pill Toasts (`544300b`):**
  - Added persistent recent search tag history (`RecentSearchTagsController`, stored in `AppSettings.searchSettingsJson` and preserved across Kitsu Native Backups) displayed as clickable chips with individual removal and Clear All inside `showTagSearchComposer` when the query input is empty.
  - Replaced the slow fixed-position `PopupMenu` in `ViewerInfoSheet` with a smooth Material 3 bottom action sheet showing the raw tag header and vector-icon actions, fixed the miswired `Search rules` (`Поиск правил`) label to localized `Search tag` (`Искать тег`), and fixed metadata em-dash encoding.
  - Styled app-wide `SnackBarThemeData` and download-queued notifications as lightweight floating rounded pills positioned cleanly above the Floating Capsule Dock and `FullscreenViewerScreen` bottom controls (**544/544 tests passed**, `flutter analyze` 0 issues).

### Fixed
- **Stage 6.9 — Bookmarks Sheet & Filters Polish, Downloads Sheet Safe-Area & Notification Filenames (`1775916`):**
  - Fixed vertical letter-stacking of the **Sites & Folders** sheet title in `BookmarkFoldersBar` caused by full-width `FilledButtonThemeData` by rendering the title full-width and placing a compact `Add folder` button beside the Folders section heading.
  - Removed redundant Profile and Server dropdowns from the Bookmarks Filters sheet, redesigned it into Material 3 Expressive cards (Sort `ChoiceChip`s + Apply Blacklists switch), and fixed the filter button badge dot that was stuck on by default (`applyBlacklist` defaults to `false`).
  - Fixed the Download Settings bottom sheet (`useRootNavigator: true`, `useSafeArea: true`, `showDragHandle: true`, bounded height, properly laid-out Cancel/Save buttons) so it never collides with the Android status bar or hides behind the Floating Capsule Dock.
  - Updated Android download notifications to display the rendered filename in progress, completion, and failure notifications (plus progress percentage when known), with zero URLs or credentials leaked (**533/533 tests passed**, `flutter analyze` 0 issues).
- **Stage 6.8 — Single-Row Feed-Twin Bookmarks Header, Unified Sites & Folders Sheet & Blacklist Scope Clarity (`eab3ef9`):**
  - Redesigned `BookmarksScreen` header to match Feed's exact single-row visual rhythm (no empty gap before search, no second server-chip row colliding with artwork cards, no duplicate "All" controls).
  - Upgraded `BookmarkFoldersBar` into a unified trigger pill showing the active site favicon (or vector layers icon for All Sites) alongside the active folder name, opening a Material 3 Expressive **Sites & Folders** bottom sheet with site counts, favicons, folder management, and root-navigator presentation.
  - Added clear localized one-line subtitles for all three Blacklist scopes (Global, Server, Profile) in `en`/`ru` (**529/529 tests passed**, `flutter analyze` 0 issues).
- **Stage 6.7 — Auto-Hide Dock & Feed Bar, Root-Navigator Sheets, Oldest Sort, Blacklist & Outlined Inputs (`7295bbb`):**
  - Added smooth scroll-driven auto-hide to both the Floating Capsule Bottom Dock (`_NavigationShell`) and the Feed top search bar (`SliverAppBar(floating: true, snap: true)`), hiding cleanly on scroll down and returning on scroll up.
  - Restored `PostSortOrder.oldest` in Feed's Sort chips and added `useRootNavigator: true` to Feed, Bookmarks, and Profile Switcher modal bottom sheets so the dock never overlaps sheets.
  - Cleaned up the Bookmarks collapsing header to match Feed's rhythm (folder sheet pill + 40 px search pill + tune button + short readable site names in `BookmarkServersBar`).
  - Fixed Blacklist `SegmentedButton` text shrinking (`showSelectedIcon: false`), replaced opaque scope label with active site/profile target context, and switched `KitsuTheme.inputDecorationTheme` to clean Material 3 Outlined fields so floating labels never clash with filled backgrounds (**525/525 tests passed**, `flutter analyze` 0 issues).
- **Stage 6.6 — Bookmarks Masonry & Aspect Ratio, Collapsing Header & Frosted Floating Dock (`4a90d6a`):**
  - Fixed squished/distorted bookmark images by removing square `memCacheHeight` in `BookmarkScreenTile` and switching `BookmarksScreen` to `SliverMasonryGrid.count` with natural post aspect ratios matching Feed's layout/columns/spacing.
  - Replaced the tall 4-row pinned Bookmarks chrome with a compact floating collapsing sliver header that hides cleanly while scrolling down (while keeping multi-select bulk actions pinned).
  - Enabled `extendBody: true` and frosted `BackdropFilter` blur on the Floating Capsule Bottom Dock in `app_router.dart` with bottom scroll clearance across Feed, Bookmarks, Downloads, and Settings, eliminating the clipped artwork seam above the dock (**522/522 tests passed**, `flutter analyze` 0 issues).
- **Public media requests** use the genuine `Kitsu/0.1 (Android)` User-Agent with a sanitized HTTPS-origin Referer and zero credentials, addressing the reported Danbooru CDN 403 caused by the spoofed Chrome agent.
- Profile editing preloads saved API keys, passwords, pass hashes, cookies, and OAuth access tokens from `SecureCredentialStore` into memory, masked by default with eye-button reveal. Auth switching respects user edits; unchanged saves preserve OAuth access/refresh tokens without rewriting credentials, while credential edits invalidate stale tokens and explicit clearing removes saved credentials.
- Profile editor fields have 14 px spacing and cards have 12 px spacing. Editor and manager labels use generated English/Russian localizations, including username and user ID labels.
- Added regressions for genuine media/download headers, all saved-secret types, reveal, auth switching, OAuth preservation/invalidation, explicit clearing, and SQLite secret exclusion.

### Added
- **Stage 6.5 — Crisp Bookmarks, Enter-to-Search, Blacklist Import/Split & Material 3 Expressive Polish (`62a6a79`):**
  - Switched `BookmarkScreenTile` to prefer sharp `sampleUrl` over low-res `thumbnailUrl` with soft 14 px card corners.
  - Made keyboard Enter / Search inside `showTagSearchComposer` immediately submit existing chips plus typed text in one action (while tapping autocomplete suggestions stays open for multi-tag picking).
  - Polished `ViewerInfoSheet` (readable dark gradient scrim + `#postId` on related post thumbnails, removed duplicate top child-posts link) and upgraded `FullscreenViewerScreen` bottom bar into a sleek translucent glass capsule.
  - Redesigned `BlacklistScreen` into Material 3 Expressive cards matching `SettingsScreen` with explicit Import/Export buttons (text, clipboard, `.txt`, `.json` including Boorusama blacklist JSON) and smart space-separated tag splitting (OR vs AND choice + one-tap split action on existing compound rules).
  - Shortened the Feed hidden-posts indicator to a compact `Hidden: N` / `Скрыто: N` pill; rebuilt the Feed Filters & Display bottom sheet using tactile `ChoiceChip` and `SegmentedButton` cards; added sleek 14 px Feed cards and a Floating Capsule Bottom Dock in `app_router.dart` using pure Material vector icons with zero emojis (**520/520 tests passed**, `flutter analyze` 0 issues).
- **Stage 6.4 — Gelbooru Tag Categories, Clickable Source Links, Bookmark Site Favicons & Native Kitsu Backups (`a92f86c`):**
  - Added `TagCategoryResolver` and Gelbooru DAPI `page=dapi&s=tag&q=index&json=1&names=...` chunked lookup with bounded cache so Gelbooru/Rule34 tags automatically separate into colored Artist, Character, Copyright, General, and Meta chips inside `ViewerInfoSheet`.
  - Replaced raw URL text walls in `ViewerInfoSheet` with sleek clickable Post & Artist Source link buttons (tap opens external browser, long-press copies URL).
  - Replaced plain letter bookmark badges with `BookmarkSiteBadge`: real HTTPS site favicons (zero credentials) + crisp readable site names (`Gelbooru`, `Danbooru`, `Safebooru`, `Rule34`, `Sankaku`, etc.) on bookmark tiles and server filter chips.
  - Added full **Kitsu Native Backup Export & Restore** (`.kitsu.zip`, `/kitsu-backup` linked from Settings): exports/restores servers, profiles, bookmarks, bookmark folders/memberships, 3-level blacklists, and settings (stripping device-specific SAF URIs) off the UI thread with opt-in credential inclusion (`false` by default) and compensating rollback (**508/508 tests passed**, `flutter analyze` 0 issues).
- **Stage 6.3 — Edge-to-Edge, SAF Custom Download Folder, NSFW Blur & Real-Device QA Polish (`2a218cd`):**
  - Enabled true Android Edge-to-Edge (`WindowCompat.setDecorFitsSystemWindows(false)`, transparent status/navigation bars, dynamic `AnnotatedRegion<SystemUiOverlayStyle>`).
  - Consolidated Settings color selection into a single Material You + Kitsu swatch card; added clickable variable chips, presets, and live rendered preview to the Filename Template dialog.
  - Added 18+ censorship (`NsfwBlurMode`: `off` / `explicitOnly` / `questionableAndExplicit`) with `NsfwBlurOverlay` across Feed and Bookmarks.
  - Added Android SAF custom download folder picker (`ACTION_OPEN_DOCUMENT_TREE` with persistable URI permissions and `DocumentsContract` writes) plus rounded thumbnail previews and tap-to-open saved files in `DownloadsScreen`.
  - Upgraded `PostGridCard` to prefer sharper `sampleUrl` with automatic fallback and live `ViewerQuality` wiring; opened `showTagSearchComposer` on the root navigator with compact Boorusama-style suggestion rows; added site monogram badges and `http:// -> https://` + per-server `BooruMediaHeaders` on Bookmarks.
  - Upgraded Viewer with `http:// -> https://` + `sample -> original -> preview` fallback chain and non-secret HTTP/network error details, `0:12 / 1:05` timestamps in `ViewerVideoPlayer`, and an overhauled `ViewerInfoSheet` with unclipped header, categorized `Wrap` tag chips, and inline horizontal related-post thumbnail previews (**489/489 tests passed**, `flutter analyze` 0 issues).
- **Stage 6.2 — Native Download Notifications & Automatic Booru Engine Detection (`53960c1`):**
  - Added native Android download notifications (`POST_NOTIFICATIONS` + `com.kitsubooru.kitsu/download_notifications` in `MainActivity.kt` + `DownloadNotificationService`) with throttled live progress bar, tap-to-open completion notification using the saved MediaStore `content://` URI, failure notification with non-secret HTTP status, and silent cancellation cleanup.
  - Added automatic Booru engine detection (`lib/features/profiles/utils/booru_engine_detector.dart`) in `ProfileEditorScreen`: instant local matching across all 8 engines (auto-filling engine, suggested name, and optional API URL) plus a 1-tap credential-free HTTPS probe button for custom domains (**474/474 tests passed**, `flutter analyze` 0 issues).
- **Stage 6.1 — Native Material You, Grouped MD3 Settings, Boorusama-Style Profiles & Backup Enhancements (`72340c2`):**
  - Added native Android 12+ Material You dynamic wallpaper colors via `com.kitsubooru.kitsu/dynamic_color` in `MainActivity.kt` + `DynamicColorService` with subtle accent-tinted elevated surfaces in AMOLED mode and graceful fallback to Kitsu palettes.
  - Redesigned `SettingsScreen` into clearly separated Material 3 elevated group cards with tinted icon badges, dividers, chevrons, and live Material You color swatches.
  - Redesigned `ProfilesManagerScreen` with domain/host display, engine monogram badges, auth status chips, active ring highlight, preset picker, and Boorusama backup shortcut; added fullscreen 3-tab `ProfileEditorScreen` (Site & Auth with preloaded SecureStorage login + URL/API/engine editing + shared-server guard, Search & Filters with raw tag chips, and Display overrides).
  - Extended Boorusama backup parsing with `theme` fallback plus non-secret `defaultListedTags`, `imageDetaisQuality`, and `pageMode` profile metadata, and synced `en`/`ru` ARB localizations.
- **Stage 5.5 — Tag-Chip Search Composer & Bookmarks Site Strip (`2b49069`):**
  - Added reusable fullscreen Boorusama-style `showTagSearchComposer` (`lib/features/search/presentation/tag_search_composer.dart`) supporting removable tag chips, `-tag` exclusion chips, live debounced API autocomplete in Feed, and zero-network local tag autocomplete (`suggestLocalTags`) + multi-tag/`-tag` SQL filtering in Bookmarks.
  - Added 1-tap `BookmarkServersBar` site/server filter chip strip in `BookmarksScreen` and reactive Drift `tableUpdates` listening in `BookmarksController` so bookmark changes reflect immediately without manual refresh.
- **Stage 5 — Settings, 3-Level Inheritance, Profile Manager, Bottom Nav & UI Declutter (`5bf8600`, `3f1a67b`, `3fc94e5`, `ab39d9f`, `e216bdd`):**
  - Upgraded Android build config to Gradle `8.13`, AGP `8.13.2`, Kotlin `2.3.10`, Java 17 bytecode, `minSdk 23`, and Android SDK 36; built and smoke-tested first debug APK on a physical Android device (`5bf8600`).
  - Added `BooruMediaHeaders` (`User-Agent` + HTTPS-origin `Referer`, zero credentials) and wired it across Feed, Viewer, and Bookmarks media loaders (`3f1a67b`, `e216bdd`).
  - Added Profile & Server Manager with 1-tap presets for all 8 engines + custom URL, SecureStorage credential editing, and live connection testing (`3fc94e5`).
  - Added persisted Stage 5 Settings (`KitsuAppPreferences`), `Profile > Server > Global` `SettingsInheritanceResolver`, `StorageCacheService` (clear image/disk cache cleanly), and Material 3 `SettingsScreen` (`ab39d9f`).
  - Decluttered Feed top chrome into a single-row search bar + unified Filter/Display sheet, added 4-tab persistent `NavigationBar` (`Feed`/`Bookmarks`/`Downloads`/`Settings`), hid the blacklist counter pill when 0 posts are hidden, added "Add Site" directly on the Welcome screen alongside Boorusama import, connected live persisted theme/palette/locale/feed/viewer/download settings, and completed `en`/`ru` localization (**385/385 tests passed**, `flutter analyze` 0 issues) (`e216bdd`).
- **Stage 3 — Feed, Search, Blacklists & Profiles (`e99fc4a`, `3ab9fe4`, `c98ba2b`, `baeb4d7`):**
  - Three-level blacklist parser/evaluator, unique hidden-post statistics, scoped manager and text/JSON rule transfer.
  - Persistent per-profile feed/session state, Masonry/grid layouts, image/RAM budgets, selection/bookmark actions, capability-aware raw-tag search/autocomplete, rating/sort controls and profile switcher.
- **Stage 4 — Viewer, Bookmarks & Downloads (`18ae7db`, `5c629bf`):**
  - Adaptive fox icon and media/share/connectivity dependencies; fullscreen swipe/zoom viewer with sample/original quality, image/GIF/video lifecycle, metadata/tag actions and Sankaku media-error refresh.
  - Paginated bookmarks with filters/sorting, folders, bulk move/delete/download and collection viewer launches.
  - Streamed original downloads, bounded concurrency, progress/cancel/retry, temporary-file cleanup, Wi-Fi policy, filename templates, duplicate checks and metadata sidecars.
  - Kotlin background channel for Android 10+ MediaStore writes and pending-item rollback; Pictures/Movies media, Downloads sidecars, app-owned external storage on older Android without broad storage permissions.
  - `/viewer`, `/bookmarks`, `/downloads`, navigation/count badge, feed multi-select downloads, localized ViewerLabels/BookmarksLabels/DownloadsLabels and all queue statuses/errors/settings in English/Russian. Viewer closure retains feed state and scroll.
  - Verified `flutter gen-l10n` and `flutter analyze` exit 0; **336/336 tests across 35 files** pass with `flutter test --timeout 30s` (`00:20 +336: All tests passed!`). Download tests: **11/11**, 4.24 seconds wall time. Standalone Kotlin source compilation passes; complete Gradle/APK/device validation remains pending after the Gradle wrapper download stalled.
- **Stage 2 — Network Layer & Booru Adapter Contracts (`3445de1`):**
  - Implemented `lib/core/network/` (`KitsuHttpClient`, `ScopedAuthConfig`, `DomainScopedAuthInterceptor`, `RetryInterceptor`, `SafeLogSanitizer`, `KitsuNetworkException`, `NetworkErrorCode`, `parseRetryAfterHeader`, `mapDioException`) with strict exact-host credential isolation, HTTPS-by-default with unconditional HTTPS->HTTP downgrade protection, manual redirect handling (stripping auth headers/cookies/query params on cross-origin hops, bounce-proof via `crossedOrigin`), bounded retry with `Retry-After` support, and secret-safe sanitization.
  - Implemented `lib/core/booru/` (`BooruAdapter`, `BooruCapabilities`, `BooruPost`, `BooruTagSuggestion`, `FeedPageRequest`, `FeedPageResult`, `RefreshedPostMedia`, `BooruSiteContext`, `BooruAdapterRegistry`, `BooruAdapterDependencies`, `UnsupportedBooruApiException`) plus unit tests (`test/core/network/`, `test/core/booru/`).
- **Stage 2 — Core Booru Adapters & Mandatory Gelbooru ID-Cursor Fix (`834f098`):**
  - Implemented `DanbooruAdapter` (v2 keyset `page=b<minId>`, tag categories, batch lookup, domain-scoped Basic/cookie auth), `E621Adapter` (keyset `page=b<minId>`, nested media/tags parsing, 3-char autocomplete handling, descriptive `User-Agent`), and `MoebooruAdapter` (`GET /post.json`, `login` + `password_hash` auth).
  - Implemented `GelbooruAdapter` covering both `BooruApiType.gelbooru` (0.2.5) and `BooruApiType.gelbooruV2` (0.2 / Rule34 with `api.rule34.xxx` DAPI routing and unauthenticated `ac.rule34.xxx` autocomplete) plus `GelbooruCursorPaginator` enforcing `id:<rawMinPostId` + `pid=0` computed before local blacklists, pre-existing `id:` constraint tightening, deduplication, monotonic loop/empty-page guards, and automatic `pid` fallback on non-newest sorts.
- **Stage 2 — Sankaku Adapter (with CDN Refresh Fix), Zerochan, Shimmie2 & 8-Engine Registry (`050886e`):**
  - Implemented `SankakuAdapter` (`capi-v2.sankakucomplex.com` / `sankakuapi.com` keyset pagination, numeric and alphanumeric `sankaku.app` IDs, signed CDN expiry parsing into `BooruPost.urlExpiresAt`, API-host-only Bearer auth never leaked to CDN hosts, and `POST /auth/token` exchange/refresh persisting strictly to `SecureCredentialStore`).
  - Implemented `SankakuMediaRefreshService` enforcing permanent `(profileId, postId)` identity, profile- and variant-isolated `buildStableMediaCacheKey`, 5-minute expiry safety margin, zero API calls on valid cache, in-flight request coalescing, bounded FIFO concurrency queue (`maxConcurrent = 2`), in-place `BookmarksDao.updateCachedUrls`, bounded HTTP 403/404/410 retry window, and typed non-destructive error statuses.
  - Implemented `ZerochanAdapter` (`?json` API, mandatory descriptive `User-Agent`, honest capabilities) and `Shimmie2Adapter` + `Shimmie2XmlParser` (`/api/danbooru/find_posts` XML + 404-safe `/api/internal/autocomplete`).
  - Wired all 8 `BooruApiType` engines into `createDefaultBooruAdapterRegistry()` and Riverpod providers (`lib/features/booru_adapters/providers/booru_adapter_providers.dart`).
- **Stage 1 — Project Scaffold & Android Security Baseline (`a91ded1`):**
  - Initialized Flutter Android project (`com.kitsubooru.kitsu`, Flutter `3.24.3` / Dart `3.5.3`) with Stage 1 dependencies (`flutter_riverpod`, `drift`, `dio`, `go_router`, `flutter_secure_storage`, `cached_network_image`, `flutter_staggered_grid_view`, `file_picker`, `archive`, `intl`).
  - Configured Android security defaults in `AndroidManifest.xml`, `network_security_config.xml` (`cleartextTrafficPermitted="false"`), and `data_extraction_rules.xml` (`allowBackup="false"`, `fullBackupContent="false"`, cloud/device transfer blocked).
  - Added Material 3 warm fox-orange theme (`lib/app/theme/kitsu_theme.dart`) supporting Light, Dark, System, and AMOLED modes, `go_router` shell (`/` and `/import`), and English/Russian localization (`lib/l10n/app_en.arb`, `lib/l10n/app_ru.arb`, generated into `lib/l10n/generated/`).
  - Configured `.gitignore` with explicit exclusions for backup archives, SQLite databases, `.env*`, and Android keystores.
- **Stage 1 — Drift Schema v1, Domain Models & Secure Credential Store (`ea96b3f`):**
  - Implemented `BooruApiType` (including verified Boorusama 4.6.3 `booruId` mapping), `AuthType`, `BlacklistScope`, and `ProfileCredentials` (with secret-redacting `toString()`).
  - Implemented `SecureCredentialStore` (`FlutterSecureCredentialStore` backed by Android Keystore with namespace `kitsu_credentials`, plus `InMemorySecureCredentialStore` for testing).
  - Implemented Drift `KitsuDatabase` (`schemaVersion = 1`, `PRAGMA foreign_keys = ON`) with 9 Stage 1 tables (`Servers`, `Profiles`, `Bookmarks`, `BookmarkFolders`, `BookmarkFolderItems`, `AppSettings`/`settings` with reserved `active_icon_skin`, `Blacklists`, `BlacklistRules`, `FeedSessions`), 6 DAOs, `ProfileRepository`, and Riverpod `core_providers.dart`.
- **Stage 1 — Boorusama 4.6.3 Backup Importer (`dc3f4ff`):**
  - Added read-only `.zip` and standalone `.json` parser (`BoorusamaBackupParser`) running off the UI thread (`Isolate.run`), with `tolerantJsonDecode` for trailing garbage / invalid UTF-8 recovery and deterministic `extractBookmarkPostId` (`sitePostId` -> `postId` -> 8 verified `sourceUrl` patterns -> `md5:` fallback).
  - Added transactional `BoorusamaBackupImporter` supporting chunked batched inserts for large bookmark collections, multi-profile host tie-breaking, idempotent re-import deduplication, structured diagnostics/reports, and compensating SQLite + `SecureCredentialStore` rollback on failure.
  - Added Riverpod `BackupImportController` (`backupImportControllerProvider`) and comprehensive synthetic parser/importer unit and integration tests.
- **Stage 1 — `/import` UI Wiring & Full `en`/`ru` Localization (`3b9b2b9`):**
  - Replaced placeholder import route with `BackupImportScreen` (`lib/app/screens/backup_import_screen.dart`) supporting file selection, read-only parsing indicator, detailed preview with warnings/skipped summaries, import progress with `PopScope` guard, final report, and localized error recovery.
  - Added complete English and Russian localizations for all import UI states, section labels, warning codes, skip reasons, and error codes.
  - Narrowed `.gitignore` Boorusama exclusions to data/archive extensions so Dart source files track cleanly while real backups remain blocked.
- **Stage 1 — Cross-Agent Project Documentation (`98ca566`):**
  - Added `AGENTS.md`, `PROJECT_SPEC.md` (Sections 1–27 + anonymized verified Boorusama 4.6.3 schema reference), `PROJECT_STATE.md`, `CHANGELOG.md`, and `README.md`, reconciled against the verified codebase.

### Fixed
- **Stage 6.1 — MD3 Switch Stutter & Android Art/Video Downloads Pipeline (`72340c2`):**
  - Eliminated MD3 Switch animation lag via synchronous optimistic state updates + rollback in `KitsuSettingsController` and narrow `.select()` appearance subscriptions in `KitsuApp` (preventing `MaterialApp` / `ThemeData` rebuilds on non-theme toggles).
  - Fixed Android art/video downloads end-to-end: upgraded `http://` download URLs to `https://` preserving signed queries, added `originalUrl -> sampleUrl -> previewUrl` fallback, extracted extensions from selected URLs without query params, added AVIF/MKV/M4V/AVI MIME mappings, routed MediaStore writes strictly by media type (`Pictures` / `Movies` / `Downloads`) with matching duplicate checks, updated refreshed Sankaku filenames/MIME, detected underlying Wi-Fi under active Android VPN, dispatched Kotlin channel results on UI thread, and added enqueue SnackBar feedback + HTTP status codes on failed tasks (**440/440 tests passed**, `flutter analyze` 0 issues).
- **Stage 5.5 — Cross-Review & Real-Device UX Fixes (`2b49069`):**
  - Eliminated Welcome/Import screen flash on cold start while `activeProfileProvider` initializes; cold start now restores saved query/sort/rating metadata and loads fresh newest posts instead of stale cached snapshots while keeping live in-memory feed/scroll intact during the session.
  - Replaced the permanently pinned `Load more` bottom bar with an inline scrollable `CustomScrollView` footer; preserved already-loaded posts on refresh errors with a non-destructive top banner displaying non-secret HTTP status codes (`HTTP 403`, `401`, `422`, `429`).
  - Fixed Downloads CDN headers (`buildMediaRequestHeaders`) and proactive + 1x bounded Sankaku URL refresh on download/retry; cleared stale Sankaku/OAuth tokens on credential/authType edits and subscribed `FeedController` to live adapter updates; persisted bookmark `rating`/`score`/`isAnimated`/`isVideo` for blacklist rules; switched bookmark `postId` sorting to SQLite numeric order; reset Sankaku error retry window on manual Viewer retry; aligned session snapshot truncation with trailing cursor and made RAM trimming anchor-aware (**408/408 tests passed**, `flutter analyze` 0 issues).
- **Live Android device fixes (`3f1a67b`, `e216bdd`):** Switched Sankaku default API host from blocked `capi-v2.sankakucomplex.com` (403) to live `sankakuapi.com` (200); upgraded `http://` Gelbooru/Rule34 media URLs to `https://`; attached public `User-Agent` and HTTPS-origin `Referer` headers to `CachedNetworkImage` and `video_player` across Feed, Viewer, and Bookmarks.
- **Stage 4 integration (`5c629bf`):** Reserved active download tasks before asynchronous preparation to stop duplicate scheduling/infinite loops and RAM growth. Moved widget-test filesystem I/O into `tester.runAsync` and added explicit widget-test timeouts. Fixed cancellation/disposal guards and retries during cleanup; corrected `MethodCall` import/type, removed deprecated storage calls, and stripped secret-only URL queries/userinfo/fragments from sidecars.
- **Stage 2 follow-up (`b5bbe51`):** Sankaku token/cache/cancellation and Gelbooru cursor review hardening, already committed before Stage 3.
- **Stage 2 — Adapter Security & Pagination Hardening (`cb572ca`, `49f47b7`):**
  - Enforced `siteContext.authType == AuthType.anonymous` guard in `buildSankakuScopedAuthConfig`, `ZerochanAdapter.buildScopedAuthConfig`, `Shimmie2Adapter.buildScopedAuthConfig`, and `SankakuAdapter.validateCredentials` (`cb572ca`).
  - Fixed `GelbooruCursorPaginator._rewriteTagsWithUpperBound` to preserve intersected `constraints.inclusiveLowerBound` regardless of `id:<N`/`id:>M`/`id:M..N` tag ordering, and guarded positive `id > 0` for `rawMinPostId` across core adapters (`49f47b7`).
- **Stage 1.5 — Importer & Database Hardening (`b3da72f`, `1198c9d`):**
  - Used locale-neutral multi-file `sourceName` formatting and ensured off-main-thread `Isolate` parsing (`b3da72f`).
  - Scoped `sourceProfileId` profile lookup to `(serverId, sourceProfileId)` (`ProfilesDao.getProfileByServerAndSourceProfileId`), preventing cross-server collisions and credential overwrites across independent backups; rewrote `tolerantJsonDecodeBytes` with raw-byte root scanning and strict `utf8.decode(..., allowMalformed: false)` on the recovered prefix; wrapped `BookmarksDao.insertBookmarkOrIgnore` and `insertBookmarksBatchIgnore` in transactions for atomic count deltas (`1198c9d`).

## Next — Stage 5

Persisted settings inheritance and UI, server/profile CRUD and secure credential editors, Kitsu backup/export/import, followed by full Android/device and large-collection validation. Stage 4 already includes bookmark/folder and download UI originally planned in Stage 5; persistent/background downloads remain unfinished.

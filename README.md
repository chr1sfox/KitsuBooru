<div align="center">

<img src="android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png" alt="Kitsu Icon" width="112" height="112" />

# Kitsu

**Fast, privacy-first, local-only Android Booru client built with Flutter & Material 3.**

Zero backend servers. Zero ads. Zero telemetry. Full local ownership of your profiles, bookmarks, blacklists, and settings.

[![Android](https://img.shields.io/badge/Android-6.0%2B%20(API%2023%2B)-3DDC84?style=flat-square&logo=android&logoColor=white)](https://github.com/chr1sfox/KitsuBooru/releases)
[![Flutter](https://img.shields.io/badge/Flutter-3.24.3-02569B?style=flat-square&logo=flutter&logoColor=white)](https://flutter.dev)
[![Material 3](https://img.shields.io/badge/Design-Material%203%20%2B%20Material%20You-FF6D00?style=flat-square)](https://m3.material.io)
[![Languages](https://img.shields.io/badge/Languages-EN%20%7C%20RU-536DFE?style=flat-square)](#localization)
[![Release](https://img.shields.io/github/v/release/chr1sfox/KitsuBooru?include_prereleases&style=flat-square&color=FF6D00)](https://github.com/chr1sfox/KitsuBooru/releases)

**English** · [Русский](README.ru.md)

[Download APK](https://github.com/chr1sfox/KitsuBooru/releases) · [Supported Engines](#supported-booru-engines) · [Features](#features) · [Privacy & Security](#privacy--security) · [Build from Source](#build-from-source)

</div>

---

## Why Kitsu?

Kitsu (`com.kitsubooru.kitsu`) is designed as a modern, reliable daily-driver Android Booru client with smooth Material 3 Expressive UX, resilient API adapters (fixing common pain points like Gelbooru cursor pagination and Sankaku expiring signed CDN links), native backup & Boorusama migration, and strong on-device privacy controls.

---

## Supported Booru Engines

| Engine | Example Sites | Auth Modes | Pagination | Tag Categories | Pools / Comics |
|---|---|---|---|---|---|
| **Danbooru v2** | `danbooru.donmai.us`, `safebooru.donmai.us` | Anonymous, API Key, Basic, Cookie | Keyset (`page=b<id>`) | Full | Yes |
| **Gelbooru 0.2.5** | `gelbooru.com` | Anonymous, API Key, Cookie | ID Cursor (`id:<minId>`) | Via Tag API | — |
| **Gelbooru V2** | `rule34.xxx`, `safebooru.org` | Anonymous, API Key, Cookie | ID Cursor (`id:<minId>`) | Via Tag API | — |
| **Moebooru** | `yande.re`, `konachan.com`, `konachan.net` | Anonymous, PassHash, Cookie | Page | Full (`include_tags=1`) | Yes |
| **e621 / e926** | `e621.net`, `e926.net` | Anonymous, API Key, Basic | Keyset (`page=b<id>`) | Full (`species`/`lore`) | Yes |
| **Sankaku** | `sankaku.app`, `chan.sankakucomplex.com` | Anonymous, OAuth, Basic | Token Cursor (`Api-Version: 2`) | Full | — |
| **Zerochan** | `zerochan.net` | Anonymous | Page | — | — |
| **Shimmie2** | `rule34.paheal.net` | Anonymous, Cookie | Page | — | — |

> Supports both built-in 1-tap presets and custom HTTPS sites with live engine auto-detection.

---

## Features

### Browsing, Search & Pools
- Changes in the feed display panel apply to the current profile. In **Settings → Feed**, tap **Use site settings** or **Use global settings** under a field. The button shows the value that will apply.
- **Adaptive Feed:** Masonry & Grid layouts with configurable columns, card spacing, corner radius, media badges (`GIF` / `Video` / `Animated`), NSFW blur modes, and auto-hiding floating chrome + frosted capsule dock.
- **Tag Chip Search Composer:** Multi-tag & negated (`-tag`) chips, live remote autocomplete, persistent **Recent Tags**, and persistent **Favorite Tags** (star from search or viewer, importable from Boorusama).
- **Pools / Comics / Series:** Dedicated searchable `/pools` browser for Danbooru, e621, and Moebooru, plus clickable Pool cards inside the post info sheet opening ordered pages straight into the viewer from page 1.
- **Smart Gestures:** Configurable long-press actions on feed cards & viewer, bookmark button visibility modes, and smart Home tab gestures (tap to scroll up, double-tap to reset search).

### Fullscreen Viewer & Bookmarks
- **Smooth Media Playback & Tag Navigation:** Pinch-to-zoom, swipe navigation, Sample/Original switching, immediate GIF/video playback with loading poster and compact controls, persistent server-scoped tag category cache with ±1 prefetch, instant push-based tag search preserving the full Back stack, and related posts carousel.
- **Local SQLite Bookmarks & Folders:** Drift/SQLite collection engineered for 25,000+ bookmarks with site favicons, unified Sites & Folders sheet, scroll-preserving reloads, tag/site/folder filters, sorting, and bulk actions.
- **Sankaku & Gelbooru Resilience:** Stable `(profileId, postId)` identity independent of expiring CDN links, automatic on-demand Sankaku media refresh + OAuth recovery, and cursor-based Gelbooru pagination that stays accurate even with heavy local blacklists.

### Blacklists, Downloads & Backups
- **3-Level Local Blacklists + Site Account Layer:** `Global`, `Server`, and `Profile` local rules with text/JSON import & export, plus a separate toggleable synced **Site account blacklist** layer for authenticated Danbooru and e621 profiles.
- **Background Downloads:** Concurrent streamed downloads kept alive in the background via native Android `DownloadForegroundService`, progress/completion notifications, Scoped Storage (`MediaStore`) or custom SAF folder picker, customizable filename templates, Wi-Fi-only policy, and optional JSON/TXT metadata sidecars.
- **Unified Backup & Migration:**
  - **Kitsu Native Backup (`.kitsu.zip` & Encrypted `.kitsu.enc`):** Export & restore servers, profiles, bookmarks, folders, blacklists, settings, and favorite tags — 1-tap save to `Downloads/Kitsu/Backups`, custom folder picker, or Share sheet. Optional whole-archive **Argon2id + AES-256-GCM** encryption (zero plaintext temp files on disk), mandatory re-authentication before exporting credentials, strict ZIP CRC-32 & anti-zip-bomb validation, and automatic content-based format detection.
  - **Boorusama 4.6.3 Importer (`.zip` / `.json`):** Read-only parser with preview, transactional batched import, compensating rollback, and automatic favorite-tags merge.

### Theming, Cache & Privacy
- **Material 3 + Material You:** Android 12+ dynamic wallpaper colors, curated fox-orange & accent palettes, **Light**, **Dark**, **System**, and true-black **AMOLED** modes with Edge-to-Edge rendering.
- **Storage & RAM Control:** Configurable LRU **Disk cache limit** (`256 MB` – `4 GB`) with orphan-file cleanup and **RAM image cache limit** (`32 MB` – `512 MB`).
- **On-Device Privacy:** Native Android **`FLAG_SECURE`**, dedicated **Recent Apps privacy screen** (`setRecentsScreenshotEnabled` on Android 13+), and fail-closed **PIN / Biometric App Lock** with persistent escalating attempt backoff and opt-in forgotten-PIN recovery via Android system screen lock.

---

## Privacy & Security

- **Clean fresh install:** Zero preloaded personal servers, profiles, bookmarks, or tokens.
- **Audited cryptography & strict secret isolation:** Credentials (passwords, API keys, pass hashes, cookies, OAuth tokens) and salted **Argon2id** (`19 MiB`, `t=2`, `p=1`, off-UI-isolate via `package:cryptography`) PIN hashes live **exclusively** in Android Keystore-backed `flutter_secure_storage` — never in plaintext SQLite and never in logs. Legacy PBKDF2 PIN records auto-migrate to Argon2id on unlock.
- **Independent encrypted backups:** Optional `.kitsu.enc` archives use **Argon2id + AES-256-GCM** with header AAD authentication and unique CSPRNG salt/nonce per export; backup passwords are never stored and cannot be bypassed by local App Lock or Android device credentials.
- **No cloud auto-backup:** `android:allowBackup="false"`, `android:fullBackupContent="false"`, and `data_extraction_rules.xml` block cloud backup and device-to-device transfer of local DB and secure storage.
- **Domain-scoped HTTPS networking:** Cleartext traffic disabled (`cleartextTrafficPermitted="false"`), HTTPS->HTTP downgrades blocked, and credentials strictly scoped to configured hosts (never leaked to CDNs or across cross-origin redirects).

---

## Localization

Full **English (`en`)** and **Russian (`ru`)** localization powered by Flutter `gen-l10n` (`lib/l10n/app_en.arb`, `lib/l10n/app_ru.arb`). Raw Booru tags, metatags, and search operators are never translated.

---

## Installation

1. Download the latest `Kitsu-*.apk` from [**Releases**](https://github.com/chr1sfox/KitsuBooru/releases).
2. Install the APK on Android 6.0+ (API 23+).
3. Add a Booru site from presets or import an existing **Boorusama 4.6.3** or **Kitsu** backup.

---

## Build from Source

### Requirements
- **Flutter** `3.24.3` (stable) / **Dart** `3.5.3`
- **Android SDK** Platform `36`, NDK `27.0.12077973`
- **JDK 21** (Android Studio bundled JBR works; Java/Kotlin bytecode targets Java 17)

### Commands

```bash
# Install packages & generate localizations
flutter pub get
flutter gen-l10n

# Static analysis & automated test suite
flutter analyze
flutter test --timeout 30s

# Build Android APK
flutter build apk --release
```

> **Release signing (optional):** `android/app/build.gradle` automatically signs release builds using a local, git-ignored `android/key.properties` when present, and safely falls back to debug signing on clean clones.

---

## Documentation

- [`PROJECT_SPEC.md`](PROJECT_SPEC.md) — Architecture & technical specification.
- [`PROJECT_STATE.md`](PROJECT_STATE.md) — Living implementation status & verification history.
- [`CHANGELOG.md`](CHANGELOG.md) — Chronological record of changes.
- [`AGENTS.md`](AGENTS.md) — Permanent guidelines for AI coding agents working on this repo.

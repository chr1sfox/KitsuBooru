# AGENTS.md — Permanent Instructions for AI Agents Working on Kitsu

This repository contains **Kitsu**, a local-only Android Booru client written in Flutter/Dart (`com.kitsubooru.kitsu`).  
These rules apply to **every AI coding agent** (Antigravity, Codex, Claude Code, Cursor, etc.) working on this repository across sessions.

---

## 1. Mandatory Session-Start Protocol

Before making any code or documentation edits in a new session, execute these steps in order:

1. **Read `AGENTS.md`** (this file) in full.
2. **Review `PROJECT_SPEC.md`** — specifically the architectural rules, security rules, and the sections relevant to your current task.
3. **Read `PROJECT_STATE.md`** to understand the current roadmap stage, recent decisions, and open tasks.
4. **Inspect the actual source code** (`pubspec.yaml`, `lib/`, `test/`, `android/`) — never rely solely on documentation if code may have changed.
5. **Check repository history and working tree**:
   ```bash
   git status
   git diff
   git log -n 10 --oneline
   ```
6. **Reconcile docs vs. code**: If `PROJECT_STATE.md` diverges from the actual codebase, note and reconcile the discrepancy before adding new features.
7. **Continue from the next unfinished task** without redoing completed, working components.

---

## 2. Tech Stack

- **Framework / Language:** Flutter & Dart (Android target, package `com.kitsubooru.kitsu`)
- **Design System:** Material 3 (centralized warm fox-orange palette; Light, Dark, System, AMOLED themes)
- **State Management:** Riverpod (`flutter_riverpod`)
- **Local Database:** Drift / SQLite (`drift`, `sqlite3_flutter_libs`, `sqlite3`, `drift_dev`)
- **Networking:** `dio`
- **Routing:** `go_router`
- **Secret Storage:** `flutter_secure_storage` (Android Keystore-backed)
- **Media & Grid:** `cached_network_image`, `flutter_staggered_grid_view`
- **Backup Import & Files:** `file_picker`, `archive`, `path_provider`, `path`
- **Localization:** Flutter `gen-l10n` (`flutter_localizations`, `intl`) supporting Russian (`ru`) and English (`en`)
- **Android Native Integrations:** Kotlin / Platform Channels (Scoped Storage / MediaStore downloads, future `activity-alias` icon skins)

---

## 3. Architecture Principles

- Maintain clean, modular layers with clear boundaries:
  - **UI / Presentation** (`lib/app/screens/`, `lib/app/router/`, `lib/app/theme/`, `lib/features/*/presentation/`)
  - **Riverpod State & Controllers** (`lib/features/*/providers/`, `lib/core/providers/`)
  - **Domain Models** (`lib/core/models/`)
  - **Drift Database & DAOs** (`lib/core/database/`)
  - **Repositories** (`lib/core/repositories/`)
  - **Booru API Adapters** with explicit capability descriptors (pagination mode, auth type, blacklist/search support, URL expiry/refresh behavior)
  - **Network Client** (`Dio` with domain-scoped auth/cookie handling and safe logging)
  - **Security & Auth** (`lib/core/security/`)
  - **Tags & Search**, **Blacklists**, **Import / Export** (`lib/features/backup_import/`), **Cache**, **Downloads**, and **3-Level Settings Inheritance** (`Profile > Server > Global`)
- **No premature over-abstraction:** Build clean interfaces grounded in verified requirements, not speculative abstractions.
- **No unverified API guesswork:** Never invent undocumented Booru endpoints, query parameters, auth headers, or response fields. Verify each engine's actual API contract before implementing its adapter.
- **No premature deferred work:** Do not create deferred database tables or build deferred features listed in Section 23 of `PROJECT_SPEC.md` ahead of their scheduled stage.
- **Preserve working code:** Do not rewrite working components unless fixing a verified bug or resolving a concrete architectural blocker.

---

## 4. Strict Security & Privacy Rules

These rules are **non-negotiable**:

1. **NEVER commit or embed real user backups** (`.zip`, `.json`, SQLite dumps, or exported Boorusama files) in Git, assets, tests, or documentation.
2. **NEVER hardcode secrets** — no real tokens, API keys, passwords, cookies, session IDs, or personal proxy hosts anywhere in source code, tests, or docs.
3. **NEVER store secrets in plaintext SQLite:**
   - SQLite tables (`Profiles`, etc.) may store **only** a `secure_storage_key` reference.
   - All actual credentials (passwords, API keys, OAuth tokens, cookies) must live **exclusively** in `flutter_secure_storage`.
4. **NEVER log credentials:** Never print tokens, passwords, `Authorization` headers, cookies, or raw credential payloads to debug logs, crash reports, or error strings.
5. **NEVER leak auth headers/cookies to foreign domains:** Network interceptors must strictly match the configured server/host before attaching credentials or cookies.
6. **HTTPS by default:** Never disable TLS certificate verification or enable global cleartext traffic (`cleartextTrafficPermitted="false"` in `network_security_config.xml`).
7. **Disable Android auto-backup:** Keep `android:allowBackup="false"`, `android:fullBackupContent="false"`, and `android:dataExtractionRules="@xml/data_extraction_rules"` blocking cloud backup and device-to-device transfer of local DB and secure storage data.
8. **Synthetic data only for tests and docs:** All fixtures, unit tests, and schema examples must use synthetic, anonymized placeholder data.
9. **Clean fresh install:** A freshly built APK must start completely clean with zero preloaded personal servers, profiles, bookmarks, or tokens.

---

## 5. Code Conventions & Quality Gates

- **Localization (`ru` / `en`):**
  - All user-facing strings must be localized via `lib/l10n/app_en.arb` and `lib/l10n/app_ru.arb` (`l10n.yaml` uses `synthetic-package: false`, generating `lib/l10n/generated/app_localizations.dart`; regenerate via `flutter gen-l10n`).
  - Never hardcode user-facing strings in business logic or presentation widgets.
  - **Never translate raw Booru tags, metatags, or search operators** (e.g., `id:<12345`, `rating:general`, `order:score`).
- **Theming:**
  - Use centralized Material 3 theme tokens (`lib/app/theme/kitsu_theme.dart`) supporting Light, Dark, System, and AMOLED modes.
  - Avoid hardcoded widget colors; derive from `Theme.of(context).colorScheme`.
- **Verification commands** (run after relevant changes):
  1. When ARB localization files change:
     ```bash
     flutter gen-l10n
     ```
  2. When Drift tables, DAOs, or codegen targets change:
     ```bash
     dart run build_runner build --delete-conflicting-outputs
     ```
  3. Static analysis:
     ```bash
     flutter analyze
     ```
  4. Automated test suite:
     ```bash
     flutter test
     ```
- **Honest reporting:** Never claim code generation, static analysis, builds, or tests passed unless you actually executed them and observed exit code `0`. Report exact failures if any occur.

---

## 6. Git & Documentation Rules

- **Local Git ONLY:** Never run `git push`, create remote branches, or touch remote repositories unless the user explicitly asks to push.
- **Small, logical commits:** Commit cohesive units of work with concise, descriptive messages (e.g., `feat(db): add Drift schema v1 and DAOs`, `feat(import): implement Boorusama 4.6.3 backup importer`).
- **Protect user work:** Never discard, reset, or delete the user's uncommitted changes without explicit approval.
- **Keep docs synchronized:** After every meaningful milestone, update `PROJECT_STATE.md` and `CHANGELOG.md` (and `README.md` when setup/usage changes).

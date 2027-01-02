# Dhadda F-Droid & FOSS Notes (Phase 1 foundation)

Target: GitHub + F-Droid; Google Play is planned for later (`docs/PLAY_STORE.md`). This doc records the Phase 1
dependency audit and metadata state. It does NOT claim F-Droid acceptance.

## 1. Open-source license: Apache-2.0 (LICENSE, SPDX `Apache-2.0`)

`LICENSE` carries the full Apache License 2.0 text. No GPL-incompatible
or proprietary dependency was found in the audits below, so the
permissive license applies cleanly to the whole tree.

## 2. Direct-dependency FOSS audit (method + result)

Method (2026-09-06, reproducible): for each `pubspec.yaml` runtime dependency,
resolved via `.dart_tool/package_config.json` into the local pub cache and read
the packaged `LICENSE*` header; then scanned the committed `pubspec.lock` for
`firebase|gms|google_mobile|admob|play_services|facebook|analytics|crashlytics`
(zero hits). No dependency was added, removed, or upgraded for this audit.

| Package | Purpose | License (as packaged) | FOSS-compatible | Proprietary/Google SDK | F-Droid concern |
|---|---|---|---|---|---|
| shared_preferences | all persistence | BSD-3-Clause | yes | none | none |
| provider | state | MIT | yes | none | none |
| uuid | IDs | MIT | yes | none | none |
| intl | formatting | BSD-3-Clause | yes | none | none |
| crypto | PIN hash | BSD-3-Clause | yes | none | none |
| share_plus (13.2.1 pinned) | export share | BSD-3-Clause | yes | none (AndroidX share sheet) | none |
| file_picker | import picker | MIT | yes | none | none |
| shelf / shelf_router | on-device HTTP servers | BSD-3-Clause / Apache-2.0 | yes | none | none |
| http | sync clients | BSD-3-Clause | yes | none | none |
| qr_flutter | render QR | BSD-3-Clause | yes | none | none |
| local_auth | biometric | BSD-3-Clause | yes | none (AndroidX Biometric, no GMS) | none |
| dynamic_color | Material You | Apache-2.0 | yes | none | none |
| flutter_local_notifications | reminders | BSD-3-Clause | yes | none | none |
| timezone / flutter_timezone | zoned schedules | BSD-3-Clause / Apache-2.0 | yes | none | none |
| flutter_zxing | QR scan (no ML Kit) | MIT (+ zxing-cpp native, Apache-2.0, compiled from source) | yes | none (no Play Services — the reason it was chosen) | none known |
| flutter_lints / flutter_launcher_icons (dev) | lints, icons | BSD-3-Clause / MIT | yes | none | none |

Build-only: `desugar_jdk_libs:2.1.4` (Apache-2.0), AGP/Gradle/Kotlin (Apache-2.0).
Node relay: zero dependencies. Result: **no incompatible or suspicious
dependency found; nothing replaced.**

Unresolved / maintainer review: full transitive closure was NOT individually
read (spot-checked ecosystem packages only — all flutter/packages/dart-lang
BSD-style); native `.so` provenance beyond zxing-cpp not traced; confirm again
at F-Droid submission time. Re-audit on every dependency change.

## 3. Phase 2 additions (same method: packaged LICENSE headers read)

| Package | Purpose | License | FOSS-compatible | Concern |
|---|---|---|---|---|
| drift 2.34.4 | SQLite ORM/migrations | MIT | yes | none in code |
| path_provider 2.1.6 | DB file location | MIT | yes | none |
| path 1.9.1 | path join | MIT | yes | none |
| drift_dev 2.34.6 / build_runner 2.16.1 (dev-only) | codegen | MIT | yes | build-time only |
| sqlite3 3.x (used by drift) | native SQLite via build hooks | public-domain SQLite + MIT wrapper | yes | By default its hook **downloads a ready-made library from GitHub** (an earlier note here said it compiles from source; that was wrong). The F-Droid build compiles it from the official source: `scripts/fdroid_prepare.py` |

No Firebase/GMS/ads/analytics anywhere (lockfile re-scanned clean). No
dependency replaced for this audit. License snapshot: everything permissive.

## 4. Phase 3 addition (same method: packaged LICENSE header read)

| Package | Purpose | License | FOSS-compatible | Concern |
|---|---|---|---|---|
| cryptography 2.9.0 | Argon2id + XChaCha20-Poly1305 for optional encrypted backups (pure Dart, no native code → identical on Android/Web) | Apache-2.0 | yes | none: no binaries, no network, no platform SDKs |

## 5. Upstream metadata (fastlane, F-Droid-compatible layout)

Present under `fastlane/metadata/android/en-US/`: `title.txt` (Dhadda),
`short_description.txt`, `full_description.txt` (both already accurate —
offline-first, no account/cloud/fees), `images/icon.png` (from
`assets/icon/app_icon.png`), `changelogs/<versionCode>.txt` (`2.txt` for
1.3.1, `3.txt` for 1.4.0).
F-Droid build metadata (package ID `com.dhadda.expense`, source ref, build
recipe) still belongs in the F-Droid data repo / later phase — not invented here.

## 6. How the F-Droid build works (2027-01-02)

Order of stores, decided by the owner on 2027-01-02: F-Droid first, then Google Play. Steps to submit:
`docs/FDROID_SUBMIT.md`. Recipe: `fdroid/com.dhadda.expense.yml`.

**One signing key.** F-Droid normally signs with its own key, and then nobody can move between the GitHub and
F-Droid copies without reinstalling. It can instead publish our signed file, if the file it builds itself is identical.
So every release has an extra file, `dhadda-vX.Y.Z-fdroid.apk` (CI job `fdroid`), built with the same steps as the recipe:
keep the two equal. If they differ, F-Droid publishes nothing for that version.

| Difference from our other release files | Why |
|---|---|
| No updater and no `REQUEST_INSTALL_PACKAGES` | F-Droid updates its own copies |
| SQLite compiled from source, same version | F-Droid does not accept a library downloaded ready-made |
| No `--obfuscate`, no `--split-debug-info` | Fewer things that can differ between two computers |
| One file for every phone type, build number as it is | With F-Droid's numbering per type a phone could not go back to a GitHub file |

`scripts/fdroid_prepare.py` does what only this build needs, after `flutter pub get`. It changes `pubspec.yaml` and the
package cache in the checkout: run it only in a copy, never commit the result. When the `sqlite3` package moves on, it
stops until its SQLite version is updated.

Both sides must compile SQLite with the same NDK: `ndk` in the recipe and `NDK` in the CI job. Flutter takes the one in
`ANDROID_NDK_HOME`, which GitHub's runners set to an older version, so the job sets it and checks the result. When a new
Flutter version moves to another NDK (`flutter.ndkVersion`), change both.

For all builds: the list of libraries that Android's build tools encrypt for Google is left out of APKs
(`dependenciesInfo`), because F-Droid's scanner rejects it; the scanner library has no build ID, which would differ per computer.

F-Droid's scanner refuses ready-made binaries in the source. The old web bundle in `archive/` (gone since 2027-01-02) had seven, so the recipe
removes that folder. Check after adding files: `node fdroid/scan_sim.js` (it reads the recipe; must say OK).

**Anti-features:** none expected. **Rules to know:**
[6 months of public development](https://f-droid.org/docs/Inclusion_Policy/) unless the app has proven users: from about
2027-03-08, since the GitHub repository dates from 2026-09-08. IzzyOnDroid is not an option: its
[policy](https://izzyondroid.org/docs/general/AppInclusionPolicy/) rejects code written with AI.

**Tried on a phone:** 2027-01-02, the F-Droid build of c27d26c as a separate test app (Redmi Note 13); the owner reports that
everything works.

**Not verified:** a build in F-Droid's own container, and that its file equals ours. Only its checks on GitLab can show
that (`docs/FDROID_SUBMIT.md`, step 3).

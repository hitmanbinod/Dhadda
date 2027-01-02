<div align="center">

<img src="assets/icon/app_icon.png" alt="Dhadda app icon" width="96">

# Dhadda

**A private, offline expense tracker for Android.**<br>
No account, no cloud, no ads. Your records stay on your phone.

[![Latest release](https://img.shields.io/github/v/release/hitmanbinod/Dhadda?label=release)](https://github.com/hitmanbinod/Dhadda/releases/latest)
[![Build](https://github.com/hitmanbinod/Dhadda/actions/workflows/build.yml/badge.svg?branch=master)](https://github.com/hitmanbinod/Dhadda/actions/workflows/build.yml)
[![License: Apache 2.0](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

[Download](https://github.com/hitmanbinod/Dhadda/releases/latest) · [Changelog](docs/CHANGELOG.md) · [Privacy](PRIVACY.md) · [Report a problem](https://github.com/hitmanbinod/Dhadda/issues/new/choose)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/screens-dark.png">
  <img src="docs/images/screens-light.png" alt="The Home, History, Insights and Ledger tabs, with sample data">
</picture>

</div>

## Features

**Record**
- Expenses and income with category, merchant, note, receipt photo and payment method.
- Separate accounts for personal, business or anything else.
- Optional automatic entries from bank SMS and payment app notifications, read only on the phone.

**Plan and understand**
- Budgets, a monthly limit, bills and savings goals.
- Insights you can arrange, with a month in review.
- Search and filters over the full history, with CSV export.

**Share costs**
- Loans given and taken, with part payments.
- Groups and split bills that show who pays whom.
- Events, such as a trip, with their own totals. Share them as an image or PDF.

**Make it yours**
- Nine home-screen widgets and launcher shortcuts.
- Light, dark and pure black themes, accent colours and a choice of fonts.
- Gregorian (AD) and Bikram Sambat (BS) calendars.

**Use it on a computer**
- Link a computer on the same Wi-Fi and open your data in its browser. The phone is the host; no server is involved.

## Privacy

Everything is stored on the phone, and there is no analytics or tracking. Dhadda goes online only to ask GitHub for a
newer version, which you can switch off. You can lock the app with a PIN or fingerprint and encrypt your backups with a
password. Read the full [privacy policy](PRIVACY.md).

## Install

Dhadda needs Android 7.0 or newer.

1. Open the [latest release](https://github.com/hitmanbinod/Dhadda/releases/latest).
2. Download `dhadda-vX.Y.Z-arm64-v8a.apk`, which fits most phones. If you are not sure, take `dhadda-vX.Y.Z.apk`, which
   works on all of them but is larger.
3. Open the file on your phone and allow the install.

Dhadda then offers new versions inside the app. Each release has a `SHA256SUMS` file to check your download against.

## Build from source

You need Flutter 3.47.2 (pinned in [`.fvmrc`](.fvmrc)), JDK 17 and the Android SDK.

```sh
git clone https://github.com/hitmanbinod/Dhadda.git
cd Dhadda
flutter pub get
flutter test
flutter build apk --debug
```

The debug build installs next to the released app, as `com.dhadda.expense.dev` with a blue icon. Signed builds are
described in [docs/RELEASE.md](docs/RELEASE.md).

## Project layout

| Path | Contents |
|---|---|
| [`lib/`](lib) | The Flutter app: screens, widgets, storage and sync |
| [`android/`](android) | Native Android code: widgets, SMS, notifications, shortcuts |
| [`webapp/`](webapp) | The web page that the phone serves to a linked computer |
| [`test/`](test), [`integration_test/`](integration_test) | Automated tests |
| [`design/`](design) | Design tokens, icons and web parity |
| [`docs/`](docs) | Architecture, security, release and design documents |
| [`fastlane/`](fastlane), [`fdroid/`](fdroid) | Store listing and the F-Droid recipe |

Start with the [documentation index](docs/README.md) or the [architecture overview](docs/ARCHITECTURE.md).

## Contributing

Bug reports and ideas are welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md) first, and report security problems
privately as described in the [security policy](SECURITY.md).

## License

[Apache License 2.0](LICENSE)

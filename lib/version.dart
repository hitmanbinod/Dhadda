import 'package:flutter/foundation.dart';

/// Visible build stamp (Settings > About) so testers can confirm which build
/// they run. Bumped together with pubspec.yaml on every release round.
const kAppVersion = '1.19.0';

/// Tests point the first-run and "What's new" logic at another version.
@visibleForTesting
String? appVersionOverride;

/// The version the first-run logic compares against.
String get currentAppVersion => appVersionOverride ?? kAppVersion;

/// Human-readable build/date stamp. Format: YYYY-MM-DD (version+buildNumber).
const kBuildStamp = '2027-01-01 (1.19.0+25)';

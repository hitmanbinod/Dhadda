import 'dart:async';

import 'package:flutter/material.dart';

import '../contact.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../updates/update_controller.dart';
import '../version.dart';
import '../whats_new.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/settings_row.dart';
import '../widgets/update_card.dart';
import '../widgets/whats_new_sheet.dart';

/// Behind the version row of Settings: the version, updates, and who to write
/// to.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  final ScrollController _scroll = ScrollController();

  /// Null while this copy is not known to update itself: a store's copy has
  /// neither of the two update rows.
  bool? _automatic;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Opening the page looks for a new version, unless checks are off.
  Future<void> _open() async {
    if (!await appUpdates.ensureSupported()) return;
    final on = await appUpdates.checksOn;
    if (!mounted) return;
    setState(() => _automatic = on);
    if (on && appUpdates.state.value is UpdateNone) await _check();
  }

  Future<void> _check() async {
    final end = await appUpdates.check(asked: true);
    if (mounted) setState(() => _failed = end == UpdateCheck.failed);
  }

  void _setAutomatic(bool on) {
    Haptics.selection();
    setState(() => _automatic = on);
    unawaited(appUpdates.setChecksOn(on));
  }

  @override
  Widget build(BuildContext context) {
    final automatic = _automatic;
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            PageTopBar(
              backKey: const Key('about-back'),
              title: 'About',
              scrollController: _scroll,
            ),
            Expanded(
              child: SettingsSwitchTheme(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.screen,
                    Spacing.md,
                    Spacing.screen,
                    Spacing.block,
                  ),
                  children: [
                    const _AppMark(),
                    const SizedBox(height: Spacing.xl),
                    SettingsCard(
                      children: [
                        if (automatic != null) ...[
                          _UpdateRow(failed: _failed, onCheck: _check),
                          SettingsSwitchRow(
                            switchKey: const Key('about-update-checks'),
                            icon: AppIcons.download,
                            title: 'Check automatically',
                            subtitle: 'When you open Dhadda',
                            value: automatic,
                            onChanged: _setAutomatic,
                          ),
                        ],
                        SettingsRow(
                          key: const Key('about-whats-new'),
                          icon: AppIcons.newReleases,
                          title: 'What’s new',
                          trailing: const SettingsChevron(),
                          onTap: () => showWhatsNewSheet(
                            context,
                            version: latestWhatsNewVersion,
                            items: whatsNewFor(latestWhatsNewVersion)!,
                          ),
                        ),
                      ],
                    ),
                    const SettingsSectionTitle('Developer'),
                    SettingsCard(
                      children: [
                        const SettingsRow(
                          icon: AppIcons.person,
                          title: kDeveloperName,
                          subtitle: 'Designer and developer',
                        ),
                        SettingsRow(
                          key: const Key('about-email'),
                          icon: AppIcons.mail,
                          title: 'Email',
                          subtitle: kDeveloperEmail,
                          trailing: const SettingsChevron(),
                          onTap: () => Contact.write(context),
                        ),
                        SettingsRow(
                          key: const Key('about-report'),
                          icon: AppIcons.question,
                          title: 'Report a problem',
                          subtitle: 'Adds your app and phone version',
                          trailing: const SettingsChevron(),
                          onTap: () => Contact.report(context),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppMark extends StatelessWidget {
  const _AppMark();

  static const double _size = 76;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      children: [
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.cardLarge),
            child: Image.asset(
              'assets/icon/app_icon.png',
              width: _size,
              height: _size,
              cacheWidth: (_size * MediaQuery.devicePixelRatioOf(context))
                  .round(),
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(height: Spacing.sm),
        Text(
          'Dhadda',
          style: AppType.figure.copyWith(color: colors.textPrimary),
        ),
        Text(
          'Version $kAppVersion · ${builtOn()}',
          textAlign: TextAlign.center,
          style: AppType.label.copyWith(color: colors.textSecondary),
        ),
      ],
    );
  }
}

/// "Check for updates", then what came of it. With a newer version it is that
/// version, and a tap opens the update card.
class _UpdateRow extends StatelessWidget {
  const _UpdateRow({required this.failed, required this.onCheck});

  /// The last look found no answer.
  final bool failed;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([appUpdates.state, appUpdates.checking]),
    builder: (context, _) {
      final colors = AppColors.of(context);
      if (appUpdates.state.value case final UpdateFound found) {
        final ready = found is UpdateReady;
        return SettingsRow(
          key: const Key('about-update'),
          icon: AppIcons.download,
          title: 'Dhadda ${found.update.version}',
          subtitle: switch (found) {
            UpdateAvailable() =>
              'New version · ${megabytes(found.update.downloadSize)}',
            UpdateDownloading(:final percent) => 'Downloading · $percent%',
            UpdateReady() => 'Ready to install',
            UpdateFailed() => 'The update stopped',
          },
          subtitleColor: found is UpdateFailed ? colors.expense : null,
          trailing: found is UpdateAvailable || ready
              ? _Pill(ready ? 'Install' : 'Update')
              : const SettingsChevron(),
          onTap: () => showUpdateCard(context),
        );
      }
      final checking = appUpdates.checking.value;
      return Semantics(
        liveRegion: true,
        child: SettingsRow(
          key: const Key('about-check'),
          icon: AppIcons.refresh,
          title: 'Check for updates',
          subtitle: checking
              ? 'Checking…'
              : failed
              ? 'Couldn’t check. Try again when you’re online.'
              : appUpdates.upToDate
              ? 'Up to date · ${_ago(appUpdates.checkedAt!)}'
              : 'Ask GitHub for a new version',
          trailing: checking
              ? SizedBox.square(
                  dimension: AppIconSize.tile,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.accent,
                  ),
                )
              : null,
          onTap: checking ? null : onCheck,
        ),
      );
    },
  );

  static String _ago(DateTime at) {
    final minutes = DateTime.now().difference(at).inMinutes;
    if (minutes < 1) return 'checked just now';
    if (minutes < 60) return 'checked $minutes min ago';
    final hours = minutes ~/ 60;
    return 'checked $hours ${hours == 1 ? 'hour' : 'hours'} ago';
  }
}

/// The accent pill at the end of the update row. The whole row is the button.
class _Pill extends StatelessWidget {
  const _Pill(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.accent,
        borderRadius: Radii.pillRadius,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.sm,
        ),
        child: Text(
          label,
          style: AppType.button.copyWith(color: colors.onAccent),
        ),
      ),
    );
  }
}

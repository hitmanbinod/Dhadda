import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../gestures.dart';
import '../phone_motion.dart';
import '../security.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/settings_row.dart';

/// Every gesture that is not on a button, each with its own switch, and what
/// hold + lets out.
class GesturesScreen extends StatefulWidget {
  const GesturesScreen({super.key, required this.vault});

  final PinVault vault;

  @override
  State<GesturesScreen> createState() => _GesturesScreenState();
}

class _GesturesScreenState extends State<GesturesScreen> {
  final ScrollController _scroll = ScrollController();

  /// This phone can feel a shake.
  bool _canFeel = false;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) return;
    unawaited(
      PhoneMotion.supported().then((can) {
        if (mounted && can) setState(() => _canFeel = true);
      }),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Widget _switch({
    required String key,
    required ValueNotifier<bool> choice,
    required Future<void> Function(bool on) set,
    required IconData icon,
    required String title,
    required String subtitle,
  }) => ValueListenableBuilder(
    valueListenable: choice,
    builder: (context, on, _) => SettingsSwitchRow(
      switchKey: Key(key),
      icon: icon,
      title: title,
      subtitle: subtitle,
      value: on,
      onChanged: (on) {
        Haptics.selection();
        set(on);
      },
    ),
  );

  Future<void> _toggle(QuickAdd drop) async {
    if (await Gestures.toggleDrop(drop)) return Haptics.selection();
    if (!mounted) return;
    AppSnackBar.show(
      context,
      Gestures.drops.value.length == 1
          ? 'Hold + needs at least one.'
          : 'Up to ${Gestures.maxDrops}. Take one out first.',
    );
  }

  Widget _drop(AppColors colors, List<QuickAdd> chosen, QuickAdd drop) {
    final on = chosen.contains(drop);
    return Semantics(
      checked: on,
      child: SettingsRow(
        key: Key('gestures-drop-${drop.id}'),
        icon: drop.icon,
        title: drop.label,
        trailing: Icon(
          on ? AppIcons.radioOn : AppIcons.radioOff,
          size: 22,
          color: on
              ? colors.accent
              : colors.textSecondary.withValues(
                  alpha: chosen.length < Gestures.maxDrops ? 1 : 0.38,
                ),
        ),
        onTap: () => _toggle(drop),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final locked = widget.vault.isEnabled;
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            PageTopBar(
              backKey: const Key('gestures-back'),
              title: 'Gestures',
              scrollController: _scroll,
            ),
            Expanded(
              child: SettingsSwitchTheme(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.screen,
                    Spacing.sm,
                    Spacing.screen,
                    Spacing.block,
                  ),
                  children: [
                    Text(
                      'Quick ways to hide your money and add entries.',
                      style: AppType.label.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    const SettingsSectionTitle('Privacy'),
                    SettingsCard(
                      children: [
                        _switch(
                          key: 'gestures-peek',
                          choice: Gestures.peek,
                          set: Gestures.setPeek,
                          icon: AppIcons.visible,
                          title: 'Hold the eye to peek',
                          subtitle: 'Amounts show while you hold',
                        ),
                        if (_canFeel) ...[
                          _switch(
                            key: 'gestures-shake',
                            choice: Gestures.shake,
                            set: Gestures.setShake,
                            icon: AppIcons.phone,
                            title: 'Shake to hide',
                            subtitle: 'Shake to hide or show amounts',
                          ),
                          _switch(
                            key: 'gestures-face-down',
                            choice: Gestures.faceDown,
                            set: Gestures.setFaceDown,
                            icon: locked ? AppIcons.lock : AppIcons.hidden,
                            title: locked
                                ? 'Face down to lock'
                                : 'Face down to hide',
                            subtitle: locked
                                ? 'Screen down locks Dhadda'
                                : 'Screen down hides amounts',
                          ),
                        ],
                      ],
                    ),
                    const SettingsSectionTitle('Quick add'),
                    SettingsCard(
                      children: [
                        _switch(
                          key: 'gestures-hold-add',
                          choice: Gestures.holdAdd,
                          set: Gestures.setHoldAdd,
                          icon: AppIcons.add,
                          title: 'Hold + for more',
                          subtitle: 'Hold +, drag and let go',
                        ),
                      ],
                    ),
                    ListenableBuilder(
                      listenable: Listenable.merge([
                        Gestures.holdAdd,
                        Gestures.drops,
                      ]),
                      builder: (context, _) {
                        if (!Gestures.holdAdd.value) {
                          return const SizedBox.shrink();
                        }
                        final chosen = Gestures.drops.value;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SettingsSectionTitle(
                              'Hold + shows · ${chosen.length} of '
                              '${Gestures.maxDrops}',
                            ),
                            SettingsCard(
                              children: [
                                for (final drop in QuickAdd.values)
                                  _drop(colors, chosen, drop),
                              ],
                            ),
                          ],
                        );
                      },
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

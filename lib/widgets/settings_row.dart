import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'app_icon.dart';
import 'section_header.dart';
import 'segmented_tabs.dart';

/// Shared anatomy for the Settings screen. Nothing here stores state: the
/// screen keeps every existing action and only supplies content/controls.

/// 16dp card padding + 40dp badge + 12dp gap: where row text starts.
const double kSettingsTextInset =
    Spacing.lg + AppIconTileSize.medium + Spacing.md;

/// The switches of Settings and its pages: the accent when on.
class SettingsSwitchTheme extends StatelessWidget {
  const SettingsSwitchTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return SwitchTheme(
      data: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? colors.onAccent
              : colors.textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? colors.accent
              : Colors.transparent;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? Colors.transparent
              : colors.textSecondary;
        }),
      ),
      child: child,
    );
  }
}

/// A [SectionHeader] (20/600) with the page rhythm: 24dp above, 12dp below.
/// Kept as a spacing wrapper so every Settings-style page moves together.
class SettingsSectionTitle extends StatelessWidget {
  final String title;

  const SettingsSectionTitle(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: Spacing.xl, bottom: Spacing.md),
      child: SectionHeader(title),
    );
  }
}

/// The end of a row: its value ("NPR", "12 photos · 3.4 MB"), then the chevron.
class SettingsValue extends StatelessWidget {
  final String value;
  final bool chevron;

  const SettingsValue(this.value, {super.key, this.chevron = true});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 160),
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.caption.copyWith(
              color: AppColors.of(context).textSecondary,
            ),
          ),
        ),
      ),
      if (chevron) ...[
        const SizedBox(width: Spacing.xs),
        const SettingsChevron(),
      ],
    ],
  );
}

/// One grouped card per topic: hairlines start at the row text and stop at
/// the card edge, never after the last row.
class SettingsCard extends StatelessWidget {
  final List<Widget> children;

  const SettingsCard({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return AppCard.group(dividerIndent: kSettingsTextInset, children: children);
  }
}

/// Soft-tinted 36dp rounded-square icon badge used by every standard row.
class SettingsIconBadge extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final bool destructive;

  const SettingsIconBadge(
    this.icon, {
    super.key,
    this.color,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final tint = color ?? (destructive ? colors.expense : colors.accent);
    return AppIconTile(
      style: AppIconTiles.medium,
      tint: tint,
      alwaysFilled: true,
      child: AppIcon(icon, size: AppIconSize.tile, color: tint),
    );
  }
}

/// One setting row: 16dp inner padding, badge, 12dp gap, text column,
/// trailing control. [content] lets complex rows (backup, SMS, About) keep
/// the same anatomy while hosting their own widgets under the text.
class SettingsRow extends StatelessWidget {
  final IconData? icon;

  /// Takes the badge's place (an app's own icon, in the same tile).
  final Widget? leading;
  final Color? iconColor;
  final bool destructive;

  /// Nullable so a control-only row (Theme's icon + segments) can drop the
  /// label without leaving a blank text line.
  final String? title;
  final int titleMaxLines;
  final String? subtitle;

  /// Defaults to text-secondary; a warning passes the expense role.
  final Color? subtitleColor;
  final String? note;
  final Widget? trailing;
  final Widget? content;
  final VoidCallback? onTap;

  /// Space on both sides: a card with its own 20dp padding passes that.
  final double inset;

  const SettingsRow({
    super.key,
    this.inset = Spacing.lg,
    this.icon,
    this.leading,
    this.title,
    this.titleMaxLines = 1,
    this.iconColor,
    this.destructive = false,
    this.subtitle,
    this.subtitleColor,
    this.note,
    this.trailing,
    this.content,
    this.onTap,
  }) : assert(icon != null || leading != null);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final hasTitle = title != null && title!.isNotEmpty;
    // At very large text a segmented control no longer fits beside the title:
    // it moves under it instead of squeezing the row.
    final dropControl =
        trailing is PillSegments &&
        content == null &&
        MediaQuery.textScalerOf(context).scale(10) > 15;
    final shownTrailing = dropControl ? null : trailing;
    final shownContent = dropControl
        ? Align(alignment: Alignment.centerLeft, child: trailing)
        : content;
    // 56dp including the padding; only a subtitle or note makes it taller.
    final body = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: inset,
          vertical: Spacing.sm,
        ),
        child: Row(
          children: [
            leading ??
                SettingsIconBadge(
                  icon!,
                  color: iconColor,
                  destructive: destructive,
                ),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasTitle)
                    Text(
                      title!,
                      maxLines: titleMaxLines,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(
                        fontWeight: FontWeight.w500,
                        color: destructive
                            ? colors.expense
                            : colors.textPrimary,
                      ),
                    ),
                  if (hasTitle && subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.caption.copyWith(
                        color: subtitleColor ?? colors.textSecondary,
                      ),
                    ),
                  ],
                  if (hasTitle && note != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      note!,
                      style: AppType.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                  if (shownContent != null) ...[
                    if (hasTitle) const SizedBox(height: Spacing.md),
                    shownContent,
                  ],
                ],
              ),
            ),
            if (shownTrailing != null) ...[
              const SizedBox(width: Spacing.sm),
              shownTrailing,
            ],
          ],
        ),
      ),
    );
    if (onTap == null) return body;
    return Semantics(
      button: true,
      child: InkWell(onTap: onTap, child: body),
    );
  }
}

/// A switch row whose whole surface toggles the value (like SwitchListTile),
/// while keeping the badge/text/switch anatomy identical to every other row.
class SettingsSwitchRow extends StatelessWidget {
  final Key? switchKey;
  final IconData? icon;
  final Widget? leading;
  final Color? iconColor;
  final String title;
  final int titleMaxLines;
  final String? subtitle;

  /// As [SettingsRow.subtitleColor].
  final Color? subtitleColor;
  final String? note;
  final bool value;

  /// Null dims the switch: it shows how things are and cannot be changed.
  final ValueChanged<bool>? onChanged;
  final double inset;

  const SettingsSwitchRow({
    super.key,
    this.switchKey,
    this.icon,
    this.leading,
    required this.title,
    this.titleMaxLines = 1,
    required this.value,
    required this.onChanged,
    this.iconColor,
    this.subtitle,
    this.subtitleColor,
    this.note,
    this.inset = Spacing.lg,
  });

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    final toggle = onChanged == null ? null : () => onChanged(!value);
    // One node for TalkBack: "title, switch, on". The visual switch is
    // excluded, the row's own tap does the toggling.
    return Semantics(
      container: true,
      toggled: value,
      enabled: toggle != null,
      label: toggle == null && subtitle != null ? '$title, $subtitle' : title,
      onTap: toggle,
      child: ExcludeSemantics(
        child: SettingsRow(
          key: switchKey,
          icon: icon,
          leading: leading,
          iconColor: iconColor,
          inset: inset,
          title: title,
          titleMaxLines: titleMaxLines,
          subtitle: subtitle,
          subtitleColor: subtitleColor,
          note: note,
          // The Switch is visual here; the InkWell on the row owns the tap so
          // a hit anywhere on the row changes the value exactly once.
          trailing: IgnorePointer(
            child: Opacity(
              opacity: toggle == null ? 0.5 : 1,
              child: Switch(
                value: value,
                onChanged: (_) {},
                // The track itself ends on the row's edge.
                padding: EdgeInsets.zero,
              ),
            ),
          ),
          onTap: toggle,
        ),
      ),
    );
  }
}

/// Trailing chevron for navigation/action rows.
class SettingsChevron extends StatelessWidget {
  final bool destructive;

  const SettingsChevron({super.key, this.destructive = false});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Icon(
      AppIcons.chevronRight,
      size: 20,
      color: destructive ? colors.expense : colors.textSecondary,
    );
  }
}

/// Compact segmented control (Settings). The selected segment gets the same
/// accent-tinted pill and bold accent label as [SegmentedTabs]; the others
/// are muted. No text animation, so the card cannot resize on a tap. The
/// compact look is 36dp tall inside a 48dp tap area.
class PillSegments extends StatelessWidget {
  final List<String> labels;
  final List<Key?>? keys;
  final int selected;
  final ValueChanged<int> onChanged;
  final bool compact;
  final bool fullWidth;

  const PillSegments({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.keys,
    this.compact = false,
    this.fullWidth = false,
  }) : assert(keys == null || keys.length == labels.length);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    // The track insets 3dp; 13dp here puts every label at 16dp.
    const labelInset = 13.0;
    final look = compact ? 36.0 : Sizes.segmentedHeight;
    final tap = math.max(look, Sizes.minTap);

    Widget segment(int i) {
      final active = i == selected;
      return Semantics(
        button: true,
        selected: active,
        inMutuallyExclusiveGroup: true,
        label: labels[i],
        child: InkWell(
          key: keys?[i],
          borderRadius: Radii.pillRadius,
          // The pill is the feedback; the 48dp area is just the target.
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          onTap: () {
            if (active) return;
            Haptics.selection();
            onChanged(i);
          },
          child: SizedBox(
            height: tap,
            child: Center(
              child: Container(
                height: look - 2 * Radii.segmentInset,
                padding: const EdgeInsets.symmetric(horizontal: labelInset),
                alignment: fullWidth ? Alignment.center : Alignment.centerLeft,
                decoration: active
                    ? BoxDecoration(
                        color: Color.alphaBlend(
                          colors.accent.withValues(
                            alpha: SegmentedTabs.selectedTintAlpha,
                          ),
                          colors.surface2,
                        ),
                        borderRadius: Radii.pillRadius,
                        border: Border.all(
                          color: colors.accent.withValues(
                            alpha: SegmentedTabs.selectedBorderAlpha,
                          ),
                        ),
                      )
                    : null,
                child: Text(
                  labels[i],
                  maxLines: 1,
                  style: AppType.caption.copyWith(
                    fontSize: compact ? 12 : 13,
                    // Stable weight: the card cannot resize on a tap.
                    fontWeight: FontWeight.w600,
                    color: active ? colors.accent : colors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // The pill's height is fixed, so its labels stop growing at 1.5x text
    // (the rest of the row keeps scaling); the control then still fits.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: Semantics(
        container: true,
        child: SizedBox(
          height: tap,
          child: Stack(
            children: [
              Positioned.fill(
                child: Center(
                  child: Container(
                    height: look,
                    decoration: BoxDecoration(
                      color: colors.surface2,
                      borderRadius: Radii.pillRadius,
                    ),
                  ),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Radii.segmentInset,
                  ),
                  child: Row(
                    mainAxisSize: fullWidth
                        ? MainAxisSize.max
                        : MainAxisSize.min,
                    children: [
                      for (var i = 0; i < labels.length; i++)
                        if (fullWidth)
                          Expanded(child: segment(i))
                        else
                          segment(i),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

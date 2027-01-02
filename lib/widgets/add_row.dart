import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_icon.dart';
import 'form/tap_to_type.dart';
import 'group_widgets.dart';
import 'tonal_pill_button.dart';

/// The first row of a card whose list grows by typing: what to type, and Add.
/// Shared by the people of a group, Allowed senders and My accounts.
class AddRow extends StatelessWidget {
  const AddRow({
    super.key,
    required this.hint,
    required this.controller,
    required this.onAdd,
    required this.fieldKey,
    required this.addKey,
    this.icon = AppIcons.add,
    this.tile = AppIconTiles.medium,
    this.focusNode,
    this.problem,
    this.onChanged,
    this.autofocus = false,
    this.capitalization = TextCapitalization.none,
    this.keyboardType,
  });

  final String hint;
  final TextEditingController controller;

  /// Adds what stands in the box. Not called while it is empty.
  final VoidCallback onAdd;
  final Key fieldKey;
  final Key addKey;
  final IconData icon;
  final AppIconTileStyle tile;
  final FocusNode? focusNode;

  /// Why the last one was not added, under the box.
  final String? problem;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final TextCapitalization capitalization;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final style = AppType.value.copyWith(
      fontWeight: FontWeight.w400,
      color: colors.textPrimary,
    );
    return TapToType(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: GroupRow.minHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.cardInset,
            vertical: GroupRow.targetInset,
          ),
          child: Row(
            children: [
              AppIconTile(
                style: tile,
                tint: colors.accent,
                alwaysFilled: true,
                child: AppIcon(
                  icon,
                  size: AppIconSize.tile,
                  color: colors.accent,
                ),
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: fieldKey,
                      controller: controller,
                      focusNode: focusNode,
                      autofocus: autofocus,
                      textCapitalization: capitalization,
                      keyboardType: keyboardType,
                      textInputAction: TextInputAction.done,
                      onChanged: onChanged,
                      // Keeps the keyboard up for the next one.
                      onEditingComplete: () {},
                      onSubmitted: (_) => _add(),
                      // Two rows below the box stay in view while typing.
                      scrollPadding: const EdgeInsets.only(
                        top: Spacing.xl,
                        bottom: GroupRow.minHeight * 2,
                      ),
                      cursorColor: colors.accent,
                      style: style,
                      decoration: InputDecoration(
                        hintText: hint,
                        hintStyle: style.copyWith(color: colors.textSecondary),
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        // A 48dp target for TalkBack. The row is that tall
                        // anyway; with a message below, it is taller.
                        contentPadding: EdgeInsets.symmetric(
                          vertical: problem == null ? 13 : 0,
                        ),
                      ),
                    ),
                    if (problem != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          problem!,
                          style: AppType.label.copyWith(color: colors.expense),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: Spacing.sm),
              Builder(
                builder: (context) => TonalPillButton(
                  key: addKey,
                  label: 'Add',
                  compact: true,
                  onPressed: () => controller.text.trim().isEmpty
                      ? TapToType.open(context)
                      : _add(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _add() {
    if (controller.text.trim().isNotEmpty) onAdd();
  }
}

/// The cross at the end of a row that takes it off the list: 48dp to touch,
/// the glyph on the card's inset when the row ends with [inset].
class RemoveRowButton extends StatelessWidget {
  const RemoveRowButton({
    super.key,
    required this.name,
    required this.onPressed,
  });

  /// What TalkBack says is removed.
  final String name;
  final VoidCallback onPressed;

  static const EdgeInsets inset = EdgeInsets.fromLTRB(
    Spacing.cardInset,
    GroupRow.targetInset,
    Spacing.cardInset - (Sizes.minTap - DesignTokens.formRowIcon) / 2,
    GroupRow.targetInset,
  );

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Remove $name',
    iconSize: DesignTokens.formRowIcon,
    color: AppColors.of(context).textSecondary,
    onPressed: onPressed,
    icon: const Icon(AppIcons.close),
  );
}

import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_card.dart';

/// The round 48dp search field: a search glyph, the text, any [actions], and a
/// clear button while [filled]. History and "Add another app" share it.
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.filled,
    required this.onChanged,
    required this.onClear,
    this.fieldKey,
    this.pillKey,
    this.actions = const [],
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;

  /// Something is being searched for: the accent ring and the clear button.
  final bool filled;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final Key? fieldKey;
  final Key? pillKey;

  /// 48dp buttons before the clear button.
  final List<Widget> actions;

  /// Between the search glyph and the text, with the 4dp the field adds: 12.
  static const double _glyphGap = 8;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    // The pill is painted behind a transparent text field of its size; the
    // buttons in it are 48dp targets.
    return SizedBox(
      height: DesignTokens.searchHeight,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ListenableBuilder(
            listenable: focusNode,
            builder: (context, _) {
              final shape = BorderRadius.circular(
                DesignTokens.searchHeight / 2,
              );
              return SizedBox(
                key: pillKey,
                height: DesignTokens.searchHeight,
                width: double.infinity,
                child: DecoratedBox(
                  // A small card: the theme's outline and lit top line, no
                  // shadow; the accent ring while it is in use.
                  decoration: focusNode.hasFocus || filled
                      ? BoxDecoration(
                          color: colors.card,
                          borderRadius: shape,
                          border: Border.all(color: colors.accent, width: 1.5),
                        )
                      : CardDecoration(
                          fill: colors.card,
                          edge: colors.cardEdge,
                          gleam: colors.gleam,
                          shadow: colors.cardShadow.withValues(alpha: 0),
                          radius: shape,
                        ),
                ),
              );
            },
          ),
          TextField(
            key: fieldKey,
            controller: controller,
            focusNode: focusNode,
            style: AppType.body.copyWith(
              fontSize: DesignTokens.historySearchHintSize,
              color: colors.textPrimary,
            ),
            textInputAction: TextInputAction.search,
            onChanged: onChanged,
            // With no outline border the decorator puts the text at the top
            // of the 48dp row; centre it on the icons.
            textAlignVertical: TextAlignVertical.center,
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: AppType.body.copyWith(
                fontSize: DesignTokens.historySearchHintSize,
                color: colors.textSecondary,
              ),
              // The decorator ignores contentPadding.left when a prefix
              // exists, so the glyph brings the field's edge and its own gap.
              // Every glyph in the field shares one 22dp size.
              prefixIcon: Padding(
                padding: const EdgeInsets.only(
                  left: DesignTokens.historySearchPadding,
                  right: _glyphGap,
                ),
                child: Icon(
                  AppIcons.search,
                  size: DesignTokens.historySearchLeadingIcon,
                  color: colors.textSecondary,
                ),
              ),
              prefixIconConstraints: const BoxConstraints(
                minHeight: Sizes.minTap,
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...actions,
                  if (filled)
                    IconButton(
                      tooltip: 'Clear search',
                      onPressed: onClear,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: Sizes.minTap,
                        height: Sizes.minTap,
                      ),
                      icon: Icon(
                        AppIcons.close,
                        size: DesignTokens.historySearchTrailingIcon,
                        color: colors.textSecondary,
                      ),
                    ),
                ],
              ),
              suffixIconConstraints: const BoxConstraints(
                minHeight: Sizes.minTap,
              ),
              isDense: true,
              contentPadding: const EdgeInsets.only(
                left: DesignTokens.historySearchPadding,
                right: Spacing.sm,
              ),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        ],
      ),
    );
  }
}

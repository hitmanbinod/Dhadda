import 'package:flutter/material.dart';

import '../theme/icon_tokens.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../whats_new.dart';
import 'app_icon.dart';
import 'form/sheet_style.dart';

/// "What's new": the shared sheet chrome (handle, title, caption, filled pill)
/// with up to three rows. Resolves when the sheet is dismissed any way:
/// Done, swipe down or back.
Future<void> showWhatsNewSheet(
  BuildContext context, {
  required String version,
  required List<WhatsNewItem> items,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (_) => WhatsNewSheet(version: version, items: items),
  );
}

class WhatsNewSheet extends StatelessWidget {
  const WhatsNewSheet({super.key, required this.version, required this.items});

  final String version;
  final List<WhatsNewItem> items;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        child: SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.page,
              DesignTokens.accountSheetTopPadding,
              AppSpacing.page,
              DesignTokens.accountSheetBottomPadding,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SheetStyle.handle(colors),
                const SizedBox(height: Spacing.md),
                Semantics(
                  header: true,
                  child: Text(
                    "What's new",
                    style: AppType.title.copyWith(
                      fontSize: DesignTokens.formSheetTitleSize,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Version $version',
                  style: AppType.body.copyWith(
                    fontSize: 14,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: Spacing.md),
                for (final item in items) _row(colors, item),
                const SizedBox(height: Spacing.sm),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    key: const Key('whats-new-done'),
                    onPressed: () => Navigator.of(context).pop(),
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.accent,
                      foregroundColor: colors.onAccent,
                      minimumSize: const Size(Sizes.minTap, Sizes.minTap),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        vertical: 14,
                        horizontal: 32,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(AppColors colors, WhatsNewItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.block),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: AppIconTile(
              style: AppIconTiles.small,
              tint: colors.accent,
              alwaysFilled: true,
              child: AppIcon(
                item.icon,
                size: AppIconSize.chip,
                color: colors.accent,
              ),
            ),
          ),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: AppType.body.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                Text(
                  item.caption,
                  style: AppType.caption.copyWith(color: colors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import '../models.dart';
import '../theme/app_icons.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_icon.dart';
import 'form/choice_tile.dart';
import 'package:flutter/material.dart';

/// Equal payment tiles in one row, so E-wallet never lands alone. Add and the
/// bill sheet pick a payment method with this.
class PaymentTiles extends StatelessWidget {
  const PaymentTiles({
    super.key,
    required this.accounts,
    required this.selectedId,
    required this.onSelected,
    this.keyPrefix = 'add-account-',
  });

  final List<Account> accounts;
  final String selectedId;
  final ValueChanged<Account> onSelected;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < accounts.length; i++) ...[
          if (i > 0) const SizedBox(width: Spacing.sm),
          Expanded(child: _tile(accounts[i], colors)),
        ],
      ],
    );
  }

  Widget _tile(Account a, AppColors colors) {
    final selected = selectedId == a.id;
    final foreground = selected ? colors.accent : colors.textPrimary;
    final icon = renderPaymentIcon(a.type);
    final tint = a.color == 0 ? colors.accent : Color(a.color);
    return SizedBox(
      height: DesignTokens.formPaymentTileHeight,
      child: ChoiceTile(
        key: Key('$keyPrefix${a.id}'),
        label: a.name,
        icon: icon,
        selected: selected,
        radius: DesignTokens.formPaymentTileRadius,
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.xs,
          vertical: Spacing.xs,
        ),
        onTap: () => onSelected(a),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppIconTile(
              style: AppIconTiles.small,
              tint: tint,
              alwaysFilled: true,
              child: AppIcon(
                icon,
                size: DesignTokens.formPaymentIconSize,
                color: foreground,
              ),
            ),
            const SizedBox(height: 2),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  a.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.caption.copyWith(
                    fontWeight: FontWeight.w600,
                    color: foreground,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

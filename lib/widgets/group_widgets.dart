// Pieces shared by the group screens: names, the expense tile, the list row
// and sharing a group's summary as text.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../app_dates.dart';
import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_icon.dart';
import 'category_icon.dart';
import 'category_tile.dart';
import 'money_label.dart';

/// Money as the group screens show it: masked while amounts are hidden.
extension GroupMoney on ExpenseStore {
  String showMoney(double value) =>
      moneyOrHidden(value, hideBalance, currencySymbol);
}

/// "You" for the owner, otherwise the member's name.
String groupMemberLabel(Group group, String memberId) =>
    memberId == kYouMemberId ? kYouMemberName : group.memberName(memberId);

/// What a group type draws when it has no emoji: the picked icon, or a
/// built-in type's own.
IconData groupKindIcon(GroupKind kind) {
  final own = switch (kind.id) {
    kGroupTrip => AppIcons.groupTrip,
    kGroupHome => AppIcons.groupHome,
    kGroupCouple => AppIcons.groupCouple,
    'family' => AppIcons.groupFamily,
    'friends' => AppIcons.group,
    'office' => AppIcons.groupOffice,
    'party' => AppIcons.groupParty,
    kGroupOther => AppIcons.groupOther,
    _ => AppIcons.group,
  };
  return kind.icon == 0
      ? own
      : renderIcon(resolveStoredIcon(kind.icon, fallback: own));
}

/// A group type's emoji or icon, on the shared emoji-aware path.
Widget groupKindGlyph(GroupKind kind, double size, Color ink) =>
    kind.emoji.isNotEmpty
    ? EmojiGlyph(kind.emoji, size: size)
    : AppIcon(groupKindIcon(kind), size: size, color: ink);

/// A group type's 40dp tile, tinted by its own colour like a category's.
class GroupKindTile extends StatelessWidget {
  const GroupKindTile({super.key, required this.kind});

  final GroupKind kind;

  @override
  Widget build(BuildContext context) {
    final color = Color(kind.color);
    final glyph = glyphColorOnTile(
      color,
      AppIconTile.fillOf(
        context,
        style: AppIconTiles.medium,
        tint: color,
        alwaysFilled: true,
      ),
      Theme.of(context).brightness,
    );
    return AppIconTile(
      style: AppIconTiles.medium,
      tint: color,
      alwaysFilled: true,
      child: groupKindGlyph(kind, AppIconSize.row, glyph),
    );
  }
}

/// "You, Anish, Bina +1": who is in a group, in one line.
String groupMemberSummary(Group group, {int names = 3}) {
  final shown = group.members.take(names).map((m) => m.name).join(', ');
  final more = group.members.length - names;
  return more > 0 ? '$shown +$more' : shown;
}

/// The category an expense was filed under, or null (none, or deleted since).
Category? groupExpenseCategory(ExpenseStore store, GroupExpense e) {
  for (final c in store.categories) {
    if (c.id == e.categoryId) return c;
  }
  return null;
}

/// A tinted tile for rows that are not a category: receipts and payments.
Widget groupIconTile(IconData icon, Color tone) => AppIconTile(
  style: AppIconTiles.medium,
  tint: tone,
  alwaysFilled: true,
  child: AppIcon(icon, size: AppIconSize.row, color: tone),
);

/// The category's own tile, or a receipt when the expense has none.
Widget groupExpenseTile(ExpenseStore store, GroupExpense e, AppColors colors) {
  final category = groupExpenseCategory(store, e);
  return category == null
      ? groupIconTile(AppIcons.receipt, colors.accent)
      : CategoryTile(category: category);
}

/// Picks the day something happened, keeping the time of day so same-day
/// items stay in the order they were entered.
Future<DateTime?> pickGroupDate(BuildContext context, DateTime current) async {
  final day = await showAppDatePicker(
    context: context,
    initialDate: current,
    firstDate: DateTime(2020),
    lastDate: DateTime.now().add(const Duration(days: 365)),
  );
  if (day == null) return null;
  return DateTime(
    day.year,
    day.month,
    day.day,
    current.hour,
    current.minute,
    current.second,
    current.millisecond,
  );
}

/// "Label ............ Value ⌄" inside a form row: the label says what the
/// value means.
class GroupField extends StatelessWidget {
  const GroupField({
    super.key,
    required this.label,
    required this.value,
    this.chevron = true,
  });

  final String label;
  final String value;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Row(
      children: [
        Text(label, style: AppType.body.copyWith(color: colors.textSecondary)),
        const SizedBox(width: Spacing.md),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: AppType.body.copyWith(
              fontWeight: FontWeight.w500,
              color: colors.textPrimary,
            ),
          ),
        ),
        if (chevron) ...[
          const SizedBox(width: Spacing.xs),
          Icon(AppIcons.chevronDown, size: 20, color: colors.textSecondary),
        ],
      ],
    );
  }
}

/// A borderless one-line input inside a form row.
class GroupTextField extends StatelessWidget {
  const GroupTextField({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return TextField(
      controller: controller,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.done,
      onChanged: onChanged,
      cursorColor: colors.accent,
      style: AppType.body.copyWith(color: colors.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppType.body.copyWith(color: colors.textSecondary),
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        isDense: true,
      ),
    );
  }
}

/// The one avatar/tile + title + caption + trailing row of the group
/// screens, Ledger groups and the member lists. At least 56dp tall, 16dp
/// sides, the subtitle drawn by [MoneyLabel] so a masked amount keeps the
/// tight dots, and one merged semantics node (unless [mergeSemantics] is off
/// because the trailing widget is a button of its own).
class GroupRow extends StatelessWidget {
  const GroupRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.titleLines = 1,
    this.mergeSemantics = true,
  });

  /// Where a divider starts so it lines up with the titles.
  static const double dividerIndent = Spacing.lg + 40 + Spacing.md;

  /// The row never gets shorter than this, whatever it holds.
  static const double minHeight = 56;

  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Payments read as a sentence, so a long name may need a second line.
  final int titleLines;

  /// Off when [trailing] holds its own button, so TalkBack can still reach it.
  final bool mergeSemantics;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    Widget row = InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: minHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.lg,
            vertical: Spacing.md,
          ),
          child: Row(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: Spacing.md),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: titleLines,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      MoneyLabel(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: Spacing.sm),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
    if (mergeSemantics) {
      row = MergeSemantics(
        child: Semantics(button: onTap != null, child: row),
      );
    }
    return row;
  }
}

/// A trailing amount with a caption under it (or over it with
/// [captionFirst]), right-aligned. The amount is drawn by [MoneyLabel] and
/// scales down rather than clip; [amount] may be a masked string.
class GroupRowAmount extends StatelessWidget {
  const GroupRowAmount({
    super.key,
    required this.amount,
    required this.tone,
    this.caption,
    this.captionFirst = false,
  });

  final String amount;
  final Color tone;
  final String? caption;
  final bool captionFirst;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final amountText = amount.isEmpty
        ? null
        : FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: MoneyLabel(
              amount,
              maxLines: 1,
              style: AppType.amount.copyWith(color: tone),
            ),
          );
    final captionText = caption == null
        ? null
        : Text(
            caption!,
            maxLines: 1,
            style: AppType.caption.copyWith(
              color: captionFirst ? tone : colors.textSecondary,
            ),
          );
    final parts = captionFirst
        ? [?captionText, ?amountText]
        : [?amountText, ?captionText];
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 120),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < parts.length; i++) ...[
            if (i > 0) const SizedBox(height: 2),
            parts[i],
          ],
        ],
      ),
    );
  }
}

/// Sends the group's balances and expenses as plain text, since friends do
/// not have this data. Falls back to a copyable dialog where there is no
/// share sheet.
Future<void> shareGroupSummary(
  BuildContext context,
  ExpenseStore store,
  Group group,
) async {
  final summary = groupSummaryText(
    group,
    youName: store.userName.trim().isEmpty ? 'Me' : store.userName.trim(),
    format: (v) => '${store.currency} ${moneyNumber(v)}',
    date: appDayShort,
  );
  try {
    await SharePlus.instance.share(ShareParams(text: summary));
    return;
  } catch (_) {
    // Fall through to the text dialog.
  }
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(group.name),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(child: SelectableText(summary)),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: summary));
            if (ctx.mounted) Navigator.of(ctx).pop();
          },
          child: const Text('Copy & close'),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

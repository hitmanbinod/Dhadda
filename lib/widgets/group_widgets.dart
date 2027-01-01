// Pieces shared by the group screens: names, the expense tile, the list row
// and sharing a group's summary as text.
import 'package:flutter/material.dart';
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
import 'empty_state.dart';
import 'money_label.dart';
import 'page_top_bar.dart';
import 'popup_menu.dart';
import 'share_fallback.dart';

/// Money as the group screens show it: masked while amounts are hidden.
extension GroupMoney on ExpenseStore {
  String showMoney(double value) =>
      moneyOrHidden(value, hideBalance, currencySymbol);
}

/// "You" for the owner, otherwise the member's name.
String groupMemberLabel(Group group, String memberId) =>
    memberId == kYouMemberId ? kYouMemberName : group.memberName(memberId);

/// The icon of a group type that has no emoji: the picked one, or a built-in
/// type's own. Draw it through [renderIcon]; its code point can be stored.
IconData groupKindIcon(GroupKind kind) {
  final own = switch (kind.id) {
    kGroupTrip => AppIcons.groupTrip,
    kGroupHome => AppIcons.groupHome,
    kGroupCouple => AppIcons.groupCouple,
    'family' => AppIcons.groupFamily,
    'friends' => Icons.people_outline,
    'office' => AppIcons.groupOffice,
    'party' => AppIcons.groupParty,
    kGroupOther => AppIcons.groupOther,
    _ => Icons.groups_outlined,
  };
  return kind.icon == 0
      ? own
      : upgradeLegacyIcon(resolveStoredIcon(kind.icon, fallback: own));
}

/// A group type's emoji or icon, on the shared emoji-aware path.
Widget groupKindGlyph(GroupKind kind, double size, Color ink) =>
    kind.emoji.isNotEmpty
    ? EmojiGlyph(kind.emoji, size: size)
    : AppIcon(renderIcon(groupKindIcon(kind)), size: size, color: ink);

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
      child: groupKindGlyph(kind, AppIconSize.tile, glyph),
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
  child: AppIcon(icon, size: AppIconSize.tile, color: tone),
);

/// The category's own tile, or a receipt when the expense has none.
Widget groupExpenseTile(ExpenseStore store, GroupExpense e, AppColors colors) {
  final category = groupExpenseCategory(store, e);
  return category == null
      ? groupIconTile(AppIcons.receipt, colors.accent)
      : CategoryTile(category: category);
}

/// "Ana pays you", "You pay Ana", "Ana pays Bikash".
String groupPaysText(Group group, GroupTransfer t) => t.from == kYouMemberId
    ? 'You pay ${groupMemberLabel(group, t.to)}'
    : '${groupMemberLabel(group, t.from)} pays '
          '${t.to == kYouMemberId ? 'you' : groupMemberLabel(group, t.to)}';

/// "Ana paid you", "You paid Ana", "Ana paid Bikash".
String groupPaidText(Group group, GroupSettlement s) =>
    '${groupMemberLabel(group, s.fromMemberId)} paid '
    '${s.toMemberId == kYouMemberId ? 'you' : groupMemberLabel(group, s.toMemberId)}';

/// A group page whose group was deleted while it was open.
class GroupNotFound extends StatelessWidget {
  const GroupNotFound({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.of(context).background,
    body: const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageTopBar(title: 'Group'),
        Expanded(
          child: EmptyStateFill(
            icon: AppIcons.group,
            title: 'Group not found',
            message: 'It may have been deleted.',
            bottomInset: Spacing.xl,
          ),
        ),
      ],
    ),
  );
}

/// The one member chooser of the group forms. Returns the picked id.
Future<String?> pickGroupMember(
  BuildContext context, {
  required String title,
  required List<GroupMember> members,
  required String selectedId,
}) => showPopupChoice<String>(
  context: context,
  title: title,
  items: [
    for (final m in members)
      PopupItem(
        itemKey: Key('group-pick-${m.id}'),
        icon: AppIcons.person,
        label: m.name,
        selected: m.id == selectedId,
        onTap: () => Navigator.of(context).pop(m.id),
      ),
  ],
);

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
    this.chevronIcon = AppIcons.chevronDown,
  });

  final String label;
  final String value;
  final bool chevron;

  /// Down for a row that picks a value, right for a row that opens a page.
  final IconData chevronIcon;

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
          Icon(chevronIcon, size: 20, color: colors.textSecondary),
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
    this.textCapitalization = TextCapitalization.sentences,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final TextCapitalization textCapitalization;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return TextField(
      controller: controller,
      textCapitalization: textCapitalization,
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
/// screens, Ledger groups and the member lists. At least 60dp tall, on the
/// card's own edge, the subtitle drawn by [MoneyLabel] so a masked amount keeps the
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
    this.subtitleLines = 1,
    this.mergeSemantics = true,
    this.titleColor,
    this.inset = padding,
  });

  /// A sheet's rows start on the sheet's own edge: [sheetInset].
  final EdgeInsets inset;
  static const EdgeInsets sheetInset = EdgeInsets.symmetric(vertical: 6);

  /// The accent for a "New …" row; primary text otherwise.
  final Color? titleColor;

  /// Where a divider starts so it lines up with the titles.
  static const double dividerIndent = Spacing.cardInset + 40 + Spacing.md;

  /// The row never gets shorter than this, whatever it holds.
  static const double minHeight = 60;

  /// Above and below a 48dp button in a row that stays [minHeight] tall.
  static const double targetInset = (minHeight - Sizes.minTap) / 2;

  static const EdgeInsets padding = EdgeInsets.symmetric(
    horizontal: Spacing.cardInset,
    vertical: 10,
  );

  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Payments read as a sentence, so a long name may need a second line.
  final int titleLines;
  final int subtitleLines;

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
          padding: inset,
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
                      style: AppType.value.copyWith(
                        color: titleColor ?? colors.textPrimary,
                      ),
                    ),
                    if (subtitle != null)
                      MoneyLabel(
                        subtitle!,
                        maxLines: subtitleLines,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.label.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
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
    this.quiet = false,
  });

  /// Words in the amount's place ("Settled"): the caption size.
  final bool quiet;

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
              style: quiet
                  ? AppType.label.copyWith(
                      fontWeight: FontWeight.w500,
                      color: tone,
                    )
                  : AppType.value.copyWith(color: tone),
            ),
          );
    final captionText = caption == null
        ? null
        : Text(
            caption!,
            maxLines: 1,
            style: AppType.label.copyWith(
              color: captionFirst ? tone : colors.textSecondary,
            ),
          );
    final parts = captionFirst
        ? [?captionText, ?amountText]
        : [?amountText, ?captionText];
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: listAmountMax(context)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: parts,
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
  await showShareFallback(context, title: group.name, text: summary);
}

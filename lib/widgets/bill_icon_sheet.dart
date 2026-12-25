// "Choose icon" of the bill sheet: the shared icon grid and emoji picker over
// the sets made for bills.
import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import 'category_icon.dart';
import 'emoji_picker.dart';
import 'form/form.dart';

/// The emoji offered for a bill, in the order of [kBillIconKeys].
const kBillEmoji = [
  '⚡', '💧', '🌐', '📱', '📺', '🏠', //
  '🔥', '🗑️', '🛡️', '🎓', '🏦', '🎬',
  '🎵', '🏋️', '🏥', '🚗', '☁️', '🔧',
];

/// A bill's stored icon pair; two empty strings are the category's icon.
typedef BillIcon = ({String type, String value});

const BillIcon kBillCategoryIcon = (type: '', value: '');

/// Null when cancelled. [category] draws the first cell, which goes back to
/// the category's own icon.
Future<BillIcon?> showBillIconSheet(
  BuildContext context, {
  required BillIcon current,
  required Category category,
}) => showModalBottomSheet<BillIcon>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.of(context).surface2,
  barrierColor: SheetStyle.scrimOf(context),
  shape: SheetStyle.shape(context),
  builder: (_) => _BillIconSheet(current: current, category: category),
);

class _BillIconSheet extends StatefulWidget {
  const _BillIconSheet({required this.current, required this.category});

  final BillIcon current;
  final Category category;

  @override
  State<_BillIconSheet> createState() => _BillIconSheetState();
}

class _BillIconSheetState extends State<_BillIconSheet> {
  late BillIcon _choice = widget.current;
  late bool _emojiTab = widget.current.type == kAccountIconTypeEmoji;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isEmoji = _choice.type == kAccountIconTypeEmoji;
    return FormSheetShell(
      title: 'Choose icon',
      footer: FormSheetFooter(
        cta: 'Done',
        enabled: true,
        onSave: () => Navigator.of(context).pop(_choice),
        saveKey: const Key('bill-icon-done'),
      ),
      children: [
        FormSegmented(
          labels: const ['Icons', 'Emoji'],
          selectedIndex: _emojiTab ? 1 : 0,
          selectedColor: colors.accent,
          // Looking at the other tab changes nothing until one is tapped.
          onChanged: (i) => setState(() => _emojiTab = i == 1),
        ),
        const SizedBox(height: AppSpacing.page),
        if (_emojiTab)
          EmojiPicker(
            choices: kBillEmoji,
            paged: false,
            selected: isEmoji ? _choice.value : '',
            onSelected: (emoji) => setState(
              () => _choice = (type: kAccountIconTypeEmoji, value: emoji),
            ),
          )
        else
          FormIconGrid(
            paged: false,
            choices: [
              FormIconChoice(
                key: '',
                icon: AppIcons.category,
                glyphBuilder: (size, color) => CategoryIcon(
                  category: widget.category,
                  size: size,
                  color: color,
                ),
              ),
              for (final key in kBillIconKeys)
                FormIconChoice(
                  key: key,
                  icon: renderIcon(accountIconDataForKey(key)!),
                ),
            ],
            // While an emoji is chosen no icon is marked.
            selectedKey: isEmoji ? kAccountIconTypeEmoji : _choice.value,
            tint: widget.category.colorValue,
            semanticLabel: 'Icon',
            keyPrefix: 'bill-icon',
            keyForWidget: (key) => key.isEmpty ? 'category' : key,
            onSelected: (key) => setState(
              () => _choice = key.isEmpty
                  ? kBillCategoryIcon
                  : (type: kAccountIconTypeIcon, value: key),
            ),
          ),
      ],
    );
  }
}

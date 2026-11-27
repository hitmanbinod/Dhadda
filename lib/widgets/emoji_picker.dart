import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import 'picker_pager.dart';

/// The four curated emoji pages used by the account editor and avatar sheet.
const kEmojiPages = <List<String>>[
  ['🚀', '💎', '🌟', '🎯', '💰', '🏆', '💼', '🏦', '💳', '🏠'],
  ['🦊', '🐼', '🐧', '🦉', '🐢', '🐨', '🐰', '🐻', '🦁', '🐬'],
  ['🛒', '✈️', '🚗', '☕', '🎁', '🎓', '🏥', '🎬', '📚', '🛍️'],
  ['🌴', '🎨', '🎮', '🧾', '🪙', '📈', '🏢', '🌈', '🍀', '⚡'],
];

/// Most-recently-used emoji first, then the curated order with no duplicates.
List<String> orderedEmoji(List<String> recent) {
  final all = kEmojiPages.expand((page) => page).toList();
  final seen = <String>{};
  return [
    for (final emoji in recent)
      if (all.contains(emoji) && seen.add(emoji)) emoji,
    for (final emoji in all)
      if (seen.add(emoji)) emoji,
  ];
}

List<List<String>> _paged(List<String> recent) {
  final ordered = orderedEmoji(recent);
  return [
    for (var i = 0; i < ordered.length; i += 10)
      ordered.skip(i).take(10).toList(),
  ];
}

/// Four pages of ten emoji, recents first. There is no search field: the
/// curated set is small enough to page through.
class EmojiPicker extends StatelessWidget {
  const EmojiPicker({
    super.key,
    required this.selected,
    required this.onSelected,
    this.recent = const [],
  });

  final String selected;
  final ValueChanged<String> onSelected;

  /// Most-recently-used emoji, already limited to ten by the store.
  final List<String> recent;

  @override
  Widget build(BuildContext context) => PickerPager(
        pages: [
          for (final page in _paged(recent)) _grid(context, page),
        ],
        semanticLabel: 'Emoji pages',
      );

  Widget _grid(BuildContext context, List<String> emojis) => GridView.count(
        crossAxisCount: 5,
        crossAxisSpacing: AppSpacing.pickerGap,
        mainAxisSpacing: AppSpacing.pickerGap,
        shrinkWrap: true,
        primary: false,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final emoji in emojis)
            InkWell(
              key: ValueKey('account-emoji-$emoji'),
              onTap: () => onSelected(emoji),
              child: Container(
                width: AppSpacing.pickerTile,
                height: AppSpacing.pickerTile,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: emoji == selected
                      ? Border.all(
                          color: AppColors.of(context).accent,
                          width: Sizes.accountIconStroke,
                        )
                      : null,
                  borderRadius: BorderRadius.circular(Radii.icon),
                ),
                child: Text(
                  emoji,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 26, height: 1),
                ),
              ),
            ),
        ],
      );
}

import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../theme/icon_tokens.dart';
import '../theme/tokens.dart';
import 'app_icon.dart';
import 'picker_pager.dart';

/// The eight curated emoji pages used by the account editor and avatar sheet.
const kEmojiPages = <List<String>>[
  ['🚀', '💎', '🌟', '🎯', '💰', '🏆', '💼', '🏦', '💳', '🏠'],
  ['🦊', '🐼', '🐧', '🦉', '🐢', '🐨', '🐰', '🐻', '🦁', '🐬'],
  ['🛒', '✈️', '🚗', '☕', '🎁', '🎓', '🏥', '🎬', '📚', '🛍️'],
  ['🌴', '🎨', '🎮', '🧾', '🪙', '📈', '🏢', '🌈', '🍀', '⚡'],
  ['💵', '💸', '🏧', '📊', '📉', '🧮', '💹', '🤑', '🪪', '🔖'],
  ['🍛', '🥟', '🍜', '🍕', '🍔', '🍰', '🧃', '🍺', '🥬', '🍎'],
  ['🏡', '💡', '🚰', '🔥', '📶', '📱', '🧺', '🛠️', '🛋️', '🧹'],
  ['🚕', '🛵', '⛽', '🚌', '💊', '🩺', '🎟️', '👕', '💇', '🛕'],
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

List<List<String>> _paged(List<String> ordered) {
  return [
    for (var i = 0; i < ordered.length; i += 10)
      ordered.skip(i).take(10).toList(),
  ];
}

/// Eight pages of ten emoji, recents first. There is no search field: the
/// curated set is small enough to page through.
class EmojiPicker extends StatelessWidget {
  const EmojiPicker({
    super.key,
    required this.selected,
    required this.onSelected,
    this.recent = const [],
    this.choices,
    this.paged = true,
  });

  final String selected;
  final ValueChanged<String> onSelected;

  /// Most-recently-used emoji, already limited to ten by the store.
  final List<String> recent;

  /// A sheet's own emoji, in this order, in place of the curated pages (and
  /// of [recent]).
  final List<String>? choices;

  /// False shows every emoji at once, for a short set.
  final bool paged;

  @override
  Widget build(BuildContext context) {
    final all = choices ?? orderedEmoji(recent);
    if (!paged) return _grid(context, all);
    return PickerPager(
      pages: [for (final page in _paged(all)) _grid(context, page)],
      semanticLabel: 'Emoji',
    );
  }

  Widget _grid(BuildContext context, List<String> emojis) => GridView.count(
        padding: EdgeInsets.zero,
        // A short set keeps the icon grid's shape, so tabs do not jump.
        crossAxisCount: paged ? 5 : 6,
        crossAxisSpacing: paged ? AppSpacing.pickerGap : Spacing.md,
        mainAxisSpacing: paged ? AppSpacing.pickerGap : Spacing.md,
        shrinkWrap: true,
        primary: false,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final emoji in emojis)
            InkWell(
              key: ValueKey('account-emoji-$emoji'),
              onTap: () => onSelected(emoji),
              child: AppIconTile(
                style: AppIconObservedTiles.picker,
                active: emoji == selected,
                child: Text(
                  emoji,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: AppIconLiterals.emojiFont, height: 1),
                ),
              ),
            ),
        ],
      );
}

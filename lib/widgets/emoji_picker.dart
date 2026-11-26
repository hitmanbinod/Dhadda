import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'picker_pager.dart';

/// The three emoji pages used by both the account editor and the avatar sheet.
const kEmojiPages = <List<String>>[
  ['💼', '💰', '🏠', '🏦', '💳', '🛒', '✈️', '🎓', '🍽️', '🎁'],
  ['🦊', '🐼', '🐧', '🦉', '🐢', '🐨', '🐰', '🐻', '🦁', '🐬'],
  ['🚗', '☕', '🎮', '💎', '📈', '🏢', '🎬', '🏥', '🛍️', '📚'],
];

/// Search terms for every emoji in [kEmojiPages]. Adding a keyword here makes
/// it searchable in both pickers; no separate search index is needed.
const kEmojiKeywords = <String, List<String>>{
  '💼': ['work', 'business', 'briefcase', 'office', 'job'],
  '💰': ['money', 'cash', 'wallet', 'savings', 'finance', 'rich'],
  '🏠': ['home', 'house', 'housing', 'rent', 'family'],
  '🏦': ['bank', 'money', 'finance', 'savings'],
  '💳': ['card', 'payment', 'credit', 'debit', 'money'],
  '🛒': ['shopping', 'cart', 'groceries', 'store', 'buy'],
  '✈️': ['travel', 'flight', 'trip', 'holiday', 'plane', 'air'],
  '🎓': ['school', 'education', 'study', 'graduate', 'college'],
  '🍽️': ['food', 'restaurant', 'dining', 'meal', 'eat'],
  '🎁': ['gift', 'present', 'birthday', 'celebrate'],
  '🦊': ['fox', 'animal', 'cute', 'wild'],
  '🐼': ['panda', 'animal', 'cute', 'bear'],
  '🐧': ['penguin', 'animal', 'cute', 'bird'],
  '🦉': ['owl', 'animal', 'cute', 'bird', 'night'],
  '🐢': ['turtle', 'animal', 'cute', 'slow'],
  '🐨': ['koala', 'animal', 'cute', 'bear'],
  '🐰': ['rabbit', 'bunny', 'animal', 'cute'],
  '🐻': ['bear', 'animal', 'cute'],
  '🦁': ['lion', 'animal', 'cute', 'wild'],
  '🐬': ['dolphin', 'animal', 'cute', 'sea', 'water'],
  '🚗': ['car', 'travel', 'transport', 'drive', 'vehicle', 'auto'],
  '☕': ['coffee', 'drink', 'cafe', 'tea', 'break'],
  '🎮': ['game', 'gaming', 'play', 'console'],
  '💎': ['diamond', 'gem', 'jewel', 'luxury', 'value'],
  '📈': ['growth', 'chart', 'invest', 'stocks', 'up'],
  '🏢': ['office', 'building', 'work', 'company', 'business'],
  '🎬': ['movie', 'film', 'cinema', 'watch'],
  '🏥': ['health', 'hospital', 'medical', 'doctor'],
  '🛍️': ['shopping', 'bags', 'store', 'buy', 'retail'],
  '📚': ['books', 'study', 'read', 'education', 'library'],
};

List<String> searchEmoji(String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return const [];
  return [
    for (final page in kEmojiPages)
      for (final emoji in page)
        if (emoji.contains(q) ||
            (kEmojiKeywords[emoji] ?? const <String>[])
                .any((word) => word.contains(q) || q.contains(word)))
          emoji,
  ];
}

/// Emoji grid with a live keyword search. Searching collapses the three pages
/// into one results grid; clearing the field restores paging.
class EmojiPicker extends StatefulWidget {
  const EmojiPicker({
    super.key,
    required this.selected,
    required this.onSelected,
    this.searchKey = const Key('account-emoji-search'),
  });

  final String selected;
  final ValueChanged<String> onSelected;
  final Key searchKey;

  @override
  State<EmojiPicker> createState() => _EmojiPickerState();
}

class _EmojiPickerState extends State<EmojiPicker> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _clear() {
    _controller.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final results = searchEmoji(_query);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: AppSpacing.searchHeight,
          child: TextField(
            key: widget.searchKey,
            controller: _controller,
            onChanged: (value) => setState(() => _query = value),
            cursorColor: colors.accent,
            style: AppType.body.copyWith(color: colors.textPrimary),
            decoration: InputDecoration(
              hintText: 'Search emoji',
              hintStyle: AppType.body.copyWith(color: colors.textSecondary),
              prefixIcon: Icon(
                Icons.search,
                size: AppSpacing.popupInset,
                color: colors.textSecondary,
              ),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      key: const Key('account-emoji-search-clear'),
                      tooltip: 'Clear search',
                      icon: Icon(Icons.close, color: colors.textSecondary),
                      onPressed: _clear,
                  ),
              filled: true,
              fillColor: colors.field,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(Radii.input),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        SizedBox(height: AppSpacing.headingToCard),
        if (_query.isNotEmpty)
          results.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: AppSpacing.previewTile,
                  ),
                  child: Text(
                    'No emoji found.',
                    textAlign: TextAlign.center,
                    style: AppType.body.copyWith(color: colors.textSecondary),
                  ),
                )
              : _grid(results)
        else
          PickerPager(
            pages: [
              for (final page in kEmojiPages) _grid(page),
            ],
            semanticLabel: 'Emoji pages',
          ),
      ],
    );
  }

  Widget _grid(List<String> emojis) => GridView.count(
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
              onTap: () => widget.onSelected(emoji),
              child: Container(
                width: AppSpacing.pickerTile,
                height: AppSpacing.pickerTile,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: emoji == widget.selected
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

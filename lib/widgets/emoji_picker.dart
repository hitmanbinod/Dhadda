import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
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

/// Search terms for every emoji in [kEmojiPages]. Adding a keyword here makes
/// it searchable in both pickers; no separate search index is needed.
const kEmojiKeywords = <String, List<String>>{
  '🚀': ['rocket', 'launch', 'space', 'start', 'startup', 'travel'],
  '💎': ['diamond', 'gem', 'jewel', 'luxury', 'value'],
  '🌟': ['star', 'shine', 'favourite', 'highlight', 'best'],
  '🎯': ['target', 'goal', 'focus', 'aim', 'budget'],
  '💰': ['money', 'cash', 'wallet', 'savings', 'finance', 'rich'],
  '🏆': ['trophy', 'win', 'award', 'prize', 'success'],
  '💼': ['work', 'business', 'briefcase', 'office', 'job'],
  '🏦': ['bank', 'money', 'finance', 'savings'],
  '💳': ['card', 'payment', 'credit', 'debit', 'money'],
  '🏠': ['home', 'house', 'housing', 'rent', 'family'],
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
  '🛒': ['shopping', 'cart', 'groceries', 'store', 'buy'],
  '✈️': ['travel', 'flight', 'trip', 'holiday', 'plane', 'air'],
  '🚗': ['car', 'travel', 'transport', 'drive', 'vehicle', 'auto'],
  '☕': ['coffee', 'drink', 'cafe', 'tea', 'break'],
  '🎁': ['gift', 'present', 'birthday', 'celebrate'],
  '🎓': ['school', 'education', 'study', 'graduate', 'college'],
  '🏥': ['health', 'hospital', 'medical', 'doctor'],
  '🎬': ['movie', 'film', 'cinema', 'watch'],
  '📚': ['books', 'study', 'read', 'education', 'library'],
  '🛍️': ['shopping', 'bags', 'store', 'buy', 'retail'],
  '🌴': ['palm', 'beach', 'holiday', 'tree', 'island'],
  '🎨': ['art', 'paint', 'creative', 'design', 'colour'],
  '🎮': ['game', 'gaming', 'play', 'console'],
  '🧾': ['receipt', 'bill', 'invoice', 'expense', 'paper'],
  '🪙': ['coin', 'money', 'crypto', 'savings', 'gold'],
  '📈': ['growth', 'chart', 'invest', 'stocks', 'up'],
  '🏢': ['office', 'building', 'work', 'company', 'business'],
  '🌈': ['rainbow', 'colour', 'hope', 'sky'],
  '🍀': ['clover', 'luck', 'fortune', 'green'],
  '⚡': ['lightning', 'power', 'energy', 'bolt', 'fast'],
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

List<List<String>> _paged(List<String> recent) {
  final ordered = orderedEmoji(recent);
  return [
    for (var i = 0; i < ordered.length; i += 10)
      ordered.skip(i).take(10).toList(),
  ];
}

/// Emoji grid with a live keyword search. Searching collapses the four pages
/// into one results grid; clearing the field restores the smart-ordered pages.
class EmojiPicker extends StatefulWidget {
  const EmojiPicker({
    super.key,
    required this.selected,
    required this.onSelected,
    this.searchKey = const Key('account-emoji-search'),
    this.recent = const [],
  });

  final String selected;
  final ValueChanged<String> onSelected;
  final Key searchKey;

  /// Most-recently-used emoji, already limited to ten by the store.
  final List<String> recent;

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
          height: 44,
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
              for (final page in _paged(widget.recent)) _grid(page),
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

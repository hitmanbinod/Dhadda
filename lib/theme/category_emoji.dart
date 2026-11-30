/// Emoji chosen for a category, keyed by category id. Kept in settings, like
/// the account icon/emoji recents, because the category record only holds an
/// icon code point. Non-emoji categories have no entry and keep their icon.
abstract final class CategoryEmoji {
  static final Map<String, String> values = {};

  static String? of(String id) => values[id];
}

import 'package:flutter/material.dart';

import '../../models.dart';
import '../../theme/app_spacing.dart';
import '../../theme/category_palette.dart';
import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';
import '../account_icon.dart';
import '../emoji_picker.dart';
import '../picker_pager.dart';
import '../segmented_tabs.dart';
import 'sheet_style.dart';

/// Which glyph library a creation sheet offers. Accounts use the named 40-icon
/// set; categories and events use the existing 24 Material glyphs. Colours are
/// only chosen by the Edit category sheet, as a palette key.
enum FormIconSet { account, category, event }

/// The immutable result of a creation/edit sheet. [iconValue] is a named
/// account key, a single emoji, or `code:<codePoint>` for a category/event
/// glyph. [colorKey] is only set by the Edit category sheet.
class FormSheetValue {
  final String name;
  final String iconType;
  final String iconValue;
  final String? colorKey;

  const FormSheetValue({
    required this.name,
    required this.iconType,
    required this.iconValue,
    this.colorKey,
  });

  int? get iconCodePoint {
    if (iconType == kAccountIconTypeEmoji) return null;
    if (iconValue.startsWith('code:')) {
      return int.tryParse(iconValue.substring(5));
    }
    return accountIconDataForKey(iconValue)?.codePoint;
  }

  IconData get iconData {
    if (iconType == kAccountIconTypeEmoji) return Icons.emoji_emotions_outlined;
    final code = iconCodePoint;
    if (code != null) {
      for (final choice in kIconChoices) {
        if (choice.codePoint == code) return choice;
      }
      for (final choice in kAccountIconChoices) {
        if (choice.value.codePoint == code) return choice.value;
      }
    }
    return accountIconDataForKey(iconValue) ??
        Icons.account_balance_wallet_outlined;
  }
}

/// Opens the one creation sheet used by New category, New event, Add account
/// and any future add/customise flow. Resizes with the keyboard so the CTA
/// stays visible.
Future<FormSheetValue?> showFormSheet(
  BuildContext context, {
  required String title,
  required String namePlaceholder,
  required FormIconSet iconSet,
  required String cta,
  String? initialName,
  Key? nameKey,
  Key? ctaKey,
  Iterable<String> existingNames = const [],
  List<String> recentIcons = const [],
  List<String> recentEmoji = const [],
  String? initialIconType,
  String? initialIconValue,
  String? initialColorKey,
  bool showColorPicker = false,
  String? deleteLabel,
  VoidCallback? onDelete,
  Key? deleteKey,
}) {
  return showModalBottomSheet<FormSheetValue>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (context) => FormSheet(
      title: title,
      namePlaceholder: namePlaceholder,
      iconSet: iconSet,
      cta: cta,
      initialName: initialName,
      nameKey: nameKey,
      ctaKey: ctaKey,
      existingNames: existingNames,
      recentIcons: recentIcons,
      recentEmoji: recentEmoji,
      initialIconType: initialIconType,
      initialIconValue: initialIconValue,
      initialColorKey: initialColorKey,
      showColorPicker: showColorPicker,
      deleteLabel: deleteLabel,
      onDelete: onDelete,
      deleteKey: deleteKey,
    ),
  );
}

class FormSheet extends StatefulWidget {
  const FormSheet({
    super.key,
    required this.title,
    required this.namePlaceholder,
    required this.iconSet,
    required this.cta,
    this.initialName,
    this.nameKey,
    this.ctaKey,
    this.existingNames = const [],
    this.recentIcons = const [],
    this.recentEmoji = const [],
    this.initialIconType,
    this.initialIconValue,
    this.initialColorKey,
    this.showColorPicker = false,
    this.deleteLabel,
    this.onDelete,
    this.deleteKey,
  });

  final String title;
  final String namePlaceholder;
  final FormIconSet iconSet;
  final String cta;
  final String? initialName;
  final Key? nameKey;
  final Key? ctaKey;

  /// Names already in use; a case-insensitive match keeps the CTA disabled.
  final Iterable<String> existingNames;
  final List<String> recentIcons;
  final List<String> recentEmoji;

  /// Edit-sheet inputs: the current icon and palette key are preselected.
  final String? initialIconType;
  final String? initialIconValue;
  final String? initialColorKey;
  final bool showColorPicker;
  final String? deleteLabel;
  final VoidCallback? onDelete;
  final Key? deleteKey;

  @override
  State<FormSheet> createState() => _FormSheetState();
}

class _FormSheetState extends State<FormSheet> {
  late final TextEditingController _name;
  late String _type;
  late String _iconValue;
  late String _emoji;
  late String _colorKey;

  bool get _isEmoji => _type == kAccountIconTypeEmoji;

  /// Reads the live controller on every build and on submit, never a value
  /// captured when the sheet was opened.
  bool _nameAvailable(String name) {
    if (name.isEmpty) return false;
    final key = name.toLowerCase();
    return !widget.existingNames.any((n) => n.trim().toLowerCase() == key);
  }

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName ?? '');
    _type = widget.initialIconType ?? kAccountIconTypeIcon;
    _iconValue = widget.iconSet == FormIconSet.account
        ? (widget.initialIconValue ?? kAccountIconChoices.first.key)
        : 'code:${kIconChoices.first.codePoint}';
    if (widget.initialIconValue != null && _type != kAccountIconTypeEmoji) {
      _iconValue = widget.initialIconValue!;
    }
    _emoji = _type == kAccountIconTypeEmoji
        ? (widget.initialIconValue ?? '')
        : '';
    _colorKey = CategoryPalette.isValid(widget.initialColorKey)
        ? widget.initialColorKey!
        : kCategoryColorKeys.first;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (!_nameAvailable(name) || (_isEmoji && _emoji.isEmpty)) return;
    Navigator.of(context).pop(
      FormSheetValue(
        name: name,
        iconType: _type,
        iconValue: _isEmoji ? _emoji : _iconValue,
        colorKey: widget.showColorPicker ? _colorKey : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final enabled = _nameAvailable(_name.text.trim()) &&
        (!_isEmoji || _emoji.isNotEmpty);
    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.page,
            DesignTokens.accountSheetTopPadding,
            AppSpacing.page,
            MediaQuery.viewInsetsOf(context).bottom +
                DesignTokens.accountSheetBottomPadding,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetStyle.handle(colors),
              const SizedBox(height: Spacing.md),
              Text(
                widget.title,
                style: AppType.title.copyWith(
                  fontSize: DesignTokens.formSheetTitleSize,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: Spacing.md),
              Row(
                children: [
                  _preview(colors),
                  const SizedBox(width: Spacing.md),
                  Expanded(child: _nameField(colors)),
                ],
              ),
              const SizedBox(height: Spacing.md),
              SegmentedTabs(
                labels: const ['Icons', 'Emoji'],
                selectedIndex: _isEmoji ? 1 : 0,
                height: DesignTokens.formSheetSwitchHeight,
                lightPill: true,
                selectedColor: colors.accent,
                onChanged: (i) => setState(
                  () => _type = i == 1
                      ? kAccountIconTypeEmoji
                      : kAccountIconTypeIcon,
                ),
              ),
              const SizedBox(height: AppSpacing.page),
              if (_isEmoji)
                EmojiPicker(
                  selected: _emoji,
                  recent: widget.recentEmoji,
                  onSelected: (emoji) => setState(() => _emoji = emoji),
                )
              else
                _iconPicker(colors),
              if (widget.showColorPicker) ...[
                const SizedBox(height: Spacing.md),
                _colorRow(colors),
              ],
              const SizedBox(height: Spacing.md),
              if (widget.onDelete != null)
                Row(
                  children: [
                    TextButton(
                      key: widget.deleteKey ?? const Key('form-sheet-delete'),
                      onPressed: () {
                        widget.onDelete!();
                        Navigator.of(context).pop();
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: colors.expense,
                        minimumSize: const Size(Sizes.minTap, Sizes.minTap),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: AppType.body.copyWith(
                          fontSize: DesignTokens.formSheetCtaSize,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: Text(widget.deleteLabel ?? 'Delete'),
                    ),
                    const Spacer(),
                    _saveButton(colors, enabled),
                  ],
                )
              else
                Align(
                  alignment: Alignment.centerRight,
                  child: _saveButton(colors, enabled),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _saveButton(AppColors colors, bool enabled) => TextButton(
        key: widget.ctaKey ?? const Key('form-sheet-cta'),
        onPressed: enabled ? _submit : null,
        style: TextButton.styleFrom(
          foregroundColor: colors.accent,
          minimumSize: const Size(Sizes.minTap, Sizes.minTap),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: AppType.body.copyWith(
            fontSize: DesignTokens.formSheetCtaSize,
            fontWeight: FontWeight.w600,
          ),
        ),
        child: Text(widget.cta),
      );

  /// Eight round swatches from the existing category colour tokens. The
  /// selected key gets a 2dp ring with a 3dp gap; the swatch itself stays 32dp.
  Widget _colorRow(AppColors colors) => Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(
              'Color',
              style: AppType.body.copyWith(
                fontSize: DesignTokens.formAmountCaptionSize,
                color: colors.textPrimary,
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final key in kCategoryColorKeys)
                    _colorSwatch(colors, key),
                ],
              ),
            ),
          ),
        ],
      );

  Widget _colorSwatch(AppColors colors, String key) {
    final selected = key == _colorKey;
    return InkWell(
      key: Key('category-color-$key'),
      onTap: () => setState(() => _colorKey = key),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Container(
          width: selected ? 42 : 32,
          height: selected ? 42 : 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: selected
                ? Border.all(width: 2, color: colors.accent)
                : null,
          ),
          child: Center(
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: CategoryPalette.shade(key),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _preview(AppColors colors) {
    final tint = widget.showColorPicker
        ? CategoryPalette.shade(_colorKey)
        : colors.accent;
    final iconColor = widget.showColorPicker ? tint : colors.textSecondary;
    return Container(
      width: DesignTokens.formSheetPreviewTile,
      height: DesignTokens.formSheetPreviewTile,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: DesignTokens.formSheetFillAlpha),
        borderRadius: BorderRadius.circular(
          DesignTokens.formSheetPreviewRadius,
        ),
      ),
      child: Center(
        child: widget.iconSet == FormIconSet.account
            ? AccountIcon(
                key: const Key('account-icon-preview'),
                iconType: _type,
                iconValue: _isEmoji ? _emoji : _iconValue,
                size: DesignTokens.formPaymentIconSize * 2,
                color: iconColor,
              )
            : Icon(
                _isEmoji
                    ? Icons.emoji_emotions_outlined
                    : _iconFor(_iconValue),
                size: DesignTokens.formPaymentIconSize * 2,
                color: iconColor,
              ),
      ),
    );
  }

  IconData _iconFor(String value) {
    final code = int.tryParse(value.replaceFirst('code:', ''));
    if (code != null) {
      for (final choice in kIconChoices) {
        if (choice.codePoint == code) return choice;
      }
      for (final choice in kAccountIconChoices) {
        if (choice.value.codePoint == code) return choice.value;
      }
    }
    return accountIconDataForKey(value) ?? Icons.category;
  }

  Widget _nameField(AppColors colors) => SizedBox(
        height: DesignTokens.formSheetNameFieldHeight,
        child: TextField(
          key: widget.nameKey ?? const Key('form-sheet-name'),
          controller: _name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          onChanged: (_) => setState(() {}),
          cursorColor: colors.accent,
          style: AppType.body.copyWith(
            fontSize: DesignTokens.accountSheetNameSize,
            color: colors.textPrimary,
          ),
          decoration: InputDecoration(
            hintText: widget.namePlaceholder,
            hintStyle: AppType.body.copyWith(
              fontSize: DesignTokens.accountSheetNameSize,
              color: colors.textSecondary,
            ),
            filled: true,
            fillColor: colors.field,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(
                DesignTokens.formSheetNameRadius,
              ),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      );

  Widget _iconPicker(AppColors colors) {
    final account = widget.iconSet == FormIconSet.account;
    final values = kIconChoices.map((i) => 'code:${i.codePoint}').toList();
    // Income seeds keep their account glyph; make sure editing one still
    // shows that glyph as the selected tile.
    final current = widget.initialIconValue;
    if (current != null &&
        !account &&
        current.startsWith('code:') &&
        !values.contains(current)) {
      values.insert(0, current);
    }
    final ordered = account ? orderedAccountIconKeys(widget.recentIcons) : values;
    final pages = <Widget>[];
    for (var i = 0; i < ordered.length; i += 10) {
      pages.add(
        GridView.count(
          crossAxisCount: 5,
          crossAxisSpacing: AppSpacing.pickerGap,
          mainAxisSpacing: AppSpacing.pickerGap,
          shrinkWrap: true,
          primary: false,
          physics: const NeverScrollableScrollPhysics(),
          children: [for (final key in ordered.skip(i).take(10)) _tile(colors, key)],
        ),
      );
    }
    return PickerPager(
      pages: pages,
      semanticLabel: 'Icon pages',
    );
  }

  Widget _tile(AppColors colors, String key) {
    final selected = key == _iconValue;
    return InkWell(
      key: Key(widget.iconSet == FormIconSet.account
          ? 'account-icon-$key'
          : 'form-icon-${key.replaceFirst('code:', '')}'),
      onTap: () => setState(() => _iconValue = key),
      child: Center(
        child: Container(
          width: AppSpacing.pickerTile,
          height: AppSpacing.pickerTile,
          decoration: BoxDecoration(
            border: selected
                ? Border.all(
                    color: colors.accent,
                    width: Sizes.accountIconStroke,
                  )
                : null,
            borderRadius: BorderRadius.circular(Radii.icon),
          ),
          child: IconTheme(
            data: IconThemeData(
              weight: key == kAccountIconAll ? 700 : 400,
            ),
            child: Icon(
              _iconFor(key),
              size: Sizes.accountIcon,
              color: colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

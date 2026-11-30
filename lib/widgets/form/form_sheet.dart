import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_spacing.dart';
import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';
import '../emoji_picker.dart';
import '../popup_menu.dart';
import 'form_sections.dart';
import 'sheet_style.dart';

/// Which glyph library a sheet offers. Accounts use the named 40-icon set;
/// categories and events use the existing Material glyphs; payment methods
/// have no icon picker.
enum FormIconSet { account, category, event, none }

/// The immutable result of a sheet. Optional fields stay at their neutral
/// values when the caller did not ask for that section, so existing callers
/// keep reading only name/type/value.
class FormSheetValue {
  const FormSheetValue({
    required this.name,
    required this.iconType,
    required this.iconValue,
    this.note = '',
    this.budget = 0,
    this.type = '',
    this.colorValue,
  });

  final String name;
  final String iconType;
  final String iconValue;
  final String note;
  final double budget;
  final String type;
  final int? colorValue;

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

/// The one shared bottom sheet used by every Batch 1 form. It resizes with
/// the keyboard, scrolls, and never grows past 92% of the screen height.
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
  bool showColorPicker = false,
  int? initialColorValue,
  String colorKeyPrefix = 'category-color',
  bool showNoteField = false,
  String initialNote = '',
  Key? noteKey,
  bool showBudgetField = false,
  double initialBudget = 0,
  Key? budgetKey,
  bool showTypePicker = false,
  String initialType = '',
  List<String> typeOptions = const [],
  Key? typeKey,
  String? useDefaultLabel,
  VoidCallback? onUseDefault,
  Key? useDefaultKey,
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
      showColorPicker: showColorPicker,
      initialColorValue: initialColorValue,
      colorKeyPrefix: colorKeyPrefix,
      showNoteField: showNoteField,
      initialNote: initialNote,
      noteKey: noteKey,
      showBudgetField: showBudgetField,
      initialBudget: initialBudget,
      budgetKey: budgetKey,
      showTypePicker: showTypePicker,
      initialType: initialType,
      typeOptions: typeOptions,
      typeKey: typeKey,
      useDefaultLabel: useDefaultLabel,
      onUseDefault: onUseDefault,
      useDefaultKey: useDefaultKey,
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
    this.showColorPicker = false,
    this.initialColorValue,
    this.colorKeyPrefix = 'category-color',
    this.showNoteField = false,
    this.initialNote = '',
    this.noteKey,
    this.showBudgetField = false,
    this.initialBudget = 0,
    this.budgetKey,
    this.showTypePicker = false,
    this.initialType = '',
    this.typeOptions = const [],
    this.typeKey,
    this.useDefaultLabel,
    this.onUseDefault,
    this.useDefaultKey,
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

  final String? initialIconType;
  final String? initialIconValue;

  final bool showColorPicker;
  final int? initialColorValue;
  final String colorKeyPrefix;
  final bool showNoteField;
  final String initialNote;
  final Key? noteKey;
  final bool showBudgetField;
  final double initialBudget;
  final Key? budgetKey;
  final bool showTypePicker;
  final String initialType;
  final List<String> typeOptions;
  final Key? typeKey;
  final String? useDefaultLabel;
  final VoidCallback? onUseDefault;
  final Key? useDefaultKey;

  final String? deleteLabel;
  final VoidCallback? onDelete;
  final Key? deleteKey;

  @override
  State<FormSheet> createState() => _FormSheetState();
}

class _FormSheetState extends State<FormSheet> {
  late final TextEditingController _name;
  late final TextEditingController _note;
  late final TextEditingController _budget;
  late final TextEditingController _typeCtrl;
  late String _type;
  late String _iconValue;
  late String _emoji;
  late int _colorValue;
  late String _paymentType;

  bool get _isEmoji => _type == kAccountIconTypeEmoji;

  bool _nameAvailable(String name) {
    if (name.isEmpty) return false;
    final key = name.toLowerCase();
    return !widget.existingNames.any((n) => n.trim().toLowerCase() == key);
  }

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName ?? '');
    _note = TextEditingController(text: widget.initialNote);
    _budget = TextEditingController(
      text: widget.initialBudget > 0
          ? widget.initialBudget.toStringAsFixed(0)
          : '',
    );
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
    _colorValue = widget.initialColorValue ?? kColorChoices[5];
    _paymentType = widget.initialType.isEmpty
        ? (widget.typeOptions.isNotEmpty ? widget.typeOptions.first : '')
        : widget.initialType;
    _typeCtrl = TextEditingController(text: _paymentType);
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    _budget.dispose();
    _typeCtrl.dispose();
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
        note: widget.showNoteField ? _note.text : '',
        budget: widget.showBudgetField
            ? (double.tryParse(_budget.text.trim().replaceAll(',', '')) ?? 0)
                  .clamp(0, double.infinity)
                  .toDouble()
            : 0,
        type: widget.showTypePicker ? _paymentType : '',
        colorValue: widget.showColorPicker ? _colorValue : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final enabled =
        _nameAvailable(_name.text.trim()) && (!_isEmoji || _emoji.isNotEmpty);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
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
                    Expanded(child: _nameField()),
                ],
              ),
                if (widget.showNoteField) ...[
                  const SizedBox(height: Spacing.md),
                  FormSheetField(
                    label: 'Note',
                    controller: _note,
                    fieldKey: widget.noteKey ?? const Key('form-sheet-note'),
                    onChanged: (_) => setState(() {}),
                  ),
                ],
                if (widget.showBudgetField) ...[
              const SizedBox(height: Spacing.md),
                  FormSheetField(
                    label: 'Budget',
                    controller: _budget,
                    fieldKey:
                        widget.budgetKey ?? const Key('form-sheet-budget'),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    onChanged: (_) => setState(() {}),
                  ),
                ],
                if (widget.showTypePicker) ...[
                  const SizedBox(height: Spacing.md),
                  _typeField(colors),
                ],
                if (widget.iconSet != FormIconSet.none) ...[
                  const SizedBox(height: Spacing.md),
                  FormSegmented(
                labels: const ['Icons', 'Emoji'],
                selectedIndex: _isEmoji ? 1 : 0,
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
                    _iconGrid(colors),
                ],
              if (widget.showColorPicker) ...[
                const SizedBox(height: Spacing.md),
                  _sectionLabel('Colour', colors),
                  const SizedBox(height: Spacing.xs),
                  FormColourSwatches(
                    selected: _colorValue,
                    onSelected: (value) => setState(() => _colorValue = value),
                    keyPrefix: widget.colorKeyPrefix,
                  ),
              ],
              const SizedBox(height: Spacing.md),
                FormSheetFooter(
                  cta: widget.cta,
                  enabled: enabled,
                  saveKey: widget.ctaKey ?? const Key('form-sheet-cta'),
                  onSave: _submit,
                  secondary: [
                    if (widget.onUseDefault != null)
                      TextButton(
                        key: widget.useDefaultKey ??
                            const Key('form-color-use-default'),
                        onPressed: () {
                          setState(() => _colorValue = 0);
                          widget.onUseDefault!();
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: colors.textSecondary,
                          minimumSize: const Size(Sizes.minTap, Sizes.minTap),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          widget.useDefaultLabel ?? 'Use default',
                          style: AppType.button.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                  ],
                  delete: widget.onDelete == null
                      ? null
                      : TextButton(
                          key:
                              widget.deleteKey ??
                              const Key('form-sheet-delete'),
                      onPressed: () {
                        widget.onDelete!();
                        Navigator.of(context).pop();
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: colors.expense,
                        minimumSize: const Size(Sizes.minTap, Sizes.minTap),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(widget.deleteLabel ?? 'Delete'),
                    ),
                ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _sectionLabel(String label, AppColors colors) => Semantics(
    header: true,
    child: Text(
      label,
      style: AppType.caption.copyWith(color: colors.textSecondary),
        ),
      );

  Widget _nameField() => FormSheetField(
    label: 'Name',
    controller: _name,
    hint: widget.namePlaceholder,
    fieldKey: widget.nameKey ?? const Key('form-sheet-name'),
    textCapitalization: TextCapitalization.words,
    onChanged: (_) => setState(() {}),
    onSubmitted: (_) => _submit(),
  );

  /// The Type row is the same shared field as Name, with a chevron affordance;
  /// the key stays on the row so the existing popup menu still opens on tap.
  Widget _typeField(AppColors colors) => InkWell(
        key: widget.typeKey ?? const Key('form-sheet-type'),
        onTap: () async {
          final picked = await showPopupChoice<String>(
            context: context,
            items: [
              for (final t in widget.typeOptions)
                PopupItem(
                  icon: renderPaymentIcon(t),
                  label: t,
                  selected: t == _paymentType,
                  onTap: () => Navigator.of(context).pop(t),
                ),
            ],
          );
          if (picked == null || !mounted) return;
          setState(() {
            _paymentType = picked;
            _typeCtrl.text = picked;
          });
        },
        child: IgnorePointer(
          child: FormSheetField(
            label: 'Type',
            controller: _typeCtrl,
            fieldKey: const Key('form-sheet-type-field'),
            trailingIcon: AppIcons.chevronDown,
            trailingIconColor: colors.textSecondary,
          ),
        ),
      );

  Widget _preview(AppColors colors) {
    final tint = widget.showColorPicker && _colorValue != 0
        ? Color(_colorValue)
        : colors.accent;
    final account = widget.iconSet == FormIconSet.account;
    final value = _isEmoji
        ? _emoji
        : account
        ? _iconValue
        : 'code:${int.tryParse(_iconValue.replaceFirst('code:', '')) ?? kIconChoices.first.codePoint}';
    return FormPreviewTile(
      icon: widget.iconSet == FormIconSet.none
          ? renderPaymentIcon(_paymentType)
          : _iconFor(value),
      tint: tint,
      accountKeyValue: account || _isEmoji ? value : null,
                iconType: _type,
    );
  }

  IconData _iconFor(String value) {
    final code = int.tryParse(value.replaceFirst('code:', ''));
    if (code != null) {
      for (final choice in kIconChoices) {
        if (choice.codePoint == code) return renderIcon(choice);
      }
      for (final choice in kAccountIconChoices) {
        if (choice.value.codePoint == code) return renderIcon(choice.value);
      }
      for (final page in kCategoryIconPages) {
        for (final icon in page) {
          if (icon.codePoint == code) return icon;
        }
      }
    }
    return renderIcon(accountIconDataForKey(value) ?? AppIcons.category);
  }

  Widget _iconGrid(AppColors colors) {
    final tint = widget.showColorPicker && _colorValue != 0
        ? Color(_colorValue)
        : colors.accent;
    final account = widget.iconSet == FormIconSet.account;
    // Categories and events now pick from the same four-page outlined set as
    // accounts. Keys stay `code:<codePoint>`; selections are still stored as
    // a code point by the callers.
    final values = account
        ? <String>[]
        : kCategoryIconPages
            .expand((page) => page)
            .map((icon) => 'code:${icon.codePoint}')
            .toList();
    final current = widget.initialIconValue;
    if (!account && current != null && current.startsWith('code:')) {
      final upgraded = renderIcon(_iconFor(current));
      final upgradedKey = 'code:${upgraded.codePoint}';
      if (!values.contains(upgradedKey)) values.insert(0, upgradedKey);
    }
    final ordered = account
        ? orderedAccountIconKeys(widget.recentIcons)
        : values;
    return FormIconGrid(
      choices: [
        for (final key in ordered)
          FormIconChoice(
            key: key,
            icon: account
                ? (accountIconDataForKey(key) ??
                      Icons.account_balance_wallet_outlined)
                : _iconFor(key),
        ),
      ],
      selectedKey: _isEmoji ? '' : _iconValue,
      // Old filled code points must still highlight their new outlined tile.
      selectedIcon: account || _isEmoji
          ? null
          : renderIcon(_iconFor(_iconValue)),
      tint: tint,
      onSelected: (key) => setState(() => _iconValue = key),
      semanticLabel: 'Icon pages',
      keyPrefix: account ? 'account-icon' : 'form-icon',
      keyForWidget: account ? null : (key) => key.replaceFirst('code:', ''),
    );
  }
}

/// The footer shared by every form sheet: Cancel text on the left, optional
/// secondary text actions beside it, and a filled accent pill CTA on the
/// right. Disabled CTA keeps the neutral field fill.
class FormSheetFooter extends StatelessWidget {
  const FormSheetFooter({
    super.key,
    required this.cta,
    required this.enabled,
    required this.onSave,
    required this.saveKey,
    this.delete,
    this.secondary,
    this.cancelKey,
  });

  final String cta;
  final bool enabled;
  final VoidCallback? onSave;
  final Key saveKey;

  /// Destructive text action (Delete) in edit sheets.
  final Widget? delete;

  /// Extra text actions (e.g. "Use default colour") beside Cancel.
  final List<Widget>? secondary;
  final Key? cancelKey;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final actions = <Widget>[
      TextButton(
        key: cancelKey ?? const Key('form-sheet-cancel'),
        onPressed: () => Navigator.of(context).pop(),
        style: TextButton.styleFrom(
          foregroundColor: colors.accent,
          minimumSize: const Size(Sizes.minTap, Sizes.minTap),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          'Cancel',
          style: AppType.button.copyWith(color: colors.accent),
        ),
      ),
      ?delete,
      ...?secondary,
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Spacing.sm,
              children: actions,
            ),
          ),
        ),
        FilledButton(
          key: saveKey,
          onPressed: enabled ? onSave : null,
          style: FilledButton.styleFrom(
            backgroundColor: colors.accent,
            disabledBackgroundColor: colors.field,
            foregroundColor: colors.onAccent,
            disabledForegroundColor: colors.textSecondary,
            minimumSize: const Size(Sizes.minTap, Sizes.minTap),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 32),
            shape: const StadiumBorder(),
        ),
          child: Text(cta),
      ),
      ],
    );
  }
}

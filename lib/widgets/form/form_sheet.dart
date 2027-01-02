import 'package:flutter/material.dart';

import '../../app_dates.dart';
import '../../format.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_spacing.dart';
import '../../theme/palette.dart';
import '../../theme/shape.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';
import '../app_icon.dart';
import '../emoji_picker.dart';
import '../popup_menu.dart';
import '../section_header.dart';
import 'amount_field.dart';
import 'form_sections.dart';
import 'sheet_style.dart';

/// Which glyph library a sheet offers. Accounts use the named 40-icon set;
/// categories and events use the existing Material glyphs; payment methods
/// have no icon picker.
enum FormIconSet { account, category, event, none }

/// One choice in a shared picker row. The caller supplies the label and an
/// optional icon; [value] is returned unchanged in the sheet result.
class FormSheetPickerOption {
  const FormSheetPickerOption({
    required this.value,
    required this.label,
    this.icon,
    this.iconWidget,
  });

  final String value;
  final String label;
  final IconData? icon;
  final Widget? iconWidget;
}

/// A filled picker row. Tapping it opens the existing shared popup menu.
class FormSheetPicker {
  const FormSheetPicker({
    required this.id,
    required this.label,
    required this.options,
    required this.initialValue,
    this.fieldKey,
  });

  final String id;
  final String label;
  final List<FormSheetPickerOption> options;
  final String initialValue;
  final Key? fieldKey;
}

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
    this.amount = 0,
    this.dateTime,
    this.switchValue = false,
    this.pickers = const {},
  });

  final String name;
  final String iconType;
  final String iconValue;
  final String note;
  final double budget;
  final String type;
  final int? colorValue;

  /// Parsed with the same [parseAmount] rule the legacy dialogs used.
  final double amount;

  /// Combined Date + Time value; no new data-model field is involved.
  final DateTime? dateTime;
  final bool switchValue;

  /// Selected option value for each [FormSheetPicker.id].
  final Map<String, String> pickers;

  int? get iconCodePoint {
    if (iconType == kAccountIconTypeEmoji) return null;
    if (iconValue.startsWith('code:')) {
      return int.tryParse(iconValue.substring(5));
    }
    return accountIconDataForKey(iconValue)?.codePoint;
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
  String? initialSymbol,
  bool showColorPicker = false,
  int? initialColorValue,
  String colorKeyPrefix = 'category-color',
  bool showNoteField = false,
  String initialNote = '',
  Key? noteKey,
  bool showBudgetField = false,
  double initialBudget = 0,
  Key? budgetKey,
  bool focusBudget = false,
  bool showTypePicker = false,
  String initialType = '',
  List<String> typeOptions = const [],
  Key? typeKey,
  VoidCallback? onUseDefault,
  Key? useDefaultKey,
  VoidCallback? onDelete,
  Key? deleteKey,
  String? subtitle,
  bool showNameField = true,
  String nameLabel = 'Name',
  int nameMinLength = 1,
  bool showAmountField = false,
  double? initialAmount,
  Key? amountKey,
  bool showDateTimeRow = false,
  DateTime? initialDateTime,
  DateTime? dateFirstDate,
  DateTime? dateLastDate,
  Key? dateKey,
  Key? timeKey,
  bool showSwitchField = false,
  String switchLabel = 'Remind once',
  bool initialSwitchValue = false,
  Key? switchKey,
  List<FormSheetPicker> pickers = const [],
  List<List<String>> distinctPickerGroups = const [],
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
      initialSymbol: initialSymbol,
      showColorPicker: showColorPicker,
      initialColorValue: initialColorValue,
      colorKeyPrefix: colorKeyPrefix,
      showNoteField: showNoteField,
      initialNote: initialNote,
      noteKey: noteKey,
      showBudgetField: showBudgetField,
      initialBudget: initialBudget,
      budgetKey: budgetKey,
      focusBudget: focusBudget,
      showTypePicker: showTypePicker,
      initialType: initialType,
      typeOptions: typeOptions,
      typeKey: typeKey,
      onUseDefault: onUseDefault,
      useDefaultKey: useDefaultKey,
      onDelete: onDelete,
      deleteKey: deleteKey,
      subtitle: subtitle,
      showNameField: showNameField,
      nameLabel: nameLabel,
      nameMinLength: nameMinLength,
      showAmountField: showAmountField,
      initialAmount: initialAmount,
      amountKey: amountKey,
      showDateTimeRow: showDateTimeRow,
      initialDateTime: initialDateTime,
      dateFirstDate: dateFirstDate,
      dateLastDate: dateLastDate,
      dateKey: dateKey,
      timeKey: timeKey,
      showSwitchField: showSwitchField,
      switchLabel: switchLabel,
      initialSwitchValue: initialSwitchValue,
      switchKey: switchKey,
      pickers: pickers,
      distinctPickerGroups: distinctPickerGroups,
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
    this.initialSymbol,
    this.showColorPicker = false,
    this.initialColorValue,
    this.colorKeyPrefix = 'category-color',
    this.showNoteField = false,
    this.initialNote = '',
    this.noteKey,
    this.showBudgetField = false,
    this.initialBudget = 0,
    this.budgetKey,
    this.focusBudget = false,
    this.showTypePicker = false,
    this.initialType = '',
    this.typeOptions = const [],
    this.typeKey,
    this.onUseDefault,
    this.useDefaultKey,
    this.onDelete,
    this.deleteKey,
    this.subtitle,
    this.showNameField = true,
    this.nameLabel = 'Name',
    this.nameMinLength = 1,
    this.showAmountField = false,
    this.initialAmount,
    this.amountKey,
    this.showDateTimeRow = false,
    this.initialDateTime,
    this.dateFirstDate,
    this.dateLastDate,
    this.dateKey,
    this.timeKey,
    this.showSwitchField = false,
    this.switchLabel = 'Remind once',
    this.initialSwitchValue = false,
    this.switchKey,
    this.pickers = const [],
    this.distinctPickerGroups = const [],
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

  /// Drawn as text in place of the initial icon.
  final String? initialSymbol;

  final bool showColorPicker;
  final int? initialColorValue;
  final String colorKeyPrefix;
  final bool showNoteField;
  final String initialNote;
  final Key? noteKey;
  final bool showBudgetField;
  final double initialBudget;
  final Key? budgetKey;

  /// Opens with the keyboard on the Budget field.
  final bool focusBudget;
  final bool showTypePicker;
  final String initialType;
  final List<String> typeOptions;
  final Key? typeKey;

  /// Shows "Use default" at the end of the "Colour" heading.
  final VoidCallback? onUseDefault;
  final Key? useDefaultKey;

  /// Shows the trash button on the title row.
  final VoidCallback? onDelete;
  final Key? deleteKey;

  final String? subtitle;
  final bool showNameField;
  final String nameLabel;
  final int nameMinLength;
  final bool showAmountField;
  final double? initialAmount;
  final Key? amountKey;
  final bool showDateTimeRow;
  final DateTime? initialDateTime;
  final DateTime? dateFirstDate;
  final DateTime? dateLastDate;
  final Key? dateKey;
  final Key? timeKey;
  final bool showSwitchField;
  final String switchLabel;
  final bool initialSwitchValue;
  final Key? switchKey;
  final List<FormSheetPicker> pickers;
  final List<List<String>> distinctPickerGroups;

  @override
  State<FormSheet> createState() => _FormSheetState();
}

class _FormSheetState extends State<FormSheet> {
  late final TextEditingController _name;
  late final TextEditingController _note;
  late final TextEditingController _budget;
  late final TextEditingController _typeCtrl;
  late final TextEditingController _amount;
  late final TextEditingController _dateCtrl;
  late final TextEditingController _timeCtrl;
  late String _type;
  late String _iconValue;
  late String _emoji;
  late int _colorValue;
  late String _paymentType;
  late DateTime? _dateTime;
  late TimeOfDay? _time;
  late bool _switch;
  late Map<String, String> _pickerValues;
  late Map<String, TextEditingController> _pickerCtrls;

  bool get _isEmoji => _type == kAccountIconTypeEmoji;

  bool _nameAvailable(String name) {
    if (name.trim().length < widget.nameMinLength) return false;
    final key = name.trim().toLowerCase();
    return !widget.existingNames.any((n) => n.trim().toLowerCase() == key);
  }

  bool get _sectionsValid {
    if (widget.showAmountField && parseAmount(_amount.text) == null) {
      return false;
    }
    if (widget.showDateTimeRow &&
        _dateTime == null &&
        (!widget.showSwitchField || _switch)) {
      return false;
    }
    if (widget.showSwitchField && _switch && _dateTime == null) return false;
    for (final group in widget.distinctPickerGroups) {
      final values = group.map((id) => _pickerValues[id] ?? '').toList();
      if (values.any((value) => value.isEmpty)) return false;
      if (values.toSet().length != values.length) return false;
    }
    for (final picker in widget.pickers) {
      if ((_pickerValues[picker.id] ?? '').isEmpty) return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName ?? '');
    _note = TextEditingController(text: widget.initialNote);
    _budget = TextEditingController(
      text: widget.initialBudget > 0 ? plainMoney(widget.initialBudget) : '',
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
    // Events have no emoji storage: the tab is hidden and an emoji can never
    // be picked (and silently dropped) there.
    if (widget.iconSet == FormIconSet.event && _type == kAccountIconTypeEmoji) {
      _type = kAccountIconTypeIcon;
      _emoji = '';
    }
    _colorValue = widget.initialColorValue ?? kColorChoices[5];
    _paymentType = widget.initialType.isEmpty
        ? (widget.typeOptions.isNotEmpty ? widget.typeOptions.first : '')
        : widget.initialType;
    _typeCtrl = TextEditingController(text: _paymentType);
    _amount = TextEditingController(
      text: widget.initialAmount == null
          ? ''
          : amountInputText(widget.initialAmount!),
    );
    _dateTime = widget.initialDateTime;
    _time = _dateTime == null ? null : TimeOfDay.fromDateTime(_dateTime!);
    _dateCtrl = TextEditingController(
      text: _dateTime == null ? '' : dayStr(_dateTime!),
    );
    _timeCtrl = TextEditingController();
    _switch = widget.initialSwitchValue;
    _pickerValues = {
      for (final picker in widget.pickers) picker.id: picker.initialValue,
    };
    _pickerCtrls = {
      for (final picker in widget.pickers)
        picker.id: TextEditingController(text: _pickerLabel(picker)),
    };
  }

  String _pickerLabel(FormSheetPicker picker) => picker.options
      .where((option) => option.value == _pickerValues[picker.id])
      .map((option) => option.label)
      .firstWhere((_) => true, orElse: () => '');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // TimeOfDay.format needs MaterialLocalizations, which is not available in
    // initState. Fill the initial value once the inherited theme is in place.
    if (_time != null && _timeCtrl.text.isEmpty) {
      _timeCtrl.text = _time!.format(context);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    _budget.dispose();
    _typeCtrl.dispose();
    _amount.dispose();
    _dateCtrl.dispose();
    _timeCtrl.dispose();
    for (final controller in _pickerCtrls.values) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Saving a prefilled value unchanged keeps the stored number exactly.
  double _amountValue() {
    final initial = widget.initialAmount;
    if (initial != null && _amount.text == amountInputText(initial)) {
      return initial;
    }
    return parseAmount(_amount.text) ?? 0;
  }

  double _budgetValue() {
    if (widget.initialBudget > 0 &&
        _budget.text == plainMoney(widget.initialBudget)) {
      return widget.initialBudget;
    }
    return parseAmount(_budget.text) ?? 0;
  }

  void _submit() {
    final name = _name.text.trim();
    final nameOk = !widget.showNameField || _nameAvailable(name);
    if (!nameOk || (_isEmoji && _emoji.isEmpty) || !_sectionsValid) return;
    Navigator.of(context).pop(
      FormSheetValue(
        name: name,
        iconType: _type,
        iconValue: _isEmoji ? _emoji : _iconValue,
        note: widget.showNoteField ? _note.text : '',
        budget: widget.showBudgetField ? _budgetValue() : 0,
        type: widget.showTypePicker ? _paymentType : '',
        colorValue: widget.showColorPicker ? _colorValue : null,
        amount: widget.showAmountField ? _amountValue() : 0,
        dateTime: widget.showDateTimeRow ? _dateTime : null,
        switchValue: widget.showSwitchField ? _switch : true,
        pickers: Map<String, String>.from(_pickerValues),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final nameOk = !widget.showNameField || _nameAvailable(_name.text.trim());
    final enabled =
        nameOk && (!_isEmoji || _emoji.isNotEmpty) && _sectionsValid;
    return FormSheetShell(
      title: widget.title,
      subtitle: widget.subtitle,
      onDelete: widget.onDelete == null
          ? null
          : () {
              widget.onDelete!();
              Navigator.of(context).pop();
            },
      deleteKey: widget.deleteKey,
      footer: _footer(enabled),
      children: [
        if (widget.showNameField)
          Row(
            children: [
              _preview(colors),
              const SizedBox(width: Spacing.md),
              Expanded(child: _nameField()),
            ],
          ),
        if (widget.showAmountField) ...[
          const SizedBox(height: Spacing.md),
          FormSheetField(
            label: 'Amount',
            controller: _amount,
            fieldKey: widget.amountKey ?? const Key('form-sheet-amount'),
            prefixText: '${displaySymbol()} ',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: const [AmountInputFormatter()],
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {}),
          ),
        ],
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
            fieldKey: widget.budgetKey ?? const Key('form-sheet-budget'),
            autofocus: widget.focusBudget,
            prefixText: '${displaySymbol()} ',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: const [AmountInputFormatter()],
            onChanged: (_) => setState(() {}),
          ),
        ],
        if (widget.showTypePicker) ...[
          const SizedBox(height: Spacing.md),
          _typeField(colors),
        ],
        if (widget.showSwitchField) ...[
          const SizedBox(height: Spacing.md),
          _switchField(colors),
        ],
        if (widget.showDateTimeRow) ...[
          const SizedBox(height: Spacing.md),
          Row(
            children: [
              Expanded(child: _dateField(colors)),
              const SizedBox(width: Spacing.sm),
              Expanded(child: _timeField(colors)),
            ],
          ),
        ],
        for (final picker in widget.pickers) ...[
          const SizedBox(height: Spacing.md),
          _pickerField(picker, colors),
        ],
        if (widget.iconSet != FormIconSet.none) ...[
          const SizedBox(height: Spacing.md),
          if (widget.iconSet != FormIconSet.event) ...[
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
          ],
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
          if (widget.onUseDefault == null) ...[
            _sectionLabel('Colour', colors),
            const SizedBox(height: Spacing.xs),
          ] else
            Row(
              children: [
                Expanded(child: _sectionLabel('Colour', colors)),
                SectionHeaderAction(
                  'Use default',
                  key:
                      widget.useDefaultKey ??
                      const Key('form-color-use-default'),
                  flushEnd: true,
                  onPressed: () {
                    setState(() => _colorValue = 0);
                    widget.onUseDefault!();
                  },
                ),
              ],
            ),
          FormColourSwatches(
            selected: _colorValue,
            onSelected: (value) => setState(() => _colorValue = value),
            keyPrefix: widget.colorKeyPrefix,
          ),
        ],
      ],
    );
  }

  Widget _footer(bool enabled) => FormSheetFooter(
    cta: widget.cta,
    enabled: enabled,
    saveKey: widget.ctaKey ?? const Key('form-sheet-cta'),
    onSave: _submit,
  );

  Widget _sectionLabel(String label, AppColors colors) => Semantics(
    header: true,
    child: Text(
      label,
      style: AppType.caption.copyWith(color: colors.textSecondary),
    ),
  );

  Widget _nameField() => FormSheetField(
    label: widget.nameLabel,
    controller: _name,
    hint: widget.namePlaceholder,
    fieldKey: widget.nameKey ?? const Key('form-sheet-name'),
    textCapitalization: TextCapitalization.words,
    onChanged: (_) => setState(() {}),
    onSubmitted: (_) => _submit(),
  );

  Widget _dateField(AppColors colors) => InkWell(
    key: widget.dateKey ?? const Key('form-sheet-date'),
    onTap: () async {
      final now = DateTime.now();
      final picked = await showAppDatePicker(
        context: context,
        initialDate: _dateTime ?? now,
        firstDate: widget.dateFirstDate ?? DateTime(2020),
        lastDate: widget.dateLastDate ?? now.add(const Duration(days: 365)),
      );
      if (picked == null || !mounted) return;
      setState(() {
        final time = _time ?? TimeOfDay.fromDateTime(picked);
        _dateTime = DateTime(
          picked.year,
          picked.month,
          picked.day,
          time.hour,
          time.minute,
        );
        _dateCtrl.text = dayStr(_dateTime!);
      });
    },
    child: IgnorePointer(
      child: FormSheetField(
        label: 'Date',
        controller: _dateCtrl,
        fieldKey: const Key('form-sheet-date-field'),
        trailingIcon: AppIcons.calendar,
        trailingIconColor: colors.textSecondary,
      ),
    ),
  );

  Widget _timeField(AppColors colors) => InkWell(
    key: widget.timeKey ?? const Key('form-sheet-time'),
    onTap: () async {
      final picked = await showTimePicker(
        context: context,
        initialTime: _time ?? const TimeOfDay(hour: 9, minute: 0),
      );
      if (picked == null || !mounted) return;
      setState(() {
        _time = picked;
        _timeCtrl.text = picked.format(context);
        if (_dateTime != null) {
          _dateTime = DateTime(
            _dateTime!.year,
            _dateTime!.month,
            _dateTime!.day,
            picked.hour,
            picked.minute,
          );
        }
      });
    },
    child: IgnorePointer(
      child: FormSheetField(
        label: 'Time',
        controller: _timeCtrl,
        fieldKey: const Key('form-sheet-time-field'),
        trailingIcon: AppIcons.time,
        trailingIconColor: colors.textSecondary,
      ),
    ),
  );

  Widget _switchField(AppColors colors) => Container(
    key: widget.switchKey ?? const Key('form-sheet-switch'),
    height: formFieldHeight,
    padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: AppShape.of(context).cornerRadius(formFieldRadius),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            widget.switchLabel,
            style: AppType.body.copyWith(
              fontSize: 16,
              color: colors.textPrimary,
            ),
          ),
        ),
        Switch(
          value: _switch,
          activeThumbColor: colors.accent,
          onChanged: (value) => setState(() => _switch = value),
        ),
      ],
    ),
  );

  Widget _pickerField(FormSheetPicker picker, AppColors colors) => InkWell(
    key: picker.fieldKey ?? Key('form-sheet-picker-${picker.id}'),
    onTap: () async {
      final picked = await showPopupChoice<String>(
        context: context,
        title: picker.label,
        items: [
          for (final option in picker.options)
            PopupItem(
              icon: option.icon,
              iconWidget: option.iconWidget,
              label: option.label,
              selected: option.value == _pickerValues[picker.id],
              onTap: () => Navigator.of(context).pop(option.value),
            ),
        ],
      );
      if (picked == null || !mounted) return;
      setState(() {
        _pickerValues[picker.id] = picked;
        _pickerCtrls[picker.id]!.text = _pickerLabel(picker);
      });
    },
    child: IgnorePointer(
      child: FormSheetField(
        label: picker.label,
        controller: _pickerCtrls[picker.id]!,
        fieldKey: Key('form-sheet-picker-field-${picker.id}'),
        trailingIcon: AppIcons.chevronDown,
        trailingIconColor: colors.textSecondary,
      ),
    ),
  );

  /// The Type row is the same shared field as Name, with a chevron affordance;
  /// the key stays on the row so the existing popup menu still opens on tap.
  Widget _typeField(AppColors colors) => InkWell(
    key: widget.typeKey ?? const Key('form-sheet-type'),
    onTap: () async {
      final picked = await showPopupChoice<String>(
        context: context,
        title: 'Type',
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
    // On the Emoji tab with nothing picked yet, keep showing the selected
    // icon instead of the empty-value wallet fallback.
    final showEmoji = _isEmoji && _emoji.isNotEmpty;
    final value = showEmoji
        ? _emoji
        : account
        ? _iconValue
        : 'code:${int.tryParse(_iconValue.replaceFirst('code:', '')) ?? kIconChoices.first.codePoint}';
    return FormPreviewTile(
      symbol: !showEmoji && _iconValue == widget.initialIconValue
          ? widget.initialSymbol
          : null,
      icon: widget.iconSet == FormIconSet.none
          ? renderPaymentIcon(_paymentType)
          : formIconFor(value),
      tint: tint,
      accountKeyValue: account || showEmoji ? value : null,
      iconType: showEmoji ? kAccountIconTypeEmoji : kAccountIconTypeIcon,
    );
  }

  Widget _iconGrid(AppColors colors) => SheetIconGrid(
    account: widget.iconSet == FormIconSet.account,
    selected: _iconValue,
    isEmoji: _isEmoji,
    initialValue: widget.initialIconValue,
    initialSymbol: widget.initialSymbol,
    recentIcons: widget.recentIcons,
    tint: widget.showColorPicker && _colorValue != 0
        ? Color(_colorValue)
        : colors.accent,
    onSelected: (key) => setState(() => _iconValue = key),
  );
}

/// The Material icon a picker value stands for: `code:<codePoint>` or a named
/// account key.
IconData storedIconFor(String value) {
  final code = int.tryParse(value.replaceFirst('code:', ''));
  return code != null
      ? resolveStoredIcon(code, fallback: Icons.category_outlined)
      : accountIconDataForKey(value) ?? Icons.category_outlined;
}

/// The glyph a picker value draws.
IconData formIconFor(String value) => renderIcon(storedIconFor(value));

/// The paged icon grid of a sheet: the named account set, else the category and
/// event set as `code:<codePoint>` values.
class SheetIconGrid extends StatelessWidget {
  const SheetIconGrid({
    super.key,
    required this.selected,
    required this.tint,
    required this.onSelected,
    this.account = false,
    this.isEmoji = false,
    this.initialValue,
    this.initialSymbol,
    this.recentIcons = const [],
  });

  final String selected;
  final Color tint;
  final ValueChanged<String> onSelected;
  final bool account;

  /// An emoji is chosen instead: no icon is highlighted.
  final bool isEmoji;

  /// The value the sheet opened with; it always has a tile.
  final String? initialValue;
  final String? initialSymbol;
  final List<String> recentIcons;

  @override
  Widget build(BuildContext context) {
    // Categories and events now pick from the same eight-page outlined set as
    // accounts. Keys stay `code:<codePoint>`; selections are still stored as
    // a code point by the callers.
    final values = account
        ? <String>[]
        : kCategoryIconPages
              .expand((page) => page)
              .map((icon) => 'code:${icon.codePoint}')
              .toList();
    final current = initialValue;
    if (!account && current != null && current.startsWith('code:')) {
      // The key is what gets stored, so it is the Material code point.
      final upgraded = upgradeLegacyIcon(storedIconFor(current));
      final upgradedKey = 'code:${upgraded.codePoint}';
      if (!values.contains(upgradedKey)) values.insert(0, upgradedKey);
    }
    final ordered = account ? orderedAccountIconKeys(recentIcons) : values;
    return FormIconGrid(
      choices: [
        for (final key in ordered)
          FormIconChoice(
            key: key,
            icon: account
                ? (accountIconDataForKey(key) ??
                      Icons.account_balance_wallet_outlined)
                : formIconFor(key),
            symbol: key == initialValue ? initialSymbol : null,
          ),
      ],
      selectedKey: isEmoji ? '' : selected,
      // Old filled code points must still highlight their new outlined tile.
      selectedIcon: account || isEmoji
          ? null
          : formIconFor(selected),
      tint: tint,
      onSelected: onSelected,
      semanticLabel: 'Icon',
      keyPrefix: account ? 'account-icon' : 'form-icon',
      keyForWidget: account ? null : (key) => key.replaceFirst('code:', ''),
    );
  }
}

/// The footer shared by every form sheet: one text action on the left edge
/// (Cancel unless [leftAction] replaces it) and a filled accent pill CTA on
/// the right edge, nothing else. Disabled CTA keeps the neutral field fill.
class FormSheetFooter extends StatelessWidget {
  const FormSheetFooter({
    super.key,
    required this.cta,
    required this.enabled,
    required this.onSave,
    required this.saveKey,
    this.leftAction,
    this.cancelKey,
    this.showCancel = true,
  });

  /// Sheets that close by swiping down leave the Cancel button out.
  final bool showCancel;

  final String cta;
  final bool enabled;
  final VoidCallback? onSave;
  final Key saveKey;

  /// A sheet's own left action (Custom, Deny) in place of Cancel.
  final ({Key key, String label, VoidCallback onPressed})? leftAction;
  final Key? cancelKey;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final action =
        leftAction ??
        (showCancel
            ? (
                key: cancelKey ?? const Key('form-sheet-cancel'),
                label: 'Cancel',
                onPressed: () => Navigator.of(context).pop(),
              )
            : null);
    final save = FilledButton(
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
    );
    // Alone, it reaches both edges of the sheet, as the card above it does.
    if (action == null) return SizedBox(width: double.infinity, child: save);
    // Side by side, the two on the sheet's edges; when large text leaves no
    // room for both, the action drops under the CTA instead of overflowing.
    return OverflowBar(
      alignment: MainAxisAlignment.spaceBetween,
      overflowAlignment: OverflowBarAlignment.end,
      overflowDirection: VerticalDirection.up,
      overflowSpacing: Spacing.sm,
      children: [
        TextButton(
          key: action.key,
          onPressed: action.onPressed,
          // No side padding: the text starts on the sheet's edge.
          style: TextButton.styleFrom(
            foregroundColor: colors.accent,
            minimumSize: const Size(Sizes.minTap, Sizes.minTap),
            padding: EdgeInsets.zero,
            alignment: Alignment.centerLeft,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            action.label,
            style: AppType.button.copyWith(color: colors.accent),
          ),
        ),
        save,
      ],
    );
  }
}

/// The chrome every form sheet shares: safe area, 92% max height, 20dp side
/// padding with the keyboard inset, the handle, the [FormSheetTitle] with an
/// optional 14sp caption and the [children], which scroll, then the [footer]
/// (normally a [FormSheetFooter]) held above the keyboard. [FormSheet] and the
/// Split sheet are both built on it.
class FormSheetShell extends StatelessWidget {
  const FormSheetShell({
    super.key,
    required this.title,
    required this.children,
    required this.footer,
    this.subtitle,
    this.onDelete,
    this.deleteKey,
    this.itemCount = 0,
    this.itemBuilder,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final Widget? footer;

  /// A long body, built as it scrolls into view, after [children].
  final int itemCount;
  final IndexedWidgetBuilder? itemBuilder;
  final VoidCallback? onDelete;
  final Key? deleteKey;

  /// The least height, above the keyboard, at which the footer is held.
  static const _minPinned = 240.0;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final minPinned = MediaQuery.textScalerOf(context).scale(_minPinned);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            // The footer stays above the keyboard while the body scrolls.
            // Where that leaves too little body, it scrolls with the rest.
            final pinned =
                footer != null && box.maxHeight - keyboard >= minPinned;
            final end = [const SizedBox(height: Spacing.md), ?footer];
            const edges = EdgeInsets.fromLTRB(
              AppSpacing.page,
              DesignTokens.accountSheetTopPadding,
              AppSpacing.page,
              0,
            );
            final head = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SheetStyle.handle(colors),
                const SizedBox(height: Spacing.xs),
                FormSheetTitle(
                  title,
                  subtitle: subtitle,
                  onDelete: onDelete,
                  deleteKey: deleteKey,
                ),
                SizedBox(height: subtitle == null ? Spacing.xs : Spacing.md),
                ...children,
                if (!pinned && itemBuilder == null) ...end,
              ],
            );
            final builder = itemBuilder;
            return Padding(
              padding: EdgeInsets.only(
                bottom: keyboard + DesignTokens.accountSheetBottomPadding,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Flexible(
                    child: builder == null
                        ? SingleChildScrollView(padding: edges, child: head)
                        : ListView.builder(
                            shrinkWrap: true,
                            padding: edges,
                            itemCount: itemCount + (pinned ? 1 : 2),
                            itemBuilder: (context, i) {
                              if (i == 0) return head;
                              if (i <= itemCount) return builder(context, i - 1);
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: end,
                              );
                            },
                          ),
                  ),
                  if (pinned)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.page,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: end,
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A sheet's title row, with the optional delete button. The row is at least
/// 48dp tall with or without the button, so the title never moves, and the
/// trash glyph ends on the sheet's right edge.
class FormSheetTitle extends StatelessWidget {
  const FormSheetTitle(
    this.title, {
    super.key,
    this.subtitle,
    this.onDelete,
    this.deleteKey,
  });

  final String title;

  /// A 14sp caption directly under the title.
  final String? subtitle;
  final VoidCallback? onDelete;
  final Key? deleteKey;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final style = AppType.title.copyWith(
      fontSize: DesignTokens.formSheetTitleSize,
      fontWeight: FontWeight.w700,
      color: colors.textPrimary,
    );
    final line =
        MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;
    final inset = line < Sizes.minTap ? (Sizes.minTap - line) / 2 : 0.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              top: inset,
              bottom: subtitle == null ? inset : 0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: onDelete == null ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: AppType.body.copyWith(
                      fontSize: 14,
                      color: colors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (onDelete != null) ...[
          const SizedBox(width: Spacing.sm),
          SizedBox(
            width: Sizes.minTap,
            height: line + inset * 2,
            child: IconButton(
              key: deleteKey ?? const Key('form-sheet-delete'),
              tooltip: 'Delete',
              onPressed: onDelete,
              padding: EdgeInsets.zero,
              alignment: Alignment.centerRight,
              icon: AppIcon(AppIcons.delete, color: colors.expense),
            ),
          ),
        ],
      ],
    );
  }
}

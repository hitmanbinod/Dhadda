// Password prompt for encrypted backups (Phase 3, additive).
// The password is never stored: it lives in these controllers only,
// goes straight into the KDF, and is discarded with the sheet. Auto backup
// keeps the key made from it (`sync/auto_backup.dart`).
import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'form/form_sections.dart';
import 'form/form_sheet.dart';
import 'form/sheet_style.dart';

/// Asks for a backup password in the shared form sheet. When [confirm] is
/// true (export), asks twice and only enables "Encrypt" on a non-empty match,
/// saying "Passwords do not match." as soon as both fields hold different
/// text. Returns the password, or null when dismissed. Shows no strength
/// meter on purpose: any memorable passphrase beats the 4-digit app PIN by
/// orders of magnitude.
Future<String?> askBackupPassword(
  BuildContext context, {
  required bool confirm,
  String title = 'Encrypt backup',
  String subtitle = 'Use a passphrase you will remember. It is not your PIN.',
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (_) => BackupPasswordSheet(
      confirm: confirm,
      title: confirm ? title : 'Decrypt backup',
      subtitle: confirm ? subtitle : null,
    ),
  );
}

class BackupPasswordSheet extends StatefulWidget {
  final bool confirm;
  final String title;
  final String? subtitle;

  const BackupPasswordSheet({
    super.key,
    required this.confirm,
    required this.title,
    this.subtitle,
  });

  @override
  State<BackupPasswordSheet> createState() => _BackupPasswordSheetState();
}

class _BackupPasswordSheetState extends State<BackupPasswordSheet> {
  final _first = TextEditingController();
  final _second = TextEditingController();

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  bool get _mismatch =>
      widget.confirm && _second.text.isNotEmpty && _first.text != _second.text;

  bool get _ok =>
      _first.text.isNotEmpty &&
      (!widget.confirm || _first.text == _second.text);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return FormSheetShell(
      title: widget.title,
      subtitle: widget.subtitle,
      footer: FormSheetFooter(
        cta: widget.confirm ? 'Encrypt' : 'Decrypt',
        enabled: _ok,
        saveKey: const Key('backup-password-save'),
        onSave: () => Navigator.of(context).pop(_first.text),
      ),

      children: [
        FormSheetField(
          fieldKey: const Key('backup-password-first'),
          label: 'Backup password',
          controller: _first,
          obscureText: true,
          autofocus: true,
          textInputAction:
              widget.confirm ? TextInputAction.next : TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: widget.confirm || !_ok
              ? null
              : (_) => Navigator.of(context).pop(_first.text),
        ),
        if (widget.confirm) ...[
          const SizedBox(height: Spacing.md),
          FormSheetField(
            fieldKey: const Key('backup-password-second'),
            label: 'Repeat password',
            controller: _second,
            obscureText: true,
            onChanged: (_) => setState(() {}),
          ),
          if (_mismatch)
            Padding(
              padding: const EdgeInsets.only(top: Spacing.sm),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  'Passwords do not match.',
                  key: const Key('backup-password-mismatch'),
                  style: AppType.caption.copyWith(color: colors.expense),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

// Part 3: add / edit one QR card. The image is picked from the gallery and
// copied into app-private storage on Save; only a short masked reference is
// stored, never a full account number.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../qr_cards.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/form/form.dart';
import '../widgets/qr_image.dart';

class QrCardEditorScreen extends StatefulWidget {
  final ExpenseStore store;
  final QrCard? card;

  const QrCardEditorScreen({
    super.key,
    required this.store,
    this.card,
  });

  @override
  State<QrCardEditorScreen> createState() => _QrCardEditorScreenState();
}

class _QrCardEditorScreenState extends State<QrCardEditorScreen> {
  late final TextEditingController _label;
  late final TextEditingController _holder;
  late final TextEditingController _ref;
  Uint8List? _picked;

  @override
  void initState() {
    super.initState();
    _label = TextEditingController(text: widget.card?.label ?? '');
    _holder = TextEditingController(text: widget.card?.holder ?? '');
    _ref = TextEditingController(text: widget.card?.maskedRef ?? '');
  }

  @override
  void dispose() {
    _label.dispose();
    _holder.dispose();
    _ref.dispose();
    super.dispose();
  }

  bool get _hasImage =>
      _picked != null || (widget.card?.imagePath.isNotEmpty ?? false);

  bool get _canSave =>
      _label.text.trim().isNotEmpty &&
      _holder.text.trim().isNotEmpty &&
      _hasImage;

  Future<void> _pickImage() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (mounted) setState(() => _picked = bytes);
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(context, 'Could not open that image.');
      }
    }
  }

  Future<void> _save() async {
    if (!_canSave) return;
    if (widget.card == null) {
      await widget.store.addQrCard(
        label: _label.text,
        holder: _holder.text,
        maskedRef: _ref.text,
        imageBytes: _picked!,
      );
    } else {
      await widget.store.updateQrCard(
        widget.card!.copyWith(
          label: _label.text,
          holder: _holder.text,
          maskedRef: _ref.text,
        ),
        imageBytes: _picked,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      body: FormScaffold(
        title: widget.card == null ? 'Add QR card' : 'Edit QR card',
        saveLabel: 'Save',
        onSave: _canSave ? _save : null,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: Spacing.sm),
            InkWell(
              key: const Key('qr-card-pick-image'),
              onTap: _pickImage,
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: 180,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: Radii.cardRadius,
                      ),
                      child: _picked != null
                          ? Image.memory(
                              _picked!,
                              fit: BoxFit.contain,
                              height: 170,
                            )
                          : widget.card != null
                              ? QrImage(
                                  path: widget.card!.imagePath,
                                  width: 170,
                                  height: 170,
                                )
                              : Icon(
                                  Icons.add_photo_alternate_outlined,
                                  size: 28,
                                  color: colors.accent,
                                ),
                    ),
                    const SizedBox(height: Spacing.md),
                    Text(
                      _picked != null || _hasImage
                          ? 'Tap to change image'
                          : 'Choose QR image',
                      textAlign: TextAlign.center,
                      style: AppType.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Spacing.lg),
            AppCard.group(
              children: [
                _field(
                  key: const Key('qr-card-label'),
                  controller: _label,
                  hint: 'Label (e.g. Savings · Nabil Bank)',
                  onChanged: (_) => setState(() {}),
                ),
                _field(
                  key: const Key('qr-card-holder'),
                  controller: _holder,
                  hint: 'Holder name',
                  onChanged: (_) => setState(() {}),
                ),
                _field(
                  key: const Key('qr-card-ref'),
                  controller: _ref,
                  hint: 'Reference (optional, e.g. •••• 4521)',
                ),
              ],
            ),
            const SizedBox(height: Spacing.xl),
          ],
        ),
      ),
    );
  }

  Widget _field({
    required Key key,
    required TextEditingController controller,
    required String hint,
    ValueChanged<String>? onChanged,
  }) {
    final colors = AppColors.of(context);
    return SizedBox(
      height: DesignTokens.formRowHeight,
      child: TextField(
        key: key,
        controller: controller,
        textCapitalization: TextCapitalization.words,
        onChanged: onChanged,
        cursorColor: colors.accent,
        style: AppType.body.copyWith(color: colors.textPrimary),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: AppType.body.copyWith(color: colors.textSecondary),
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: Spacing.lg,
          ),
        ),
      ),
    );
  }
}

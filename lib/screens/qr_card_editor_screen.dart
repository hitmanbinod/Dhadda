// Part 3: add / edit one QR card. The image is picked from the gallery and
// copied into app-private storage on Save, cropped to what the square shows.
// The whole picture is kept too, so the crop can be changed later.
// The account name and number are
// optional and stay as typed, so the QR cards page can copy them.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_icons.dart';

import 'package:image_picker/image_picker.dart';

import '../qr_cards.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/form/form.dart';
import '../widgets/group_widgets.dart';
import '../widgets/photo_crop.dart';
import '../widgets/tonal_pill_button.dart';

class QrCardEditorScreen extends StatefulWidget {
  final ExpenseStore store;
  final QrCard? card;

  const QrCardEditorScreen({super.key, required this.store, this.card});

  @override
  State<QrCardEditorScreen> createState() => _QrCardEditorScreenState();
}

class _QrCardEditorScreenState extends State<QrCardEditorScreen> {
  late final TextEditingController _label;
  late final TextEditingController _holder;
  late final TextEditingController _ref;

  /// The crop square. Larger than the profile photo's: a QR is often a small
  /// part of a whole screenshot.
  static const double _cropSize = 240;

  /// The picture in the square: the saved one, or the one just picked. Null
  /// when there is none, or its file is missing.
  ImageProvider? _image;
  Uint8List? _picked;

  /// Where the picture in the square is read from when it is not [_picked]:
  /// the original of a cropped card, else the saved picture.
  File? _source;
  final _framing = ValueNotifier<PhotoFraming>(kUnframed);
  PhotoFraming _savedFraming = kUnframed;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _label = TextEditingController(text: widget.card?.label ?? '');
    _holder = TextEditingController(text: widget.card?.holder ?? '');
    _ref = TextEditingController(text: widget.card?.maskedRef ?? '');
    final path = widget.card?.imagePath ?? '';
    final original = QrCardStore.originalOf(path);
    final source = original?.file ?? File(path);
    if (source.existsSync()) {
      _source = source;
      _image = FileImage(source);
    }
    if (original != null) {
      final f = original.framing;
      _framing.value = _savedFraming = (
        scale: f.scale,
        dx: f.dx * _cropSize,
        dy: f.dy * _cropSize,
      );
    }
  }

  @override
  void dispose() {
    _label.dispose();
    _holder.dispose();
    _ref.dispose();
    _framing.dispose();
    super.dispose();
  }

  bool get _hasImage =>
      _picked != null || (widget.card?.imagePath.isNotEmpty ?? false);

  bool get _canSave => _label.text.trim().isNotEmpty && _hasImage && !_saving;

  Future<void> _pickImage() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      // Not a picture this phone can read: keep the one there was.
      (await ui.instantiateImageCodec(bytes)).dispose();
      if (!mounted) return;
      _framing.value = kUnframed;
      setState(() {
        _picked = bytes;
        _image = MemoryImage(bytes);
      });
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(context, 'Could not open that image.');
      }
    }
  }

  /// Whether the crop is still the one the card was saved with.
  bool get _sameCrop {
    final now = _framing.value;
    return (now.scale - _savedFraming.scale).abs() < 0.001 &&
        (now.dx - _savedFraming.dx).abs() < 0.1 &&
        (now.dy - _savedFraming.dy).abs() < 0.1;
  }

  /// The picture to store, or null to keep the saved one. Not zoomed in, the
  /// whole picture is stored as it is.
  Future<QrPicture?> _pictureToSave() async {
    if (_image == null || (_picked == null && _sameCrop)) return null;
    final bytes = _picked ?? await _source!.readAsBytes();
    final f = _framing.value;
    if (f.scale <= 1) return (image: bytes, original: null, framing: null);
    return (
      image: await cropContained(bytes, f, _cropSize),
      original: bytes,
      framing: (scale: f.scale, dx: f.dx / _cropSize, dy: f.dy / _cropSize),
    );
  }

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);
    final QrPicture? picture;
    try {
      picture = await _pictureToSave();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnackBar.show(context, 'Could not crop that image.');
      return;
    }
    final bool saved;
    if (widget.card == null) {
      final id = await widget.store.addQrCard(
        label: _label.text,
        holder: _holder.text,
        maskedRef: _ref.text,
        picture: picture!,
      );
      saved = id.isNotEmpty;
    } else {
      saved = await widget.store.updateQrCard(
        widget.card!.copyWith(
          label: _label.text,
          holder: _holder.text,
          maskedRef: _ref.text,
        ),
        picture: picture,
      );
    }
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop();
    } else {
      setState(() => _saving = false);
    }
  }

  Widget _picture(AppColors colors) {
    final image = _image;
    final radius = AppShape.of(context).cornerRadius(Radii.card);
    if (image == null) {
      final label = _hasImage ? 'Change image' : 'Choose image';
      return Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: AppCard(
          key: const Key('qr-card-pick-image'),
          onTap: _pickImage,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 180,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.field,
                  borderRadius: radius,
                ),
                child: Icon(AppIcons.addPhoto, size: 28, color: colors.accent),
              ),
              const SizedBox(height: Spacing.md),
              Text(
                label,
                textAlign: TextAlign.center,
                style: AppType.caption.copyWith(color: colors.textSecondary),
              ),
            ],
          ),
        ),
      );
    }
    return AppCard(
      child: Column(
        children: [
          PhotoCrop(
            image: image,
            framing: _framing,
            size: _cropSize,
            keyPrefix: 'qr',
            // All of the picture shows first: a crop must be the owner's own.
            fit: BoxFit.contain,
            maxScale: 8,
            hint: 'Zoom in and drag to crop',
            frame: (context, crop) => Center(
              child: Container(
                foregroundDecoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(color: colors.accent, width: 2),
                ),
                decoration: BoxDecoration(
                  color: DesignTokens.lightSurface,
                  borderRadius: radius,
                ),
                clipBehavior: Clip.antiAlias,
                child: SizedBox.square(dimension: _cropSize, child: crop),
              ),
            ),
          ),
          const SizedBox(height: Spacing.md),
          TonalPillButton(
            key: const Key('qr-card-pick-image'),
            icon: AppIcons.addPhoto,
            label: 'Change image',
            onPressed: _pickImage,
          ),
        ],
      ),
    );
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
            _picture(colors),
            const SizedBox(height: Spacing.block),
            FormGroupCard(
              children: [
                FormRow(
                  icon: AppIcons.qr,
                  child: GroupTextField(
                    key: const Key('qr-card-label'),
                    controller: _label,
                    hint: 'Label',
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                FormRow(
                  icon: AppIcons.person,
                  child: GroupTextField(
                    key: const Key('qr-card-holder'),
                    controller: _holder,
                    hint: 'Account name',
                    textCapitalization: TextCapitalization.words,
                  ),
                ),
                FormRow(
                  icon: AppIcons.note,
                  child: GroupTextField(
                    key: const Key('qr-card-ref'),
                    controller: _ref,
                    hint: 'Account number',
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.xl),
          ],
        ),
      ),
    );
  }
}

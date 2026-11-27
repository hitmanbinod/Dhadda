import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../receipts.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'form/choice_tile.dart';
import 'popup_menu.dart';
import 'receipt_viewer.dart';

/// Optional receipt section at the bottom of Add and Edit. Photos are kept on
/// this phone only. The form holds just paths: thumbnails are decoded and
/// downsampled on a background isolate and cached in memory; full-resolution
/// bitmaps never reach the form. Gallery uses the system photo picker.
class ReceiptField extends StatefulWidget {
  final List<String> initial;
  final ValueChanged<List<String>> onChanged;
  final ValueChanged<List<String>>? onCapturedChanged;

  const ReceiptField({
    super.key,
    required this.initial,
    required this.onChanged,
    this.onCapturedChanged,
  });

  @override
  State<ReceiptField> createState() => _ReceiptFieldState();
}

class _ReceiptFieldState extends State<ReceiptField> {
  ReceiptStore? _store2;
  late List<String> _paths;
  final List<String> _captured = [];
  final Map<String, Future<Uint8List?>> _thumbs = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _paths = [...widget.initial];
    _init();
  }

  Future<void> _init() async {
    final store = await ReceiptStore.create();
    if (!mounted) return;
    setState(() => _store2 = store);
  }

  Future<List<String>> _pick({required bool camera}) async {
    final picker = ImagePicker();
    final List<XFile> picked;
    if (camera) {
      await ReceiptCameraPermission.ensureOnce();
      final one = await picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
      );
      picked = one == null ? const [] : [one];
    } else {
      // requestFullMetadata=false routes to the system photo picker on
      // Android 13+, so no storage permission is ever needed.
      picked = await picker.pickMultiImage(
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
        requestFullMetadata: false,
      );
    }
    if (picked.isEmpty || !mounted) return const [];
    final store = _store2 ?? await ReceiptStore.create();
    final added = <String>[];
    for (final file in picked) {
      // Compression runs on a background isolate inside savePickedBytes.
      final bytes = await file.readAsBytes();
      added.add(
        await store.savePickedBytes(
          bytes,
          prefix: camera ? 'camera' : 'gallery',
        ),
      );
    }
    return added;
  }

  Future<void> _add({required bool camera}) async {
    setState(() => _busy = true);
    try {
      final added = await _pick(camera: camera);
      if (added.isEmpty || !mounted) return;
      setState(() {
        _captured.addAll(added);
        _paths = [..._paths, ...added];
      });
      widget.onCapturedChanged?.call(List.of(_captured));
      widget.onChanged(_storedPaths());
    } catch (_) {
      _failed();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _replace(int index, {required bool camera}) async {
    setState(() => _busy = true);
    try {
      final added = await _pick(camera: camera);
      if (added.isEmpty || !mounted) return;
      final old = _paths[index];
      _captured.remove(old);
      setState(() => _paths = [..._paths]..[index] = added.first);
      widget.onCapturedChanged?.call(List.of(_captured));
      widget.onChanged(_storedPaths());
    } catch (_) {
      _failed();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseSource({
    required Future<void> Function(bool camera) run,
  }) async {
    await showPopupChooser(
      context,
      items: [
        PopupItem(
          icon: Icons.photo_camera_outlined,
          label: 'Camera',
          onTap: () => run(true),
        ),
        PopupItem(
          icon: Icons.image_outlined,
          label: 'Gallery',
          onTap: () => run(false),
        ),
      ],
    );
  }

  Future<void> _askAndReplace() async {
    if (_paths.isEmpty) return;
    var index = 0;
    if (_paths.length > 1) {
      final picked = await showPopupChoice<int>(
        context: context,
        items: [
          for (var i = 0; i < _paths.length; i++)
            PopupItem(
              icon: Icons.image_outlined,
              label: 'Receipt ${i + 1}',
              onTap: () => Navigator.of(context).pop(i),
            ),
        ],
      );
      if (picked == null) return;
      index = picked;
    }
    await _chooseSource(run: (camera) => _replace(index, camera: camera));
  }

  void _failed() {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not add the photo.')),
      );
    }
  }

  List<String> _storedPaths() =>
      _paths.where((path) => !isCapturedReceiptPath(path)).toList();

  void _removeAt(int index) {
    final removed = _paths[index];
    setState(() {
      _paths = [..._paths]..removeAt(index);
      _captured.remove(removed);
      _thumbs.remove(removed);
    });
    widget.onCapturedChanged?.call(List.of(_captured));
    widget.onChanged(_storedPaths());
  }

  Future<void> _view(String path) async {
    final index = _paths.indexOf(path);
    await showReceiptViewer(
      context,
      _paths,
      store: _store2,
      initialIndex: index < 0 ? 0 : index,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return _paths.isEmpty ? _empty(colors) : _attached(colors);
  }

  Widget _empty(AppColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: RichText(
            text: TextSpan(
              children: [
                TextSpan(
                  text: 'Receipt',
                  style: AppType.title.copyWith(
                    fontSize: DesignTokens.formTitleSize,
                    color: colors.textPrimary,
                  ),
                ),
                TextSpan(
                  text: ' optional',
                  style: AppType.caption.copyWith(color: colors.textSecondary),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Spacing.md),
        Row(
          children: [
            Expanded(child: _sourceTile(colors, 'Gallery', Icons.image_outlined, false)),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: _sourceTile(
                colors,
                'Camera',
                Icons.photo_camera_outlined,
                true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _sourceTile(AppColors colors, String label, IconData icon, bool camera) {
    return SizedBox(
      height: DesignTokens.formPaymentTileHeight,
      child: ChoiceTile(
        key: Key(camera ? 'receipt-camera' : 'receipt-gallery'),
        label: label,
        icon: icon,
        selected: false,
        radius: DesignTokens.formPaymentTileRadius,
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.xs,
          vertical: Spacing.xs,
        ),
        onTap: _busy ? null : () => _add(camera: camera),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: DesignTokens.formPaymentIconSize, color: colors.textPrimary),
            const SizedBox(height: Spacing.sm),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.caption.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _attached(AppColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            AppPopupMenu(
              buttonKey: const Key('receipt-options'),
              tooltip: 'Receipt options',
              icon: Icons.more_horiz,
              alignLeft: true,
              items: [
                PopupItem(
                  icon: Icons.add_a_photo_outlined,
                  label: 'Add receipt',
                  onTap: () => _chooseSource(
                    run: (camera) => _add(camera: camera),
                  ),
                ),
                PopupItem(
                  icon: Icons.swap_horiz,
                  label: 'Replace receipt',
                  onTap: _askAndReplace,
                ),
                PopupItem(
                  icon: Icons.delete_outline,
                  label: 'Delete receipt',
                  color: colors.expense,
                  dividerBefore: true,
                  onTap: () {
                    setState(() {
                      _captured.clear();
                      _thumbs.clear();
                      _paths = const [];
                    });
                    widget.onCapturedChanged?.call(const []);
                    widget.onChanged(const []);
                  },
                ),
              ],
            ),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'Receipt',
                  style: AppType.title.copyWith(
                    fontSize: DesignTokens.formTitleSize,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Spacing.sm),
        SizedBox(
          height: 84,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _paths.length,
            separatorBuilder: (_, _) => const SizedBox(
              width: DesignTokens.formReceiptThumbGap,
            ),
            itemBuilder: (context, i) => _thumb(colors, _paths[i]),
          ),
        ),
      ],
    );
  }

  Widget _thumb(AppColors colors, String path) {
    final future = _thumbs.putIfAbsent(
      path,
      () => ReceiptThumbCache.load(path, store: _store2),
    );
    return SizedBox(
      width: 84,
      height: 84,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => _view(path),
              child: FutureBuilder<Uint8List?>(
                future: future,
                builder: (context, snap) {
                  final radius = BorderRadius.circular(12);
                  if (snap.hasData && snap.data != null) {
                    return ClipRRect(
                      borderRadius: radius,
                      child: Image.memory(
                        snap.data!,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.low,
                        width: 84,
                        height: 84,
                      ),
                    );
                  }
                  return Container(
                    decoration: BoxDecoration(
                      color: colors.field,
                      borderRadius: radius,
                      border: Border.all(color: colors.cardBorder),
                    ),
                    child: _busy
                        ? const Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : Icon(
                            Icons.image_outlined,
                            size: DesignTokens.formReceiptIconSize,
                            color: colors.textSecondary,
                          ),
                  );
                },
              ),
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: GestureDetector(
              onTap: () => _removeAt(_paths.indexOf(path)),
              child: Container(
                width: DesignTokens.formReceiptRemoveSize,
                height: DesignTokens.formReceiptRemoveSize,
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Colors.black.withValues(alpha: 0.6)
                      : colors.card.withValues(alpha: 0.95),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.close,
                  size: DesignTokens.formReceiptRemoveSize - Spacing.sm,
                  color: colors.expense,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

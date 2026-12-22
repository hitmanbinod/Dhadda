import 'dart:async';

import 'package:flutter/material.dart';
import '../theme/app_icons.dart';
import 'package:image_picker/image_picker.dart';

import '../receipts.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import 'app_snack_bar.dart';
import 'popup_menu.dart';
import 'receipt_preview.dart';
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
  bool _busy = false;
  VoidCallback? _dismissUndo;

  @override
  void initState() {
    super.initState();
    _paths = [...widget.initial];
    _init();
  }

  @override
  void dispose() {
    // Undo has nowhere to put a photo back once the form is gone.
    final dismiss = _dismissUndo;
    if (dismiss != null) scheduleMicrotask(dismiss);
    super.dispose();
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
    dropKeyboard();
    setState(() => _busy = true);
    try {
      final added = await _pick(camera: camera);
      if (added.isEmpty || !mounted) return;
      for (final path in added) {
        await ReceiptStrip.prepare(context, path, _store2);
        if (!mounted) return;
      }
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
      await ReceiptStrip.prepare(context, added.first, _store2);
      if (!mounted) return;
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
      title: 'Choose photo',
      items: [
        PopupItem(
          icon: AppIcons.camera,
          label: 'Camera',
          onTap: () => run(true),
        ),
        PopupItem(
          icon: AppIcons.image,
          label: 'Gallery',
          onTap: () => run(false),
        ),
      ],
    );
  }

  Future<void> _askAndReplace() async {
    if (_paths.isEmpty) return;
    dropKeyboard();
    var index = 0;
    if (_paths.length > 1) {
      final picked = await showPopupChoice<int>(
        context: context,
        title: 'Choose receipt',
        items: [
          for (var i = 0; i < _paths.length; i++)
            PopupItem(
              icon: AppIcons.image,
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
    _remove([..._paths]..removeAt(index), [removed], 'Receipt deleted');
  }

  void _removeAll() => _remove(const [], [..._paths], 'Receipt deleted');

  /// Nothing is deleted from disk until the entry is saved, so Undo only has
  /// to put the paths back.
  void _remove(List<String> next, List<String> gone, String message) {
    final before = _paths;
    final capturedBefore = [..._captured];
    setState(() {
      _paths = next;
      _captured.removeWhere(gone.contains);
    });
    _report();
    _dismissUndo = AppSnackBar.undo(
      ScaffoldMessenger.of(context),
      message,
      onUndo: () {
        if (!mounted) return;
        setState(() {
          _paths = before;
          _captured
            ..clear()
            ..addAll(capturedBefore);
        });
        _report();
      },
    );
  }

  void _report() {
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReceiptHeading(
          empty: _paths.isEmpty,
          menuKey: const Key('receipt-options'),
          items: receiptMenu(
            AppColors.of(context),
            onAdd: (camera) => _add(camera: camera),
            onReplace: _askAndReplace,
            onDelete: _removeAll,
          ),
        ),
        const SizedBox(height: Spacing.md),
        if (_paths.isEmpty)
          ReceiptSources(
            galleryKey: const Key('receipt-gallery'),
            cameraKey: const Key('receipt-camera'),
            onPick: _busy ? null : (camera) => _add(camera: camera),
          )
        else
          ReceiptStrip(
            paths: _paths,
            store: _store2,
            onView: (i) => _view(_paths[i]),
            onRemove: _removeAt,
          ),
      ],
    );
  }
}

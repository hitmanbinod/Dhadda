import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../receipts.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'receipt_viewer.dart';

/// Optional receipt row used at the bottom of Add and Edit. Photos are kept
/// on this phone only. The form holds just paths: decoded pixels are never
/// kept here, and thumbnails are cached/downsampled by Flutter's image cache.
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

  Future<void> _capture({required bool camera}) async {
    setState(() => _busy = true);
    try {
      final picker = ImagePicker();
      final List<XFile> picked;
      // Ask the platform to downsample before the bytes reach Dart.
      if (camera) {
        final one = await picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 80,
        );
        picked = one == null ? const [] : [one];
      } else {
        picked = await picker.pickMultiImage(
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 80,
        );
      }
      if (picked.isEmpty || !mounted) return;
      final store = _store2 ?? await ReceiptStore.create();
      final added = <String>[];
      for (final file in picked) {
        if (_paths.length + _captured.length + added.length >= 3) break;
        final bytes = await file.readAsBytes();
        added.add(
          await store.savePickedBytes(
            bytes,
            prefix: camera ? 'camera' : 'gallery',
          ),
        );
      }
      if (added.isEmpty || !mounted) return;
      setState(() {
        _captured.addAll(added);
        _paths = [..._paths, ...added];
      });
      widget.onCapturedChanged?.call(List.of(_captured));
      widget.onChanged(_storedPaths());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not add the photo.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<String> _storedPaths() =>
      _paths.where((path) => !isCapturedReceiptPath(path)).toList();

  void _removeAt(int index) {
    final removed = _paths[index];
    setState(() {
      _paths = [..._paths]..removeAt(index);
      _captured.remove(removed);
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
    final count = _paths.length;
    return AppCard(
      padding: const EdgeInsets.all(DesignTokens.formReceiptPad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: DesignTokens.formReceiptTopRowHeight,
            child: Row(
              children: [
                Icon(
                  Icons.attach_file,
                  size: DesignTokens.formReceiptIconSize,
                  color: colors.textSecondary,
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Text(
                    count == 0
                        ? 'Add receipt'
                        : '$count ${count == 1 ? 'receipt' : 'receipts'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body.copyWith(
                      fontSize: DesignTokens.formReceiptLabelSize,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: Spacing.xs),
                _miniAction(
                  colors,
                  key: const Key('receipt-gallery'),
                  icon: Icons.image_outlined,
                  tooltip: 'Gallery',
                  onPressed: _busy ? null : () => _capture(camera: false),
                ),
                const SizedBox(width: Spacing.xs),
                _miniAction(
                  colors,
                  key: const Key('receipt-camera'),
                  icon: Icons.photo_camera_outlined,
                  tooltip: 'Camera',
                  onPressed: _busy ? null : () => _capture(camera: true),
                ),
                if (_busy) ...[
                  const SizedBox(width: Spacing.xs),
                  const SizedBox(
                    width: DesignTokens.formReceiptRemoveSize,
                    height: DesignTokens.formReceiptRemoveSize,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ],
              ],
            ),
          ),
          if (count > 0) ...[
            Divider(height: 1, thickness: 1, color: colors.hairline),
            const SizedBox(height: Spacing.md),
            SizedBox(
              height: DesignTokens.formReceiptThumbSize,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: count,
                separatorBuilder: (_, _) => const SizedBox(
                  width: DesignTokens.formReceiptThumbGap,
                ),
                itemBuilder: (context, i) => _ReceiptThumb(
                  key: Key('receipt-thumb-$i'),
                  path: _paths[i],
                  store: _store2,
                  onTap: () => _view(_paths[i]),
                  onRemove: () => _removeAt(i),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _miniAction(
    AppColors colors, {
    required Key key,
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: IconButton(
        key: key,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(
          minWidth: DesignTokens.formReceiptTap,
          minHeight: DesignTokens.formReceiptTap,
        ),
        icon: Icon(
          icon,
          size: DesignTokens.formReceiptIconSize,
          color: colors.textSecondary,
        ),
      ),
    );
  }
}

/// One cached thumbnail with its own remove button. [cacheWidth] caps
/// decoded pixels so the form never holds a full-resolution bitmap.
class _ReceiptThumb extends StatelessWidget {
  final String path;
  final ReceiptStore? store;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const _ReceiptThumb({
    super.key,
    required this.path,
    required this.store,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final file = File(
      isCapturedReceiptPath(path)
          ? path
          : (store == null ? '' : p.join(store!.root.path, path)),
    );
    final exists = path.isNotEmpty && file.existsSync();
    final radius = BorderRadius.circular(DesignTokens.formReceiptThumbRadius);
    final removeSize = DesignTokens.formReceiptRemoveSize;
    return RepaintBoundary(
      child: SizedBox(
        width: DesignTokens.formReceiptThumbSize,
        height: DesignTokens.formReceiptThumbSize,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: onTap,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: colors.field,
                    borderRadius: radius,
                    border: Border.all(color: colors.cardBorder),
                  ),
                  child: exists
                      ? Image.file(
                          file,
                          cacheWidth: 128,
                          cacheHeight: 128,
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.low,
                        )
                      : Icon(
                          Icons.image_outlined,
                          size: DesignTokens.formReceiptIconSize,
                          color: colors.textSecondary,
                        ),
                ),
              ),
            ),
            Positioned(
              top: Spacing.xs,
              right: Spacing.xs,
              child: Material(
                color: colors.shadow,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: onRemove,
                  child: SizedBox(
                    width: removeSize,
                    height: removeSize,
                    child: Icon(
                      Icons.close,
                      size: removeSize - Spacing.sm,
                      color: colors.onAccent,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

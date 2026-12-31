import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../receipts.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'form/choice_tile.dart';
import 'popup_menu.dart';
import 'remove_badge.dart';

/// The receipt controls shared by Add, Edit and Entry details: one heading,
/// one pair of source tiles and one preview strip.

/// "Receipt" with the three-dot menu on the right. With nothing attached it
/// reads "Receipt optional" and has no menu, since the tiles below already add.
class ReceiptHeading extends StatelessWidget {
  final bool empty;
  final Key menuKey;
  final List<PopupItem> items;

  const ReceiptHeading({
    super.key,
    required this.empty,
    required this.menuKey,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      header: true,
      child: Row(
        children: [
          Expanded(
            child: RichText(
              text: TextSpan(
                children: [
                  TextSpan(
                    text: 'Receipt',
                    style: AppType.title.inFont(context).copyWith(
                      fontSize: DesignTokens.formTitleSize,
                      color: colors.textPrimary,
                    ),
                  ),
                  if (empty)
                    TextSpan(
                      text: ' optional',
                      style: AppType.caption
                          .inFont(context)
                          .copyWith(color: colors.textSecondary),
                    ),
                ],
              ),
            ),
          ),
          if (!empty)
            AppPopupMenu(
              buttonKey: menuKey,
              tooltip: 'Receipt options',
              icon: AppIcons.moreHorizontal,
              alignLeft: false,
              items: items,
            ),
        ],
      ),
    );
  }
}

/// The three-dot menu: one tap to the gallery or the camera.
List<PopupItem> receiptMenu(
  AppColors colors, {
  required ValueChanged<bool> onAdd,
  required VoidCallback onReplace,
  required VoidCallback onDelete,
}) =>
    [
      PopupItem(
        icon: AppIcons.image,
        label: 'Add from gallery',
        onTap: () => onAdd(false),
      ),
      PopupItem(
        icon: AppIcons.camera,
        label: 'Add from camera',
        onTap: () => onAdd(true),
      ),
      PopupItem(
        icon: AppIcons.movedMoney,
        label: 'Replace receipt',
        dividerBefore: true,
        onTap: onReplace,
      ),
      PopupItem(
        icon: AppIcons.delete,
        label: 'Delete receipt',
        color: colors.expense,
        dividerBefore: true,
        onTap: onDelete,
      ),
    ];

/// Gallery and Camera side by side, shown while there is no receipt.
class ReceiptSources extends StatelessWidget {
  final Key galleryKey;
  final Key cameraKey;

  /// Null while a photo is being saved.
  final ValueChanged<bool>? onPick;

  const ReceiptSources({
    super.key,
    required this.galleryKey,
    required this.cameraKey,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _tile(context, galleryKey, 'Gallery', AppIcons.image, false),
        ),
        const SizedBox(width: Spacing.sm),
        Expanded(
          child: _tile(context, cameraKey, 'Camera', AppIcons.camera, true),
        ),
      ],
    );
  }

  Widget _tile(
    BuildContext context,
    Key key,
    String label,
    IconData icon,
    bool camera,
  ) {
    final colors = AppColors.of(context);
    final pick = onPick;
    return SizedBox(
      height: DesignTokens.formPaymentTileHeight,
      child: ChoiceTile(
        key: key,
        label: label,
        icon: icon,
        selected: false,
        radius: DesignTokens.formPaymentTileRadius,
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.xs,
          vertical: Spacing.xs,
        ),
        onTap: pick == null ? null : () => pick(camera),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: DesignTokens.formPaymentIconSize,
              color: colors.textPrimary,
            ),
            const SizedBox(height: Spacing.sm),
            // The tile is a fixed height, so its label stops growing at 1.3x.
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.caption.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Every attached receipt, whole and uncropped, in a sideways-scrolling row.
/// Each photo keeps its aspect ratio at a fixed height; only one wider than
/// the screen is shown shorter. Tap opens the zoomable viewer.
class ReceiptStrip extends StatefulWidget {
  final List<String> paths;

  /// Null until the store has opened; stored paths wait for it.
  final ReceiptStore? store;
  final ValueChanged<int> onView;
  final ValueChanged<int> onRemove;

  const ReceiptStrip({
    super.key,
    required this.paths,
    required this.store,
    required this.onView,
    required this.onRemove,
  });

  /// Decodes [path] ahead of showing it, so a new photo appears once, at its
  /// final size. Call before adding it to [paths].
  static Future<void> prepare(
    BuildContext context,
    String path,
    ReceiptStore? store,
  ) async {
    final preview = await ReceiptPreviewCache.load(path, store: store);
    if (preview == null || !context.mounted) return;
    await precacheImage(MemoryImage(preview.bytes), context);
  }

  /// Box for a photo of [width] x [height] pixels in a strip [maxWidth] wide.
  static Size sizeFor(int width, int height, double maxWidth) {
    const target = DesignTokens.formReceiptPreviewHeight;
    final ratio = width / height;
    var h = target;
    var w = h * ratio;
    if (w > maxWidth) {
      w = maxWidth;
      h = w / ratio;
    }
    // A very long till roll stays wide enough to tap.
    return Size(math.max(w, DesignTokens.formReceiptTap), h);
  }

  @override
  State<ReceiptStrip> createState() => _ReceiptStripState();
}

class _ReceiptStripState extends State<ReceiptStrip> {
  final Map<String, Future<ReceiptPreview?>> _previews = {};

  /// Shape shown before the photo's own size is known.
  static const int _pendingWidth = 3;
  static const int _pendingHeight = 4;

  Future<ReceiptPreview?>? _preview(String path) {
    if (widget.store == null && !isCapturedReceiptPath(path)) return null;
    return _previews.putIfAbsent(
      path,
      () => ReceiptPreviewCache.load(path, store: widget.store),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        key: const Key('receipt-strip'),
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < widget.paths.length; i++) ...[
              if (i > 0)
                const SizedBox(width: DesignTokens.formReceiptThumbGap),
              _item(i, constraints.maxWidth),
            ],
          ],
        ),
      ),
    );
  }

  Widget _item(int index, double maxWidth) {
    final path = widget.paths[index];
    final colors = AppColors.of(context);
    final radius = AppShape.of(context).cornerRadius(DesignTokens.formReceiptThumbRadius);
    return FutureBuilder<ReceiptPreview?>(
      key: ValueKey(path),
      future: _preview(path),
      initialData: ReceiptPreviewCache.peek(path),
      builder: (context, snap) {
        final preview = snap.data;
        // Nothing is drawn until the photo's shape is known, so it never
        // shows at one size and jumps to another.
        final ready =
            preview != null || snap.connectionState == ConnectionState.done;
        final size = ReceiptStrip.sizeFor(
          preview?.width ?? _pendingWidth,
          preview?.height ?? _pendingHeight,
          maxWidth,
        );
        return Visibility(
          visible: ready,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: SizedBox(
          width: size.width,
          height: size.height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Semantics(
                button: true,
                label: 'Receipt ${index + 1}',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => widget.onView(index),
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      border: Border.all(color: colors.cardBorder),
                    ),
                    child: ClipRRect(
                      borderRadius: radius,
                      child: ColoredBox(
                        color: colors.field,
                        child: preview != null
                            ? Image.memory(
                                preview.bytes,
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.medium,
                              )
                            : _placeholder(colors),
                      ),
                    ),
                  ),
                ),
              ),
              RemoveBadge.positioned(
                key: Key('receipt-remove-$index'),
                label: 'Delete receipt ${index + 1}',
                onTap: () => widget.onRemove(index),
              ),
            ],
          ),
          ),
        );
      },
    );
  }

  Widget _placeholder(AppColors colors) => Center(
        child: Icon(
          AppIcons.image,
          size: DesignTokens.formReceiptIconSize,
          color: colors.textSecondary,
        ),
      );
}

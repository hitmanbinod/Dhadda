import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_zxing/flutter_zxing.dart';

import '../sync/permissions.dart';
import '../sync/relay_client.dart';
import '../sync/wifi_client.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/keyboard_builder.dart';
import '../widgets/page.dart';
import '../widgets/tonal_pill_button.dart';

/// Camera QR scanner for sync codes (ZXing: fully open-source,
/// F-Droid compatible). Full-bleed camera with our own overlay: the scrim
/// dims everything outside a rounded frame, the title floats over the camera
/// and a bottom panel holds the hint and the manual-code fallback.
class ScanScreen extends StatefulWidget {
  /// Accept any QR string (used by the LAN pairing flow).
  final bool acceptAny;
  final String title;
  final String hint;

  /// Optional second line under [hint].
  final String? subHint;

  const ScanScreen({
    super.key,
    this.acceptAny = false,
    this.title = 'Scan sync code',
    this.hint = 'Hold the QR inside the frame',
    this.subHint,
  });

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  static const double _frame = 240;

  /// How much of the camera picture's short side to read, so the whole [frame]
  /// is read and a little around it. The picture covers the screen; 16:9 is the
  /// narrowest one a phone gives, so a wider picture is read a little further.
  static double _readShare(Size screen, double frame) {
    const ratio = 16 / 9;
    final pictureShortSide = max(screen.shortestSide, screen.longestSide / ratio);
    return ((frame + Spacing.xl) / pictureShortSide).clamp(0.5, 1.0);
  }

  final _manual = TextEditingController();
  Timer? _errorTimer;
  bool _done = false;
  bool _cameraOk = false;
  bool _wrongCode = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    final ok = await Permissions.ensureCamera();
    if (mounted) setState(() => _cameraOk = ok);
  }

  @override
  void dispose() {
    _errorTimer?.cancel();
    _manual.dispose();
    super.dispose();
  }

  bool _valid(String raw) =>
      widget.acceptAny ||
      WifiClient.parseQrPayload(raw) != null ||
      QrV2.parse(raw) != null;

  void _got(String? raw) {
    if (_done || raw == null || raw.isEmpty) return;
    if (_valid(raw)) {
      _done = true;
      if (mounted) Navigator.of(context).pop(raw);
      return;
    }
    if (!mounted) return;
    // Never echo the scanned text: say what is wrong, then go back to the hint.
    setState(() => _wrongCode = true);
    _errorTimer?.cancel();
    _errorTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _wrongCode = false);
    });
  }

  Future<void> _enterCode() async {
    final colors = AppColors.of(context);
    final code = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: AppShape.of(context).sheetRadius,
      ),
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Spacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Enter code', style: AppType.title),
              const SizedBox(height: Spacing.lg),
              TextField(
                controller: _manual,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Code',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: Spacing.md),
              FilledButton(
                onPressed: () {
                  final t = _manual.text.trim();
                  if (!_valid(t)) {
                    ScaffoldMessenger.of(sheet).showSnackBar(const SnackBar(
                        content:
                            Text('That does not look like a sync code.')));
                    return;
                  }
                  Navigator.of(sheet).pop(t);
                },
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Use'),
                ),
              ),
              const KeyboardSpacer(),
            ],
          ),
        ),
      ),
    );
    if (code == null || !mounted) return;
    _done = true;
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final gutter = pageInsets(context, vertical: 0).left;
    final screen = MediaQuery.sizeOf(context);
    // On its side a phone has no room for the full frame above the panel.
    final frame = min(_frame, screen.height / 2);
    // The package's torch button sits at the left of whatever width it gets,
    // whatever its alignment says, so it gets only its own width at the right.
    final torchLeft =
        screen.width -
        MediaQuery.paddingOf(context).horizontal -
        gutter -
        kMinInteractiveDimension;
    return Scaffold(
      backgroundColor: colors.shadow,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_cameraOk)
            ReaderWidget(
              codeFormat: Format.qrCode,
              cropPercent: _readShare(screen, frame),
              showScannerOverlay: false,
              // The package's own torch button is the only flash control it
              // exposes without importing package:camera; it sits top right,
              // level with the back button.
              showFlashlight: true,
              actionButtonsAlignment: Alignment.topRight,
              actionButtonsPadding:
                  EdgeInsets.fromLTRB(torchLeft, Spacing.sm, gutter, 0),
              actionButtonsBackgroundColor:
                  colors.shadow.withValues(alpha: 0.54),
              showGallery: false,
              showToggleCamera: false,
              // The wait after every picture without a code. The first ones are
              // often blurred while the camera focuses, so it adds up.
              scanDelay: const Duration(milliseconds: 100),
              onScan: (code) => _got(code.text),
            )
          else
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(
                    color: DesignTokens.lightSurface,
                  ),
                  const SizedBox(height: Spacing.sm),
                  Text(
                    'Starting camera…',
                    style: AppType.body
                        .copyWith(color: DesignTokens.lightSurface),
                  ),
                ],
              ),
            ),
          // Scrim with a clear rounded frame and an accent border.
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _ScanFramePainter(
                  frame: frame,
                  radius: Radii.cardLarge,
                  scrim: colors.shadow.withValues(alpha: 0.54),
                  border: colors.accent,
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                    gutter - Spacing.sm, Spacing.sm, gutter, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(AppIcons.back,
                          color: DesignTokens.lightSurface),
                    ),
                    const SizedBox(width: Spacing.xs),
                    Expanded(
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.title
                            .copyWith(color: DesignTokens.lightSurface),
                      ),
                    ),
                    // Room for the torch button the camera draws at the right.
                    const SizedBox(width: 56),
                  ],
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: _panel(colors, gutter),
          ),
        ],
      ),
    );
  }

  Widget _panel(AppColors colors, double gutter) {
    final system = MediaQuery.paddingOf(context).bottom;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        gutter,
        Spacing.lg,
        gutter,
        (system > Spacing.lg ? system : Spacing.lg),
      ),
      decoration: BoxDecoration(
        color: colors.card,
        border: Border(top: BorderSide(color: colors.cardBorder)),
        borderRadius: AppShape.of(context).sheetRadius,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _wrongCode ? 'That’s not a Dhadda code' : widget.hint,
            textAlign: TextAlign.center,
            style: AppType.title.copyWith(
              color: _wrongCode ? colors.expense : colors.textPrimary,
            ),
          ),
          if (widget.subHint != null && !_wrongCode) ...[
            const SizedBox(height: Spacing.xs),
            Text(
              widget.subHint!,
              textAlign: TextAlign.center,
              style: AppType.caption.copyWith(color: colors.textSecondary),
            ),
          ],
          if (!widget.acceptAny) ...[
            const SizedBox(height: Spacing.block),
            TonalPillButton(
              icon: AppIcons.edit,
              label: 'Enter code',
              onPressed: _enterCode,
            ),
          ],
        ],
      ),
    );
  }
}

/// Dims the camera outside a centred rounded square and strokes its edge.
class _ScanFramePainter extends CustomPainter {
  final double frame;
  final double radius;
  final Color scrim;
  final Color border;

  const _ScanFramePainter({
    required this.frame,
    required this.radius,
    required this.scrim,
    required this.border,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // In the middle, because that is the part of the picture that is read.
    final rect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: frame,
      height: frame,
    );
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final outer = Path()..addRect(Offset.zero & size);
    final hole = Path()..addRRect(rrect);
    canvas.drawPath(
      Path.combine(PathOperation.difference, outer, hole),
      Paint()..color = scrim,
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = border,
    );
  }

  @override
  bool shouldRepaint(covariant _ScanFramePainter old) =>
      old.frame != frame ||
      old.radius != radius ||
      old.scrim != scrim ||
      old.border != border;
}

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// Any colour: a square of shades, a bar of hues and the colour's code.
class ColourPicker extends StatefulWidget {
  const ColourPicker({super.key, required this.start, required this.onChanged});

  final Color start;
  final ValueChanged<Color> onChanged;

  @override
  State<ColourPicker> createState() => _ColourPickerState();
}

class _ColourPickerState extends State<ColourPicker> {
  static const double _squareHeight = 180;
  static const double _barHeight = 24;

  late HSVColor _hsv = HSVColor.fromColor(widget.start);
  late final TextEditingController _code = TextEditingController(
    text: _hex(widget.start),
  );
  final FocusNode _codeFocus = FocusNode();

  static String _hex(Color c) =>
      (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

  @override
  void dispose() {
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _set(HSVColor next) {
    setState(() => _hsv = next);
    final colour = next.toColor();
    _code.text = _hex(colour);
    widget.onChanged(colour);
  }

  void _typed(String text) {
    final value = int.tryParse(text, radix: 16);
    if (text.length != 6 || value == null) return;
    final colour = Color(0xFF000000 | value);
    final next = HSVColor.fromColor(colour);
    // Grey has no hue of its own: the bar stays where it was.
    setState(() => _hsv = next.saturation == 0 ? next.withHue(_hsv.hue) : next);
    widget.onChanged(colour);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final corners = AppShape.of(context).innerRadius;
    OutlineInputBorder border(Color c) => OutlineInputBorder(
      borderRadius: AppShape.of(context).cornerRadius(Radii.input),
      borderSide: BorderSide(color: c),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: 'Shade',
          value: '#${_hex(_hsv.toColor())}',
          child: _DragArea(
            key: const Key('colour-shade'),
            height: _squareHeight,
            onAt: (at) => _set(
              _hsv.withSaturation(at.dx).withValue(1 - at.dy),
            ),
            child: CustomPaint(
              painter: _ShadePainter(_hsv, corners),
              size: Size.infinite,
            ),
          ),
        ),
        const SizedBox(height: Spacing.md),
        Semantics(
          slider: true,
          label: 'Hue',
          value: '${_hsv.hue.round()}',
          increasedValue: '${(_hsv.hue + 10).clamp(0, 360).round()}',
          decreasedValue: '${(_hsv.hue - 10).clamp(0, 360).round()}',
          onIncrease: () =>
              _set(_hsv.withHue((_hsv.hue + 10).clamp(0, 360).toDouble())),
          onDecrease: () =>
              _set(_hsv.withHue((_hsv.hue - 10).clamp(0, 360).toDouble())),
          child: _DragArea(
            key: const Key('colour-hue'),
            height: Sizes.minTap,
            onAt: (at) => _set(_hsv.withHue(at.dx * 360)),
            child: Center(
              child: SizedBox(
                height: _barHeight,
                width: double.infinity,
                child: CustomPaint(painter: _HuePainter(_hsv.hue)),
              ),
            ),
          ),
        ),
        const SizedBox(height: Spacing.sm),
        Row(
          children: [
            Expanded(
              child: Text(
                'Colour code',
                style: AppType.value.copyWith(color: colors.textPrimary),
              ),
            ),
            SizedBox(
              width: 132,
              child: TextField(
                key: const Key('colour-code'),
                controller: _code,
                focusNode: _codeFocus,
                onChanged: _typed,
                textAlign: TextAlign.center,
                autocorrect: false,
                enableSuggestions: false,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]')),
                  LengthLimitingTextInputFormatter(6),
                  TextInputFormatter.withFunction(
                    (_, next) => next.copyWith(text: next.text.toUpperCase()),
                  ),
                ],
                style: AppType.value.copyWith(
                  color: colors.textPrimary,
                  fontFeatures: AppType.tabular,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  prefixText: '#',
                  prefixStyle: AppType.value.copyWith(
                    color: colors.textSecondary,
                  ),
                  filled: true,
                  fillColor: colors.card,
                  enabledBorder: border(colors.cardBorder),
                  focusedBorder: border(colors.accent),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Reports where the finger is, 0 to 1 both ways. It takes the touch at once,
/// so the sheet round it neither scrolls nor closes.
class _DragArea extends StatelessWidget {
  const _DragArea({
    super.key,
    required this.height,
    required this.onAt,
    required this.child,
  });

  final double height;
  final ValueChanged<Offset> onAt;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: LayoutBuilder(
      builder: (context, box) {
        void report(PointerEvent e) => onAt(
          Offset(
            (e.localPosition.dx / box.maxWidth).clamp(0.0, 1.0),
            (e.localPosition.dy / height).clamp(0.0, 1.0),
          ),
        );
        return RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: {
            EagerGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                  EagerGestureRecognizer.new,
                  (_) {},
                ),
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: report,
            onPointerMove: report,
            child: child,
          ),
        );
      },
    ),
  );
}

const Color _white = Color(0xFFFFFFFF);
const Color _black = Color(0xFF000000);

/// A white ring with a thin dark edge, seen on any colour.
void _paintThumb(Canvas canvas, Offset at, double radius, Color fill) {
  canvas
    ..drawCircle(at, radius + 1, Paint()..color = _black.withValues(alpha: 0.3))
    ..drawCircle(at, radius, Paint()..color = _white)
    ..drawCircle(at, radius - 3, Paint()..color = fill);
}

class _ShadePainter extends CustomPainter {
  const _ShadePainter(this.hsv, this.corners);

  final HSVColor hsv;
  final BorderRadius corners;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = corners.toRRect(rect);
    canvas
      ..drawRRect(
        shape,
        Paint()
          ..shader = LinearGradient(
            colors: [_white, HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor()],
          ).createShader(rect),
      )
      ..drawRRect(
        shape,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_black.withValues(alpha: 0), _black],
          ).createShader(rect),
      );
    const r = 11.0;
    _paintThumb(
      canvas,
      Offset(
        (hsv.saturation * size.width).clamp(r, size.width - r),
        ((1 - hsv.value) * size.height).clamp(r, size.height - r),
      ),
      r,
      hsv.toColor(),
    );
  }

  @override
  bool shouldRepaint(_ShadePainter old) =>
      old.hsv != hsv || old.corners != corners;
}

class _HuePainter extends CustomPainter {
  const _HuePainter(this.hue);

  final double hue;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(size.height / 2)),
      Paint()
        ..shader = LinearGradient(
          colors: [
            for (var h = 0; h <= 360; h += 60)
              HSVColor.fromAHSV(1, h % 360, 1, 1).toColor(),
          ],
        ).createShader(rect),
    );
    final r = size.height / 2;
    _paintThumb(
      canvas,
      Offset((hue / 360 * size.width).clamp(r, size.width - r), r),
      r,
      HSVColor.fromAHSV(1, hue % 360, 1, 1).toColor(),
    );
  }

  @override
  bool shouldRepaint(_HuePainter old) => old.hue != hue;
}

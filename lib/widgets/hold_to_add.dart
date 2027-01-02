import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';

import '../gestures.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.g.dart';
import 'floating_glass_pill.dart';
import 'tab_carry.dart' show PagePicture;

/// A drop that was let go on.
class DropPick {
  const DropPick(this.drop, this.origin, this.hide, this.close);

  final QuickAdd drop;

  /// The middle of the drop, on the screen.
  final Offset origin;

  /// Takes the drops away at once: a page covers them now.
  final VoidCallback hide;

  /// Lets the drops go back into the +.
  final VoidCallback close;
}

/// The + of the bottom bar. A tap is [onTap]; held, it lets out one drop of
/// glass per choice, and the circle is dragged towards one and let go.
///
/// - The direction is enough: past a short pull the circle flows into the drop
///   that lies that way.
/// - Back in the middle, or any way no drop lies, letting go cancels.
/// - Held and let go without dragging, the drops stay, to be tapped.
/// - A flick needs no hold.
///
/// Light on slow phones: the page behind is blurred once, when it opens, and
/// every frame only cuts the moving shapes out of that one small picture. Words
/// and icons are one picture too. One painter draws it all; no widget is built
/// while it moves, nothing is drawn while it is still, and nothing is left
/// once it is closed.
class HoldToAdd extends StatefulWidget {
  const HoldToAdd({
    super.key,
    required this.drops,
    required this.onPick,
    required this.child,
    this.rest,
    this.page,
  });

  /// None: only a plain button.
  final List<QuickAdd> drops;
  final ValueChanged<DropPick> onPick;

  /// True while nothing behind the drops changes, so that the page can rest as
  /// one picture: until they have gone, or something was picked that stays on it.
  final ValueNotifier<bool>? rest;

  /// A small picture of the page behind, for the glass.
  final PagePicture? Function()? page;

  /// The button, which asks [HoldToAddState.held] before it takes a tap.
  final Widget child;

  static const Duration hold = Duration(milliseconds: 240);

  static HoldToAddState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<HoldToAddState>();

  @override
  State<HoldToAdd> createState() => HoldToAddState();
}

class HoldToAddState extends State<HoldToAdd>
    with SingleTickerProviderStateMixin {
  final OverlayPortalController _portal = OverlayPortalController();
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  _Drops? _scene;
  Size? _screen;

  int? _pointer;
  Offset _downAt = Offset.zero;
  bool _far = false;
  bool _picked = false;
  Timer? _timer;

  /// The finger that is down, or just went up, let the drops out: its tap is
  /// not one.
  bool get held => _held;
  bool _held = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    // Turned or folded: nothing is where it was.
    if (_screen != null && _screen != size && _scene != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _hide());
    }
    _screen = size;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ticker.dispose();
    _scene?.dispose();
    if (_scene != null) {
      final rest = widget.rest;
      WidgetsBinding.instance.addPostFrameCallback((_) => rest?.value = false);
    }
    super.dispose();
  }

  // ---------- the finger ----------

  void _down(PointerDownEvent e) {
    if (_pointer != null || widget.drops.isEmpty || _scene != null) return;
    _pointer = e.pointer;
    _downAt = e.position;
    _held = _far = false;
    _timer = Timer(HoldToAdd.hold, _open);
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final by = e.position - _downAt;
    if (_scene == null) {
      if (by.distance <= kTouchSlop) return;
      _open();
    }
    if (by.distance > kTouchSlop) _far = true;
    _aim(by);
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _timer?.cancel();
    final scene = _scene;
    if (scene == null) return;
    if (scene.chosen >= 0) {
      _pick(scene.chosen);
    } else if (_far) {
      close();
    }
  }

  void _cancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _timer?.cancel();
    close();
  }

  void _aim(Offset by) {
    final scene = _scene;
    if (scene == null || _picked) return;
    if (scene.aim(by)) Haptics.key();
    _wake();
  }

  /// A tap while the drops stay out.
  void _tapped(Offset at) {
    final scene = _scene;
    if (scene == null || _pointer != null || _picked) return;
    final hit = scene.dropAt(at);
    if (hit < 0) return close();
    scene.point(hit);
    Haptics.key();
    _pick(hit);
  }

  void _pick(int i) {
    final scene = _scene!;
    _picked = true;
    _wake();
    widget.onPick(
      DropPick(widget.drops[i], scene.spots[i], _hide, () {
        widget.rest?.value = false;
        close();
      }),
    );
  }

  // ---------- out and back ----------

  void _open() {
    _timer?.cancel();
    final box = context.findRenderObject();
    if (_scene != null || !mounted || box is! RenderBox || !box.attached) {
      return;
    }
    _held = true;
    _picked = false;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _scene = _Drops(
      drops: widget.drops,
      home: box.localToGlobal(box.size.center(Offset.zero)),
      screen: MediaQuery.sizeOf(context),
      colors: AppColors.of(context),
      corner: AppShape.of(context).bar,
      text: Theme.of(context).textTheme.bodyMedium!,
      scaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
      ratio: MediaQuery.devicePixelRatioOf(context),
      page: widget.page?.call(),
      still: still,
    )..out = true;
    Haptics.tap();
    widget.rest?.value = true;
    setState(_portal.show);
    _wake();
  }

  /// Back into the +.
  void close() {
    final scene = _scene;
    if (scene == null) return;
    scene.goHome();
    _wake();
  }

  void _hide() {
    if (_scene == null) return;
    _ticker.stop();
    _scene!.dispose();
    _scene = null;
    widget.rest?.value = false;
    if (mounted) setState(_portal.hide);
  }

  void _wake() {
    if (_ticker.isActive || _scene == null) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration at) {
    final scene = _scene!;
    final seconds = (at - _last).inMicroseconds / 1e6;
    _last = at;
    // A slow frame slows the motion down; it never skips ahead.
    final moving = scene.step(math.min(seconds, 1 / 30));
    if (moving) return;
    _ticker.stop();
    if (!scene.out) _hide();
  }

  @override
  Widget build(BuildContext context) {
    final scene = _scene;
    return PopScope(
      canPop: scene == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) close();
      },
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (context) => _scene == null
            ? const SizedBox.shrink()
            : Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTapUp: (d) => _tapped(d.globalPosition),
                  child: RepaintBoundary(
                    child: CustomPaint(
                      key: const Key('add-drops'),
                      painter: _DropsPainter(_scene!),
                      size: Size.infinite,
                    ),
                  ),
                ),
              ),
        child: Semantics(
          // TalkBack has no drag: the same choices in its actions menu.
          customSemanticsActions: {
            for (final drop in widget.drops)
              CustomSemanticsAction(label: drop.label): () =>
                  widget.onPick(DropPick(drop, _middle(), () {}, () {})),
          },
          child: Listener(
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _cancel,
            // The painter draws the button while the drops are out.
            child: Visibility.maintain(
              visible: scene == null,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }

  Offset _middle() {
    final box = context.findRenderObject()! as RenderBox;
    return box.localToGlobal(box.size.center(Offset.zero));
  }
}

/// One drop on its way: [p] runs from 0 in the + to 1 in its place.
class _Drop {
  double p = 0;
  double v = 0;

  /// How far the circle has taken it, 0 to 1.
  double taken = 0;
}

/// Where everything is, and the springs that move it.
class _Drops extends ChangeNotifier {
  _Drops({
    required this.drops,
    required this.home,
    required this.screen,
    required this.colors,
    required this.corner,
    required TextStyle text,
    required TextScaler scaler,
    required double ratio,
    required PagePicture? page,
    required this.still,
  }) : angles = _fan(drops.length),
       circle = home,
       target = home {
    final reach = drops.length > 3 ? _farReach : _reach;
    spots = [
      for (final a in angles)
        home + Offset(math.cos(a) * reach, -math.sin(a) * reach),
    ];
    _sprites = _Sprites(drops, text, scaler, ratio);
    if (page != null) _takeGlass(page);
  }

  final List<QuickAdd> drops;
  final Offset home;
  final Size screen;
  final AppColors colors;
  final double corner;

  /// Reduced motion: everything is where it is going.
  final bool still;

  final List<double> angles;
  late final List<Offset> spots;
  late final List<_Drop> at = [for (final _ in drops) _Drop()];

  Offset circle;
  Offset _speed = Offset.zero;
  Offset target;

  bool out = false;
  int chosen = -1;
  double _age = 0;
  double ring = 0;

  late final _Sprites _sprites;
  ui.Image? _glass;
  ui.ImageShader? glass;

  static const double rest = 28;
  static const double lead = DesignTokens.addSize / 2;
  static const double _reach = 144;
  static const double _farReach = 190;

  /// The pull that chooses, and the one that has gone all the way.
  static const double _choose = 42;
  static const double _whole = 40;

  /// From straight up to straight left, over the thumb.
  static List<double> _fan(int count) => [
    for (final degrees in switch (count) {
      1 => const [135],
      2 => const [105, 165],
      3 => const [90, 135, 180],
      _ => const [90, 120, 150, 180],
    })
      degrees * math.pi / 180,
  ];

  /// The bar's glass: the page under the drops, blurred once by what the bar
  /// blurs it. A third of the size is plenty for something that soft.
  void _takeGlass(PagePicture page) {
    var area = Rect.fromCircle(center: home, radius: lead * 2);
    for (final spot in spots) {
      area = area.expandToInclude(
        Rect.fromCircle(center: spot, radius: rest * 2),
      );
    }
    const scale = 0.33;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(scale)
      ..translate(-area.left, -area.top)
      ..drawRect(area, Paint()..color = colors.background)
      ..saveLayer(
        area,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: DesignTokens.navBlur,
            sigmaY: DesignTokens.navBlur,
            tileMode: TileMode.clamp,
          ),
      )
      ..drawRect(area, Paint()..color = colors.background)
      ..drawImageRect(
        page.image,
        Offset.zero &
            Size(page.image.width.toDouble(), page.image.height.toDouble()),
        page.at,
        Paint()..filterQuality = FilterQuality.low,
      );
    final fade = Rect.fromLTWH(
      0,
      screen.height - DesignTokens.scrimHeight,
      screen.width,
      DesignTokens.scrimHeight,
    );
    canvas
      ..drawRect(
        fade,
        Paint()..shader = FloatingGlassPill.scrimOf(colors).createShader(fade),
      )
      ..restore();
    final picture = recorder.endRecording();
    _glass = picture.toImageSync(
      (area.width * scale).ceil(),
      (area.height * scale).ceil(),
    );
    picture.dispose();
    page.image.dispose();
    glass = ui.ImageShader(
      _glass!,
      TileMode.clamp,
      TileMode.clamp,
      (Matrix4.identity()
            ..translateByDouble(area.left, area.top, 0, 1)
            ..scaleByDouble(1 / scale, 1 / scale, 1, 1))
          .storage,
      filterQuality: FilterQuality.medium,
    );
  }

  /// The circle follows a finger [by] from where it went down. True when that
  /// chose another drop.
  bool aim(Offset by) {
    final pull = by.distance;
    var next = -1;
    if (pull > _choose) {
      var angle = math.atan2(-by.dy, by.dx);
      if (angle < -1) angle += 2 * math.pi;
      var nearest = 0.62;
      for (var i = 0; i < angles.length; i++) {
        final off = (angles[i] - angle).abs();
        if (off < nearest) {
          nearest = off;
          next = i;
        }
      }
    }
    if (next >= 0) {
      final t = 0.35 + 0.65 * ((pull - _choose) / _whole).clamp(0.0, 1.0);
      target = Offset.lerp(home + by, spots[next], t)!;
    } else {
      // Nothing that way: it follows less and less willingly.
      final f = pull > _choose
          ? _choose / pull + 0.35 * (1 - _choose / pull)
          : 1.0;
      target = home + by * f;
    }
    if (next == chosen) return false;
    chosen = next;
    return next >= 0;
  }

  void point(int i) {
    chosen = i;
    target = spots[i];
  }

  void goHome() {
    out = false;
    chosen = -1;
    target = home;
  }

  int dropAt(Offset p) {
    for (var i = 0; i < spots.length; i++) {
      if ((spots[i] - p).distance < 44) return i;
    }
    return -1;
  }

  /// Moves everything on by [seconds]. False once it is all still.
  bool step(double seconds) {
    if (still) {
      for (var i = 0; i < at.length; i++) {
        at[i]
          ..p = out ? 1 : 0
          ..taken = i == chosen ? 1 : 0;
      }
      circle = target;
      ring = 1;
      notifyListeners();
      return false;
    }
    var moving = false;
    // Small steps keep a stiff spring steady at any frame rate.
    final steps = math.max(1, (seconds * 240).ceil());
    final h = seconds / steps;
    for (var n = 0; n < steps; n++) {
      _age += h;
      moving = false;
      for (var i = 0; i < at.length; i++) {
        final d = at[i];
        final waits = out && _age <= i * 0.045;
        final to = out && !waits ? 1.0 : 0.0;
        d.v += (-(out ? 330 : 520) * (d.p - to) - (out ? 23 : 44) * d.v) * h;
        d.p += d.v * h;
        final hold = i == chosen ? 1.0 : 0.0;
        d.taken += (hold - d.taken) * (1 - math.exp(-h * 22));
        if (waits ||
            (d.p - to).abs() > 0.001 ||
            d.v.abs() > 0.01 ||
            (hold - d.taken).abs() > 0.004) {
          moving = true;
        }
      }
      final stiff = chosen >= 0 ? 430.0 : 700.0;
      final damp = chosen >= 0 ? 31.0 : 50.0;
      _speed += ((target - circle) * stiff - _speed * damp) * h;
      circle += _speed * h;
      if ((target - circle).distance > 0.1 || _speed.distance > 1) {
        moving = true;
      }
      if (ring < 1) {
        ring = math.min(1, ring + h * 2.2);
        moving = true;
      }
    }
    if (!moving) {
      // Land exactly.
      for (var i = 0; i < at.length; i++) {
        at[i]
          ..p = out ? 1 : 0
          ..v = 0
          ..taken = i == chosen ? 1 : 0;
      }
      circle = target;
      _speed = Offset.zero;
    }
    notifyListeners();
    return moving;
  }

  @override
  void dispose() {
    _sprites.image.dispose();
    glass?.dispose();
    _glass?.dispose();
    super.dispose();
  }
}

/// The + and every choice's icon and name, drawn once as one picture. They are
/// only moved, sized and coloured after that, so the ink here does not matter.
class _Sprites {
  _Sprites(
    List<QuickAdd> drops,
    TextStyle text,
    TextScaler scaler,
    double ratio,
  ) {
    // The chosen name grows by a fifth.
    final scale = ratio * 1.2;
    const gap = 2.0;
    final ink = Paint();
    TextPainter glyph(IconData icon, double size) => TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          inherit: false,
          fontSize: size,
          height: 1,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          foreground: ink,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    TextPainter name(String label) => TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          inherit: false,
          fontSize: 14,
          fontWeight: FontWeight.w500,
          fontFamily: text.fontFamily,
          fontFamilyFallback: text.fontFamilyFallback,
          foreground: ink,
        ),
      ),
      textScaler: scaler,
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final all = [
      glyph(AppIcons.add, AppIconObservedSize.fabGlyph),
      for (final d in drops) glyph(d.icon, 24),
      for (final d in drops) name(drops.length > 3 ? d.short : d.label),
    ];
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(scale);
    var y = 0.0;
    var width = 1.0;
    final boxes = <Rect>[];
    for (final p in all) {
      p.paint(canvas, Offset(0, y));
      boxes.add(Offset(0, y) & p.size);
      y += p.height + gap;
      width = math.max(width, p.width);
      p.dispose();
    }
    final picture = recorder.endRecording();
    image = picture.toImageSync((width * scale).ceil(), (y * scale).ceil());
    picture.dispose();
    plus = _Sprite(boxes.first, scale);
    icons = [
      for (var i = 0; i < drops.length; i++) _Sprite(boxes[1 + i], scale),
    ];
    names = [
      for (var i = 0; i < drops.length; i++)
        _Sprite(boxes[1 + drops.length + i], scale),
    ];
  }

  late final ui.Image image;
  late final _Sprite plus;
  late final List<_Sprite> icons;
  late final List<_Sprite> names;
}

class _Sprite {
  _Sprite(Rect box, double scale)
    : size = box.size,
      source = Rect.fromLTRB(
        box.left * scale,
        box.top * scale,
        box.right * scale,
        box.bottom * scale,
      );

  final Size size;
  final Rect source;
}

class _DropsPainter extends CustomPainter {
  _DropsPainter(this.s) : super(repaint: s);

  final _Drops s;

  static const double _dim = 0.74;

  final Paint _fill = Paint();
  final Paint _edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  final Paint _ink = Paint()..filterQuality = FilterQuality.medium;

  static double _unit(double v) => v.clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final colors = s.colors;
    var sum = 0.0;
    var near = 0.0;
    for (final d in s.at) {
      sum += d.p;
      near = math.max(near, d.taken);
    }
    final m = _unit(sum / s.at.length);
    final away = (s.circle - s.home).distance;
    final r = _Drops.lead + 3 * near;

    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = colors.shadow.withValues(alpha: _dim * m),
    );

    // A breath out of the + as it opens, and the place it has left.
    final line = Paint()..style = PaintingStyle.stroke;
    if (s.ring < 1) {
      canvas.drawCircle(
        s.home,
        _Drops.lead + 70 * s.ring,
        line
          ..strokeWidth = 2
          ..color = colors.accent.withValues(alpha: 0.35 * (1 - s.ring)),
      );
    }
    if (away > 10 && m > 0.05) {
      canvas.drawCircle(
        s.home,
        24,
        line
          ..strokeWidth = 1.5
          ..color = colors.accent.withValues(
            alpha: 0.28 * m * _unit((away - 10) / 50),
          ),
      );
    }

    // The shapes, bottom to top. Each is the blurred page under its tint, put
    // down in one go: it covers what it overlaps and leaves no seam, so they
    // read as one liquid.
    final parts = <(Path, Color, double, ui.Shader?)>[];
    final places = <Offset>[];
    final radii = <double>[];
    for (var i = 0; i < s.at.length; i++) {
      final d = s.at[i];
      final place = Offset.lerp(s.home, s.spots[i], d.p)!;
      final radius =
          ui.lerpDouble(10, _Drops.rest, d.p.clamp(0.0, 1.2))! *
          (1 + 0.04 * d.taken);
      places.add(place);
      radii.add(radius);
      if (d.p < 0.01) continue;
      final blue = math.max(_unit(d.taken * 1.15), 1 - _unit(d.p * 1.6));
      final color = Color.lerp(colors.card, colors.accent, blue)!;
      final Path? neck;
      final Offset from;
      if (d.taken > 0.02) {
        from = s.circle;
        neck = _neck(from, r, place, radius, 60);
      } else if (d.p < 0.98 && away < 12) {
        from = s.home;
        neck = _neck(from, _Drops.rest, place, radius, 34);
      } else {
        from = s.home;
        neck = null;
      }
      if (neck != null) {
        parts.insert(0, (
          neck,
          colors.accent,
          1,
          ui.Gradient.linear(
            from,
            place,
            [
              _tintOf(color, blue, m).withValues(alpha: 0),
              _tintOf(color, blue, m),
            ],
            const [0.2, 0.85],
          ),
        ));
      }
      parts.add((
        Path()..addOval(Rect.fromCircle(center: place, radius: radius)),
        color,
        blue,
        null,
      ));
    }
    final lead = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromCircle(center: s.circle, radius: r),
          Radius.circular(ui.lerpDouble(math.min(s.corner, r), r, m)!),
        ),
      );
    if (m < 1) {
      // The button's own shadow goes as the page dims.
      canvas.drawPath(
        lead.shift(const Offset(0, DesignTokens.navShadowY)),
        Paint()
          ..color = colors.shadow.withValues(alpha: colors.shadow.a * (1 - m))
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            Shadow.convertRadiusToSigma(DesignTokens.navShadowBlur),
          ),
      );
    }
    parts.add((lead, colors.accent, 1, null));

    // The edge first: each part then covers the half that lies inside it, and
    // what is left is one hairline around them all.
    _edge.color = colors.cardBorder.withValues(alpha: colors.cardBorder.a * m);
    for (final (path, _, _, _) in parts) {
      canvas.drawPath(path, _edge);
    }
    final glass = s.glass;
    for (final (path, color, blue, shader) in parts) {
      final tint = _tintOf(color, blue, m);
      if (glass == null) {
        _fill.color = Color.alphaBlend(tint, colors.background);
      } else {
        _fill
          ..shader = glass
          ..colorFilter = ColorFilter.mode(tint, BlendMode.srcOver);
      }
      canvas.drawPath(path, _fill);
      // A neck runs from the circle's colour into its drop's.
      if (shader != null) canvas.drawPath(path, Paint()..shader = shader);
    }

    // Icons and names.
    final onDim =
        colors.textPrimary.computeLuminance() >
            colors.background.computeLuminance()
        ? colors.textPrimary
        : colors.background;
    _draw(
      canvas,
      s._sprites.plus,
      s.circle,
      1 - 0.5 * near,
      colors.onAccent.withValues(alpha: 1 - _unit(near * 1.5)),
    );
    for (var i = 0; i < s.at.length; i++) {
      final d = s.at[i];
      final shown = _unit(d.p * 1.6 - 0.6);
      if (shown == 0) continue;
      _draw(
        canvas,
        s._sprites.icons[i],
        places[i],
        ui.lerpDouble(0.5, 1, shown)! * (1 + 0.1 * d.taken),
        Color.lerp(
          colors.textPrimary,
          colors.onAccent,
          _unit(d.taken * 1.4),
        )!.withValues(alpha: shown),
      );
      final name = s._sprites.names[i];
      final named = _unit(d.p * 2 - 1);
      final grown = 1 + 0.2 * d.taken;
      final box = name.size * grown;
      const margin = 12.0;
      final left = (places[i].dx - box.width / 2).clamp(
        margin,
        math.max(margin, size.width - margin - box.width),
      );
      final quiet = 1 - 0.55 * near * (1 - d.taken);
      _draw(
        canvas,
        name,
        Offset(
          left + box.width / 2,
          places[i].dy -
              radii[i] -
              10 -
              box.height / 2 -
              4 * d.taken +
              8 * (1 - named),
        ),
        grown,
        onDim.withValues(alpha: named * quiet),
      );
    }
  }

  /// A tint as strong as the bar's over its blur. What is [blue] keeps more of its
  /// colour: the icon on it has to stay clear over a bright page.
  Color _tintOf(Color color, double blue, double m) {
    const fill = DesignTokens.navCapsuleFillAlpha;
    final whole = s.glass == null
        ? DesignTokens.glassPlainAlpha
        : ui.lerpDouble(fill, (1 + fill) / 2, blue)!;
    return color.withValues(alpha: ui.lerpDouble(1, whole, m)!);
  }

  void _draw(Canvas canvas, _Sprite sprite, Offset at, double by, Color color) {
    canvas.drawImageRect(
      s._sprites.image,
      sprite.source,
      Rect.fromCenter(
        center: at,
        width: sprite.size.width * by,
        height: sprite.size.height * by,
      ),
      _ink..colorFilter = ColorFilter.mode(color, BlendMode.srcIn),
    );
  }

  /// The liquid between two circles: it thins as they part and lets go once
  /// the gap is [reach]. Null when there is none.
  static Path? _neck(Offset a, double ra, Offset b, double rb, double reach) {
    final d = (b - a).distance;
    if (d < 1 || d > ra + rb + reach || d <= (ra - rb).abs()) return null;
    var u1 = 0.0;
    var u2 = 0.0;
    if (d < ra + rb) {
      u1 = math.acos(
        ((ra * ra + d * d - rb * rb) / (2 * ra * d)).clamp(-1.0, 1.0),
      );
      u2 = math.acos(
        ((rb * rb + d * d - ra * ra) / (2 * rb * d)).clamp(-1.0, 1.0),
      );
    }
    final along = (b - a).direction;
    final spread = math.acos(((ra - rb) / d).clamp(-1.0, 1.0));
    final close = _unit(1 - (d - ra - rb) / reach);
    final v = 0.5 * ui.lerpDouble(0.55, 1, close)!;
    final a1 = along + u1 + (spread - u1) * v;
    final a2 = along - u1 - (spread - u1) * v;
    final b1 = along + math.pi - u2 - (math.pi - u2 - spread) * v;
    final b2 = along - math.pi + u2 + (math.pi - u2 - spread) * v;
    Offset on(Offset o, double r, double angle) =>
        o + Offset.fromDirection(angle, r);
    final p1 = on(a, ra, a1), p2 = on(a, ra, a2);
    final p3 = on(b, rb, b1), p4 = on(b, rb, b2);
    final total = ra + rb;
    final pull =
        math.min(v * 2.4, (p1 - p3).distance / total) *
        math.min(1, d * 2 / total);
    const quarter = math.pi / 2;
    final h1 = on(p1, ra * pull, a1 - quarter);
    final h2 = on(p2, ra * pull, a2 + quarter);
    final h3 = on(p3, rb * pull, b1 + quarter);
    final h4 = on(p4, rb * pull, b2 - quarter);
    return Path()
      ..moveTo(p1.dx, p1.dy)
      ..cubicTo(h1.dx, h1.dy, h3.dx, h3.dy, p3.dx, p3.dy)
      ..lineTo(p4.dx, p4.dy)
      ..cubicTo(h4.dx, h4.dy, h2.dx, h2.dy, p2.dx, p2.dy)
      ..close();
  }

  @override
  bool shouldRepaint(_DropsPainter old) => old.s != s;
}

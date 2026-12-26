import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

/// Repaint boundary around the whole app. The Android scroll-capture bridge
/// asks this boundary for a rasterised frame after each programmatic scroll,
/// so tiles come from Flutter's renderer instead of a system PixelCopy (which
/// cannot read Impeller's Vulkan surface on some phones).
final GlobalKey kScrollCaptureBoundary = GlobalKey(
  debugLabel: 'scroll-capture-boundary',
);

/// Dart half of the Android 12+ "Capture more" / long-screenshot bridge.
///
/// Android only offers a scrolling screenshot when a window view implements a
/// [ScrollCaptureCallback]. Flutter draws into one surface and registers no
/// callback, so the OS never finds Dhadda's scrollables. `ScrollCaptureBridge`
/// on the Kotlin side registers the callback and calls these methods:
///
/// * `describe` - viewport bounds of the largest visible vertical scrollable.
/// * `prepare`  - remember the original offset before the first tile.
/// * `capture`  - jump to a requested offset, rasterise the viewport, return
///   the PNG plus the offset that was actually reached.
/// * `finish`   - restore the original offset after capture ends.
class ScrollCaptureController {
  static const MethodChannel _channel = MethodChannel('expense/scroll_capture');

  /// Call once after [WidgetsFlutterBinding] is initialised.
  void install() {
    _channel.setMethodCallHandler(_onCall);
  }

  ScrollableState? _scrollable;
  Rect _viewport = Rect.zero;
  double _original = 0;
  double _dpr = 1;

  Future<dynamic> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'describe':
        return _describe();
      case 'prepare':
        return _prepare();
      case 'capture':
        final args = call.arguments as Map<dynamic, dynamic>;
        return _capture((args['target'] as num).toDouble());
      case 'finish':
        return _finish();
      default:
        return null;
    }
  }

  double get _pixelRatio {
    try {
      return WidgetsBinding.instance.platformDispatcher.views.first
          .devicePixelRatio;
    } catch (_) {
      return 1;
    }
  }

  /// Physical pixels per logical pixel, for translating system scroll deltas.
  double get devicePixelRatio => _pixelRatio;

  /// The scrollable whose viewport is largest and is actually painted at the
  /// moment of the screenshot. Tabs in [IndexedStack] keep their render objects
  /// alive but lay out inert tabs at zero size, so they cannot win here.
  ScrollableState? findActiveScrollable() {
    final root = WidgetsBinding.instance.rootElement;
    final rootRender = WidgetsBinding.instance.rootElement?.findRenderObject();
    if (root == null || rootRender == null) return null;

    final logicalScreen =
        WidgetsBinding.instance.platformDispatcher.views.first.physicalSize /
        _pixelRatio;

    ScrollableState? best;
    double bestArea = 0;

    void visit(Element element) {
      if (element is StatefulElement && element.state is ScrollableState) {
        final scrollable = element.state as ScrollableState;
        final direction = scrollable.widget.axisDirection;
        final position = scrollable.position;
        final render = scrollable.context.findRenderObject();
        if ((direction == AxisDirection.down || direction == AxisDirection.up) &&
            render is RenderBox &&
            render.hasSize &&
            render.size.width > logicalScreen.width / 3 &&
            render.size.height > logicalScreen.height / 2 &&
            (position.extentAfter > 1 || position.extentBefore > 1)) {
          final topLeft = render.localToGlobal(Offset.zero);
          if (topLeft.dx < logicalScreen.width &&
              topLeft.dy < logicalScreen.height &&
              topLeft.dx + render.size.width > 0 &&
              topLeft.dy + render.size.height > 0 &&
              _isPainted(rootRender, render)) {
            final area = render.size.width * render.size.height;
            if (area > bestArea) {
              best = scrollable;
              bestArea = area;
            }
          }
        }
      }
      element.visitChildElements(visit);
    }

    visit(root);
    return best;
  }

  /// Hit-test the centre of [target] and only accept it when the hit path
  /// reaches it. A pushed sheet or dialog covers the list underneath, and a
  /// long screenshot of the covered list would be wrong.
  bool _isPainted(RenderObject root, RenderBox target) {
    if (root is! RenderView) return false;
    final centre = target.localToGlobal(target.size.center(Offset.zero));
    final hit = HitTestResult();
    root.hitTest(hit, position: centre);
    for (final entry in hit.path) {
      // Words are hit as a TextSpan, and their paragraph comes next.
      final hitTarget = entry.target;
      RenderObject? node = hitTarget is RenderObject ? hitTarget : null;
      while (node != null) {
        if (node == target) return true;
        node = node.parent;
      }
    }
    return false;
  }

  Future<Map<String, dynamic>> _describe() async {
    _dpr = _pixelRatio;
    final scrollable = findActiveScrollable();
    if (scrollable == null) return <String, dynamic>{};
    final render = scrollable.context.findRenderObject()! as RenderBox;
    final topLeft = render.localToGlobal(Offset.zero);
    _viewport = topLeft & render.size;
    return <String, dynamic>{
      'left': _viewport.left * _dpr,
      'top': _viewport.top * _dpr,
      'width': _viewport.width * _dpr,
      'height': _viewport.height * _dpr,
      'offset': scrollable.position.pixels,
      'dpr': _dpr,
    };
  }

  Future<bool> _prepare() async {
    _scrollable = findActiveScrollable();
    if (_scrollable == null) return false;
    _original = _scrollable!.position.pixels;
    return true;
  }

  Future<Map<String, dynamic>> _capture(double target) async {
    final scrollable = _scrollable;
    final boundary = kScrollCaptureBoundary.currentContext?.findRenderObject();
    if (scrollable == null || boundary is! RenderRepaintBoundary) {
      return <String, dynamic>{'offset': _original, 'bytes': Uint8List(0)};
    }

    final position = scrollable.position;
    position.jumpTo(target.clamp(position.minScrollExtent, position.maxScrollExtent));
    await WidgetsBinding.instance.endOfFrame;

    final frame = await boundary.toImage(pixelRatio: _dpr);
    final crop = Rect.fromLTRB(
      (_viewport.left * _dpr).floorToDouble(),
      (_viewport.top * _dpr).floorToDouble(),
      (_viewport.right * _dpr).ceilToDouble(),
      (_viewport.bottom * _dpr).ceilToDouble(),
    );
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder, crop);
    canvas.drawImage(frame, Offset(-crop.left, -crop.top), Paint());
    final picture = recorder.endRecording();
    final tile = await picture.toImage(crop.width.round(), crop.height.round());
    final data = await tile.toByteData(format: ImageByteFormat.png);
    return <String, dynamic>{
      'offset': position.pixels,
      'bytes': data == null
          ? Uint8List(0)
          : Uint8List.view(data.buffer, data.offsetInBytes, data.lengthInBytes),
    };
  }

  Future<bool> _finish() async {
    final scrollable = _scrollable;
    if (scrollable != null) {
      final position = scrollable.position;
      position.jumpTo(_original);
    }
    _scrollable = null;
    return true;
  }
}

/// Dart half of HyperOS's own (non-AOSP) long-screenshot flow.
///
/// The invisible native proxy in `MiuiLongScreenshotBridge.kt` must answer
/// `canScrollVertically` synchronously, so Flutter pushes its answer on every
/// scroll and refreshes it on a timer. HyperOS then calls `scrollBy` on the
/// proxy; that command is forwarded here and applied to the same scrollable.
class MiuiLongScreenshotController {
  static const MethodChannel _channel = MethodChannel('expense/long_screenshot');

  Timer? _refresh;
  ScrollableState? _active;
  DateTime _lastPush = DateTime.fromMillisecondsSinceEpoch(0);
  bool? _lastCanUp;
  bool? _lastCanDown;

  void install() {
    _channel.setMethodCallHandler(_onCall);
    _refresh ??= Timer.periodic(const Duration(milliseconds: 500), (_) {
      final scrollable = scrollCapture.findActiveScrollable();
      if (scrollable == null) return;
      _active = scrollable;
      _push(scrollable.position.extentBefore > 1, scrollable.position.extentAfter > 1);
    });
  }

  Future<dynamic> _onCall(MethodCall call) async {
    if (call.method != 'scrollBy') return null;
    final dy = (call.arguments['dy'] as num).toDouble();
    final scrollable = _active ?? scrollCapture.findActiveScrollable();
    if (scrollable == null) return false;
    _active = scrollable;
    final position = scrollable.position;
    final dpr = scrollCapture.devicePixelRatio;
    position.jumpTo(
      (position.pixels + dy / dpr).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
    // HyperOS checks canScrollVertically immediately after each scroll, so
    // publish the new end-of-list state without waiting for the next frame.
    _push(position.extentBefore > 1, position.extentAfter > 1, force: true);
    return true;
  }

  /// Called from a root [NotificationListener] on every Flutter scroll.
  void onScroll(ScrollMetrics metrics) {
    _push(metrics.extentBefore > 1, metrics.extentAfter > 1);
  }

  void _push(bool canUp, bool canDown, {bool force = false}) {
    // The native side only stores these two flags: while scrolling they
    // rarely change, so skip the platform call when nothing is new.
    if (!force && canUp == _lastCanUp && canDown == _lastCanDown) return;
    final now = DateTime.now();
    if (!force && now.difference(_lastPush).inMilliseconds < 40) return;
    _lastPush = now;
    _lastCanUp = canUp;
    _lastCanDown = canDown;
    unawaited(
      _channel.invokeMethod('state', {
        'canUp': canUp,
        'canDown': canDown,
      }),
    );
  }
}

/// Installed once at startup. Safe to construct before the first frame: the
/// channel handlers only touch the widget tree when Android asks for a tile.
final ScrollCaptureController scrollCapture = ScrollCaptureController();

/// HyperOS long-screenshot proxy controller.
final MiuiLongScreenshotController miuiLongScreenshot =
    MiuiLongScreenshotController();

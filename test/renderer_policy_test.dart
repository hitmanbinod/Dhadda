import 'package:expense/renderer_policy.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Decision = ({String renderer, bool decided, double? impellerRasterMs});

void main() {
  _Decision? impeller(
    double p75, {
    double hz = 120,
    int frames = 700,
    int gestures = 4,
  }) => RendererPolicy.decide(
    active: 'impeller',
    p75RasterMs: p75,
    impellerRasterMs: 0,
    frames: frames,
    gestures: gestures,
    refreshRate: hz,
  );

  _Decision? skia(
    double p75, {
    double impellerMs = 19,
    int frames = 700,
    int gestures = 4,
  }) => RendererPolicy.decide(
    active: 'skia',
    p75RasterMs: p75,
    impellerRasterMs: impellerMs,
    frames: frames,
    gestures: gestures,
    refreshRate: 120,
  );

  group('Impeller against the refresh period', () {
    // Period: 60 Hz 16.67 ms, 90 Hz 11.11 ms, 120 Hz 8.33 ms.
    // Slow over 1.2x (20.0 / 13.33 / 10.0), fine under 1.0x.
    for (final (hz, fine, slow, band) in [
      (60.0, 15.0, 21.0, 18.0),
      (90.0, 10.0, 14.0, 12.0),
      (120.0, 7.5, 10.5, 9.0),
    ]) {
      test('$hz Hz: fine, slow and margin band', () {
        final f = impeller(fine, hz: hz)!;
        expect((f.renderer, f.decided), ('impeller', true));
        final s = impeller(slow, hz: hz)!;
        expect((s.renderer, s.decided), ('skia', false));
        expect(s.impellerRasterMs, slow);
        expect(impeller(band, hz: hz), isNull, reason: 'keep measuring');
      });
    }

    test('the same p75 is fine at 60 Hz and slow at 120 Hz', () {
      expect(impeller(12, hz: 60)!.renderer, 'impeller');
      expect(impeller(12, hz: 120)!.renderer, 'skia');
    });

    test('exact edges: 1.0x is in the band, 1.2x is in the band', () {
      final period = RendererPolicy.framePeriodMs(120);
      expect(impeller(period, hz: 120), isNull);
      expect(impeller(period * 1.2, hz: 120), isNull);
      expect(impeller(period * 1.2 + 0.01, hz: 120)!.renderer, 'skia');
      expect(impeller(period - 0.01, hz: 120)!.renderer, 'impeller');
    });

    test('an unknown refresh rate is treated as 60 Hz', () {
      expect(RendererPolicy.framePeriodMs(0), closeTo(16.67, 0.01));
      expect(RendererPolicy.framePeriodMs(-1), closeTo(16.67, 0.01));
    });
  });

  group('margin band cap', () {
    test('keeps measuring until the cap, then splits the band in two', () {
      // 120 Hz band is 8.33 .. 10.0; the middle is 9.17.
      expect(impeller(9.0, frames: RendererPolicy.capFrames - 1), isNull);
      final below = impeller(9.0, frames: RendererPolicy.capFrames)!;
      expect((below.renderer, below.decided), ('impeller', true));
      final above = impeller(9.5, frames: RendererPolicy.capFrames)!;
      expect((above.renderer, above.decided), ('skia', false));
    });

    test('outside the band the cap changes nothing', () {
      expect(impeller(5, frames: 5000)!.renderer, 'impeller');
      expect(impeller(15, frames: 5000)!.renderer, 'skia');
    });
  });

  group('enough evidence', () {
    test('too few frames: no decision, however clear the result', () {
      expect(impeller(30, frames: RendererPolicy.minFrames - 1), isNull);
      expect(impeller(2, frames: RendererPolicy.minFrames - 1), isNull);
      expect(skia(5, frames: RendererPolicy.minFrames - 1), isNull);
    });

    test('exactly the minimum is enough', () {
      expect(impeller(30, frames: RendererPolicy.minFrames), isNotNull);
    });

    test('too few gestures: no decision, however many frames', () {
      expect(impeller(30, gestures: RendererPolicy.minGestures - 1), isNull);
      expect(impeller(2, frames: 5000, gestures: 2), isNull);
      expect(skia(5, gestures: 2), isNull);
      expect(impeller(30, gestures: RendererPolicy.minGestures), isNotNull);
    });
  });

  group('Skia confirmation', () {
    test('kept only when at most 0.8x of Impeller', () {
      final kept = skia(15.2)!; // 19 * 0.8 = 15.2
      expect((kept.renderer, kept.decided), ('skia', true));
      final notKept = skia(15.3)!;
      expect((notKept.renderer, notKept.decided), ('impeller', true));
    });

    test('without a stored Impeller figure it goes back to Impeller', () {
      expect(skia(5, impellerMs: 0)!.renderer, 'impeller');
    });

    test('the Skia step ignores the refresh period', () {
      expect(skia(7, impellerMs: 19)!.renderer, 'skia');
    });
  });

  group('histogram', () {
    test('p75 of known samples is within a bucket', () {
      final h = RendererPolicy.parseHistogram('');
      for (var i = 0; i < 100; i++) {
        RendererPolicy.addToHistogram(h, 4.2);
      }
      expect(RendererPolicy.p75Ms(h), closeTo(4.2, RendererPolicy.bucketMs));
    });

    test('p75 picks the right bucket for mixed samples', () {
      final h = RendererPolicy.parseHistogram('');
      for (var i = 0; i < 70; i++) {
        RendererPolicy.addToHistogram(h, 5);
      }
      for (var i = 0; i < 30; i++) {
        RendererPolicy.addToHistogram(h, 20);
      }
      expect(RendererPolicy.p75Ms(h), closeTo(20, RendererPolicy.bucketMs));
      expect(RendererPolicy.frameCount(h), 100);
    });

    test('slow frames land in the last bucket; empty is zero', () {
      final h = RendererPolicy.parseHistogram('');
      expect(RendererPolicy.p75Ms(h), 0);
      RendererPolicy.addToHistogram(h, 900);
      expect(h.last, 1);
    });

    test('encode and parse round-trip, and tolerate junk', () {
      final h = RendererPolicy.parseHistogram('');
      RendererPolicy.addToHistogram(h, 1);
      RendererPolicy.addToHistogram(h, 33);
      final back = RendererPolicy.parseHistogram(
        RendererPolicy.encodeHistogram(h),
      );
      expect(back, h);
      expect(RendererPolicy.parseHistogram('3,x,2')[0], 3);
      expect(RendererPolicy.parseHistogram('3,x,2')[1], 0);
      expect(RendererPolicy.parseHistogram('3,x,2')[2], 2);
    });
  });

  group('meaningful frames', () {
    test('only frames inside a span of scrolling or route motion count', () {
      final spans = [(1000000, 2000000), (5000000, 5500000)];
      expect(RendererPolicy.inSpans(1500000, spans), isTrue);
      expect(RendererPolicy.inSpans(5200000, spans), isTrue);
      expect(RendererPolicy.inSpans(3000000, spans), isFalse);
      expect(RendererPolicy.inSpans(990000, spans), isTrue, reason: 'slack');
      expect(RendererPolicy.inSpans(900000, spans), isFalse);
      expect(RendererPolicy.inSpans(0, const []), isFalse);
    });
  });

  group('migration of saved prefs', () {
    ({
      String renderer,
      bool decided,
      double? impellerRasterMs,
      int? sdk,
      bool resetProgress,
    })?
    plan({
      int policyV = 0,
      String renderer = 'impeller',
      bool decided = false,
      int storedSdk = -1,
      int currentSdk = 35,
      bool bench = false,
    }) => RendererPolicy.planMigration(
      policyV: policyV,
      renderer: renderer,
      decided: decided,
      storedSdk: storedSdk,
      currentSdk: currentSdk,
      bench: bench,
    );

    test('v1 Skia decided stays Skia and records the SDK', () {
      final p = plan(renderer: 'skia', decided: true)!;
      expect((p.renderer, p.decided, p.sdk), ('skia', true, 35));
      expect(p.resetProgress, isFalse);
    });

    test('v1 Impeller decided becomes undecided and measures again', () {
      final p = plan(renderer: 'impeller', decided: true)!;
      expect((p.renderer, p.decided), ('impeller', false));
      expect(p.resetProgress, isTrue);
    });

    test('v1 undecided resets the counters and keeps the renderer', () {
      final onImpeller = plan(renderer: 'impeller')!;
      expect((onImpeller.renderer, onImpeller.decided), ('impeller', false));
      expect(onImpeller.resetProgress, isTrue);
      final onSkia = plan(renderer: 'skia')!;
      expect((onSkia.renderer, onSkia.decided), ('skia', false));
      expect(onSkia.resetProgress, isTrue);
    });

    test('the benchmark package (Skia decided) is kept on Skia', () {
      final p = plan(renderer: 'skia', decided: true, bench: true)!;
      expect((p.renderer, p.decided), ('skia', true));
      // And a later SDK change does not reopen it.
      expect(
        plan(
          policyV: 2,
          renderer: 'skia',
          decided: true,
          storedSdk: 34,
          currentSdk: 35,
          bench: true,
        ),
        isNull,
      );
    });

    test('v2 decided with the same SDK: nothing to do, app updates too', () {
      expect(
        plan(policyV: 2, renderer: 'skia', decided: true, storedSdk: 35),
        isNull,
      );
      expect(
        plan(policyV: 2, renderer: 'impeller', decided: true, storedSdk: 35),
        isNull,
      );
    });

    test('v2 decided, SDK changed: start over on Impeller', () {
      final p = plan(
        policyV: 2,
        renderer: 'skia',
        decided: true,
        storedSdk: 34,
      )!;
      expect((p.renderer, p.decided), ('impeller', false));
      expect(p.impellerRasterMs, 0);
      expect(p.resetProgress, isTrue);
    });

    test('v2 decided with no SDK recorded only records it', () {
      final p = plan(policyV: 2, renderer: 'impeller', decided: true)!;
      expect((p.renderer, p.decided, p.sdk), ('impeller', true, 35));
      expect(p.resetProgress, isFalse);
    });

    test('v2 undecided: nothing to migrate', () {
      expect(plan(policyV: 2, renderer: 'skia', decided: false), isNull);
    });
  });
}

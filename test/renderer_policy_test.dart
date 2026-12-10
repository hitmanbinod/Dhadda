import 'package:expense/renderer_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a strong GPU stays on Impeller for good', () {
    final r = RendererPolicy.decide(
      active: 'impeller',
      p75RasterMs: 5,
      impellerRasterMs: 0,
    )!;
    expect(r.renderer, 'impeller');
    expect(r.decided, isTrue);
  });

  test('a slow GPU tries Skia next launch, remembering Impeller time', () {
    final r = RendererPolicy.decide(
      active: 'impeller',
      p75RasterMs: 19,
      impellerRasterMs: 0,
    )!;
    expect(r.renderer, 'skia');
    expect(r.decided, isFalse);
    expect(r.impellerRasterMs, 19);
  });

  test('Skia is kept only when clearly faster', () {
    final faster = RendererPolicy.decide(
      active: 'skia',
      p75RasterMs: 7,
      impellerRasterMs: 19,
    )!;
    expect((faster.renderer, faster.decided), ('skia', true));

    final notFaster = RendererPolicy.decide(
      active: 'skia',
      p75RasterMs: 17,
      impellerRasterMs: 19,
    )!;
    expect((notFaster.renderer, notFaster.decided), ('impeller', true));
  });

  test('p75 of raster times', () {
    expect(RendererPolicy.p75Ms([1000, 2000, 3000, 4000, 5000]), 4.0);
  });
}

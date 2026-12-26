import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:hanlink/stream/fit_math.dart';

void main() {
  group('RemoteFitMath (HanLink self-developed scaling)', () {
    test(
        'landscape source fit inside landscape viewport preserves aspect and centers',
        () {
      const src = Size(1920, 1080);
      const vp = Size(1284, 703);
      final r = RemoteFitMath.contentRect(src, vp, mode: RemoteFitMode.fit);
      expect((r.width / r.height - 1920 / 1080).abs(), lessThan(0.001));
      expect(r.left, greaterThanOrEqualTo(0));
      expect(r.top, greaterThanOrEqualTo(0));
      expect(r.right, lessThanOrEqualTo(vp.width + 0.001));
      expect(r.bottom, lessThanOrEqualTo(vp.height + 0.001));
      expect(r.height, closeTo(vp.height, 0.001)); // height-limited
    });

    test(
        'tall portrait phone source fit inside landscape viewport centers horizontally without overflow',
        () {
      const src = Size(1440, 3168);
      const vp = Size(1284, 703);
      final r = RemoteFitMath.contentRect(src, vp, mode: RemoteFitMode.fit);
      expect(r.height, closeTo(703, 0.001));
      expect(r.width, closeTo(703 * 1440 / 3168, 0.01));
      expect(r.left, greaterThan(0));
      expect(r.top, closeTo(0, 0.001));
      expect((vp.width - r.right - r.left).abs(), lessThan(0.001));
    });

    test('stretch fills exact viewport ignoring aspect', () {
      final r = RemoteFitMath.contentRect(
        const Size(1920, 1080),
        const Size(800, 600),
        mode: RemoteFitMode.stretch,
      );
      expect(r, const Rect.fromLTWH(0, 0, 800, 600));
    });

    test('original 1:1 uses logical source size plus pan offset', () {
      final r = RemoteFitMath.contentRect(
        const Size(1920, 1080),
        const Size(800, 600),
        mode: RemoteFitMode.original,
        panOffset: const Offset(15, -20),
      );
      expect(r.width, 1920);
      expect(r.height, 1080);
      expect(r.left, closeTo((800 - 1920) / 2 + 15, 0.001));
      expect(r.top, closeTo((600 - 1080) / 2 - 20, 0.001));
    });

    test(
        'normalized mouse mapping center/corners accurate and letterbox returns null',
        () {
      const src = Size(1920, 1080);
      const vp = Size(1000, 1000); // fit -> height 562.5 centered vertically
      final r = RemoteFitMath.contentRect(src, vp, mode: RemoteFitMode.fit);

      final center = RemoteFitMath.toNormalized(
        Offset(vp.width / 2, r.top + r.height / 2),
        src,
        vp,
      );
      expect(center, isNotNull);
      expect(center!.dx, closeTo(0.5, 0.001));
      expect(center.dy, closeTo(0.5, 0.001));

      // Click on top letterbox black area -> null (must not click remote top edge)
      final onBlack = RemoteFitMath.toNormalized(Offset(500, 10), src, vp);
      expect(onBlack, isNull);

      final nearBottomRight = RemoteFitMath.toNormalized(
        Offset(r.right - 0.001, r.bottom - 0.001),
        src,
        vp,
      );
      expect(nearBottomRight, isNotNull);
      expect(nearBottomRight!.dx, greaterThan(0.999));
      expect(nearBottomRight.dy, greaterThan(0.999));
    });
  });
}

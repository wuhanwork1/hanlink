import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hanlink/pages/remote_session_page.dart';
import 'package:hanlink/stream/protocol.dart';
import 'package:hanlink/stream/target_parser.dart';

void main() {
  group('parseStreamTarget', () {
    test('default port and custom port parsing', () {
      final a = parseStreamTarget('100.100.106.67');
      expect(a.host, '100.100.106.67');
      expect(a.port, HlStreamProtocol.defaultPort);

      final b = parseStreamTarget('100.100.106.67:46001');
      expect(b.host, '100.100.106.67');
      expect(b.port, 46001);

      final c = parseStreamTarget('  [fd7a::1234]:45999 ');
      expect(c.host, 'fd7a::1234');
      expect(c.port, 45999);
    });

    test('invalid ports and empty host throw FormatException', () {
      expect(() => parseStreamTarget(''), throwsFormatException);
      expect(() => parseStreamTarget('100.1.1.1:99999'), throwsFormatException);
      expect(() => parseStreamTarget(':45900'), throwsFormatException);
    });
  });

  group('RemoteSessionPage embedded UI', () {
    for (final size in <Size>[const Size(1440, 900), const Size(360, 740)]) {
      testWidgets(
          'renders fit mode and switches zoom/quality without overflow at $size',
          (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          const MaterialApp(
            home: RemoteSessionPage(
              host: '100.64.1.20',
              port: 45900,
              pin: '123456',
              title: '测试电脑',
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('测试电脑'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 切换缩放模式到「拉伸铺满」
        await tester.tap(find.byIcon(Icons.fit_screen_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.text('拉伸铺满').last);
        await tester.pumpAndSettle();
        expect(find.textContaining('拉伸铺满'), findsWidgets);
        expect(tester.takeException(), isNull);

        // 切换画质到「高清」
        await tester.tap(find.byIcon(Icons.high_quality_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.text('高清（清晰文字优先）'));
        await tester.pumpAndSettle();
        expect(find.textContaining('高清'), findsWidgets);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      });
    }
  });
}

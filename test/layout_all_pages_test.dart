import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hanlink/app.dart';
import 'package:hanlink/state/app_state.dart';
import 'package:hanlink/state/app_scope.dart';
import 'package:hanlink/widgets/device_dialogs.dart';

Future<AppState> _pumpHanLink(WidgetTester tester, Size size, String section,
    {String themeMode = 'light'}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(const HanLinkApp());
  await tester.pumpAndSettle();

  final scope = tester.widget<AppScope>(find.byType(AppScope));
  final state = scope.notifier!;
  state.store.updateSettings(themeMode: themeMode);
  state.selectSection(section);
  await tester.pumpAndSettle();
  return state;
}

void expectNoOverflow(WidgetTester tester, String reason) {
  final e = tester.takeException();
  if (e != null) {
    if (e is FlutterError) {
      for (final d in e.diagnostics) {
        // ignore: avoid_print
        print('DIAG> ${d.toString()}');
      }
    }
    fail('$reason -> $e');
  }
}

void main() {
  final sections = <String>[
    'devices',
    'assist',
    'favorites',
    'history',
    'tools',
    'settings'
  ];

  group('全页面布局无溢出检查（RenderFlex Overflow 直接报错）', () {
    testWidgets('桌面 1440x900 全部六个页面均正常渲染无溢出', (tester) async {
      for (final s in sections) {
        await _pumpHanLink(tester, const Size(1440, 900), s);
        expectNoOverflow(tester, '页面 $s 在 1440x900 下抛出异常');
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
    });

    testWidgets('小窗口桌面 1024x680 全部页面无溢出', (tester) async {
      for (final s in sections) {
        await _pumpHanLink(tester, const Size(1024, 680), s);
        expectNoOverflow(tester, '页面 $s 在 1024x680 下抛出异常');
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
    });

    testWidgets('手机竖屏 412x915 全部页面无溢出', (tester) async {
      for (final s in sections) {
        await _pumpHanLink(tester, const Size(412, 915), s);
        expectNoOverflow(tester, '手机页面 $s 在 412x915 下抛出异常');
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
    });

    testWidgets('窄屏手机 360x740 与深色模式无溢出', (tester) async {
      for (final s in sections) {
        await _pumpHanLink(tester, const Size(360, 740), s, themeMode: 'dark');
        expectNoOverflow(tester, '深色手机页面 $s 在 360x740 下抛出异常');
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
    });

    testWidgets('桌面深色模式 1440x900 我的设备与远程协助无溢出', (tester) async {
      for (final s in <String>['devices', 'assist']) {
        await _pumpHanLink(tester, const Size(1440, 900), s, themeMode: 'dark');
        expectNoOverflow(tester, 'layout check');
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
    });

    testWidgets('添加设备弹窗与设备详情弹窗在桌面和手机尺寸下无溢出', (tester) async {
      for (final size in <Size>[const Size(1440, 900), const Size(412, 915)]) {
        final state = await _pumpHanLink(tester, size, 'devices');

        // 打开添加设备弹窗
        if (size.width > 860) {
          await tester.tap(find.text('添加设备').first);
        } else {
          // 手机上点右上角添加图标
          await tester.tap(find.byIcon(Icons.add_circle_outline).first);
        }
        await tester.pumpAndSettle();
        expect(find.text('添加设备'), findsWidgets);
        expectNoOverflow(tester, '添加设备弹窗在 $size 溢出');

        // 关闭弹窗
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();

        // 打开第一张卡片的详情弹窗
        final firstItem = state.allDevices.first;
        final ctx = tester.element(find.byType(Scaffold).first);
        showDeviceDetailDialog(ctx, firstItem); // ignore: unawaited_futures
        await tester.pumpAndSettle();
        expect(find.text('进入桌面'), findsWidgets);
        expectNoOverflow(tester, '详情弹窗在 $size 溢出');

        await tester.tap(find.text('保存修改'));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
    });

    testWidgets('点击卡片连接按钮触发连接流程并写入历史', (tester) async {
      final state =
          await _pumpHanLink(tester, const Size(1440, 900), 'devices');
      final before = state.connectionLogs.length;

      // 点击第一个在线卡片上的「连接」
      final connectFinder = find.text('连接');
      expect(connectFinder, findsWidgets);
      await tester.tap(connectFinder.first);
      await tester.pumpAndSettle();

      expect(state.connectionLogs.length, greaterThan(before));
      expect(state.connectionLogs.first.success, isTrue);
      expectNoOverflow(tester, 'layout check');

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hanlink/app.dart';
import 'package:hanlink/services/device_store.dart';

void main() {
  testWidgets('桌面布局：渲染我的设备与切换远程协助页', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const HanLinkApp());
    await tester.pumpAndSettle();

    expect(find.text('HanLink'), findsWidgets);
    expect(find.text('家里台式机'), findsWidgets);
    expect(find.text('公司 MacBook'), findsWidgets);
    expect(find.text('内网已连接'), findsWidgets);

    // 切换左侧导航到「远程协助」
    await tester.tap(find.text('远程协助').first);
    await tester.pumpAndSettle();

    expect(find.text('连接伙伴设备'), findsOneWidget);
    expect(find.text('本机被控信息'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('移动布局：展示底部导航与「进入桌面」按钮', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const HanLinkApp());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('进入桌面'), findsWidgets);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  test('配置导出导入往返一致', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final store = DeviceStore();
    await store.load();
    await store.updateSettings(themeMode: 'dark', autoRefreshSeconds: 30);
    final exported = store.exportJson();

    final store2 = DeviceStore();
    await store2.load();
    final n = await store2.importJson(exported);
    expect(n, 0);
    expect(store2.themeMode, 'dark');
    expect(store2.autoRefreshSeconds, 30);
  });
}

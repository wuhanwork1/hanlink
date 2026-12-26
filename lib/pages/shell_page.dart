import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../state/app_scope.dart';
import '../widgets/side_nav_bar.dart';
import '../widgets/window_title_bar.dart';
import 'assist_page.dart';
import 'devices_page.dart';
import 'history_page.dart';
import 'settings_page.dart';
import 'tools_page.dart';

/// 主外壳：宽屏使用 UU 远程 PC 端「顶部窗口栏 + 左侧导航栏 + 右侧内容区」布局；
/// 窄屏（手机或窄窗口）使用底部导航栏布局。
class ShellPage extends StatefulWidget {
  const ShellPage({super.key});

  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> {
  late final TextEditingController _searchCtrl;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  static const List<String> _mobileSections = <String>[
    'devices',
    'assist',
    'tools',
    'settings'
  ];

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final p = AppPalette.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final mobile = constraints.maxWidth < 860;

        if (!mobile) {
          return Scaffold(
            backgroundColor: p.bg,
            body: Column(
              children: <Widget>[
                WindowTitleBar(searchController: _searchCtrl),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const SideNavBar(),
                      Expanded(child: _buildSection(appState.currentSection)),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        final section = appState.currentSection;
        final isExtra = !_mobileSections.contains(section);
        final selectedIdx = _mobileSections.contains(section)
            ? _mobileSections.indexOf(section)
            : 0;

        return Scaffold(
          backgroundColor: p.bg,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: <Widget>[
                if (isExtra)
                  Container(
                    height: 48,
                    decoration: BoxDecoration(
                        color: p.surface,
                        border: Border(bottom: BorderSide(color: p.border))),
                    child: Row(
                      children: <Widget>[
                        IconButton(
                          onPressed: () => appState.selectSection('devices'),
                          icon: Icon(Icons.arrow_back,
                              size: 20, color: p.textMain),
                        ),
                        Expanded(
                          child: Text(
                            section == 'favorites'
                                ? '收藏设备'
                                : (section == 'history' ? '连接记录' : '返回'),
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: p.textMain),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(child: _buildSection(section)),
              ],
            ),
          ),
          bottomNavigationBar: NavigationBar(
            backgroundColor: p.surface,
            indicatorColor: p.primarySoft,
            height: 62,
            elevation: 0,
            selectedIndex: selectedIdx,
            onDestinationSelected: (i) =>
                appState.selectSection(_mobileSections[i]),
            destinations: <NavigationDestination>[
              NavigationDestination(
                icon: Icon(Icons.devices_outlined, color: p.textSub),
                selectedIcon: Icon(Icons.devices, color: p.primary),
                label: '设备',
              ),
              NavigationDestination(
                icon: Icon(Icons.screen_share_outlined, color: p.textSub),
                selectedIcon: Icon(Icons.screen_share, color: p.primary),
                label: '远程协助',
              ),
              NavigationDestination(
                icon: Icon(Icons.handyman_outlined, color: p.textSub),
                selectedIcon: Icon(Icons.handyman_rounded, color: p.primary),
                label: '工具箱',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_outlined, color: p.textSub),
                selectedIcon: Icon(Icons.settings_rounded, color: p.primary),
                label: '我的',
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSection(String section) {
    switch (section) {
      case 'assist':
        return const AssistPage();
      case 'favorites':
        return const DevicesPage(favoritesOnly: true);
      case 'history':
        return const HistoryPage();
      case 'tools':
        return const ToolsPage();
      case 'settings':
        return const SettingsPage();
      case 'devices':
      default:
        return const DevicesPage();
    }
  }
}

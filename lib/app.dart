import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/theme.dart';
import 'pages/shell_page.dart';
import 'state/app_scope.dart';
import 'state/app_state.dart';

class HanLinkApp extends StatefulWidget {
  final AppState? state;

  const HanLinkApp({super.key, this.state});

  @override
  State<HanLinkApp> createState() => _HanLinkAppState();
}

class _HanLinkAppState extends State<HanLinkApp> {
  late final AppState appState;
  late final bool _ownsState;

  @override
  void initState() {
    super.initState();
    _ownsState = widget.state == null;
    appState = widget.state ?? AppState();
    appState.init();
  }

  @override
  void dispose() {
    if (_ownsState) appState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: appState,
      child: AnimatedBuilder(
        animation: appState,
        builder: (context, _) {
          return MaterialApp(
            title: 'HanLink',
            debugShowCheckedModeBanner: false,
            theme: buildHanLinkLightTheme(),
            darkTheme: buildHanLinkDarkTheme(),
            themeMode: appState.themeMode,
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const <Locale>[
              Locale('zh', 'CN'),
              Locale('en', 'US'),
            ],
            home: const ShellPage(),
          );
        },
      ),
    );
  }
}

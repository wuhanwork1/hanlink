import 'package:flutter/widgets.dart';

import 'app.dart';
import 'core/hanlink_window.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await HanLinkWindow.initIfNeeded();
  runApp(const HanLinkApp());
}

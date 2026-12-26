import 'package:flutter/services.dart';

/// 将 Flutter 逻辑键盘键映射为自研协议的按键名（原生端负责转换为系统键码）。
class StreamKeyMapper {
  static String? toWireKey(LogicalKeyboardKey key) {
    final special = _specialMap[key.keyId];
    if (special != null) return special;
    final label = key.keyLabel;
    if (label.length == 1) return label;
    return null;
  }

  static final Map<int, String> _specialMap = <int, String>{
    LogicalKeyboardKey.enter.keyId: 'Enter',
    LogicalKeyboardKey.numpadEnter.keyId: 'Enter',
    LogicalKeyboardKey.backspace.keyId: 'Backspace',
    LogicalKeyboardKey.tab.keyId: 'Tab',
    LogicalKeyboardKey.escape.keyId: 'Escape',
    LogicalKeyboardKey.space.keyId: 'Space',
    LogicalKeyboardKey.arrowUp.keyId: 'ArrowUp',
    LogicalKeyboardKey.arrowDown.keyId: 'ArrowDown',
    LogicalKeyboardKey.arrowLeft.keyId: 'ArrowLeft',
    LogicalKeyboardKey.arrowRight.keyId: 'ArrowRight',
    LogicalKeyboardKey.delete.keyId: 'Delete',
    LogicalKeyboardKey.home.keyId: 'Home',
    LogicalKeyboardKey.end.keyId: 'End',
    LogicalKeyboardKey.pageUp.keyId: 'PageUp',
    LogicalKeyboardKey.pageDown.keyId: 'PageDown',
    LogicalKeyboardKey.f1.keyId: 'F1',
    LogicalKeyboardKey.f2.keyId: 'F2',
    LogicalKeyboardKey.f3.keyId: 'F3',
    LogicalKeyboardKey.f4.keyId: 'F4',
    LogicalKeyboardKey.f5.keyId: 'F5',
    LogicalKeyboardKey.f6.keyId: 'F6',
    LogicalKeyboardKey.f7.keyId: 'F7',
    LogicalKeyboardKey.f8.keyId: 'F8',
    LogicalKeyboardKey.f9.keyId: 'F9',
    LogicalKeyboardKey.f10.keyId: 'F10',
    LogicalKeyboardKey.f11.keyId: 'F11',
    LogicalKeyboardKey.f12.keyId: 'F12',
    LogicalKeyboardKey.controlLeft.keyId: 'Control',
    LogicalKeyboardKey.controlRight.keyId: 'Control',
    LogicalKeyboardKey.shiftLeft.keyId: 'Shift',
    LogicalKeyboardKey.shiftRight.keyId: 'Shift',
    LogicalKeyboardKey.altLeft.keyId: 'Alt',
    LogicalKeyboardKey.altRight.keyId: 'Alt',
    LogicalKeyboardKey.metaLeft.keyId: 'Meta',
    LogicalKeyboardKey.metaRight.keyId: 'Meta',
  };
}

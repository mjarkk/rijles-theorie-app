import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';

/// Tells Android which theme was chosen in the app. The launch screen is drawn
/// before Dart runs, so without this it follows the phone and flashes.
abstract final class LaunchTheme {
  static String? _sent;

  static Future<void> sync(AppState state) async {
    final mode = state.progress.themeMode;
    if (kIsWeb || !Platform.isAndroid || mode == _sent) return;
    _sent = mode;
    await const MethodChannel('rijles/systeem').invokeMethod<void>('setTheme', mode);
  }
}

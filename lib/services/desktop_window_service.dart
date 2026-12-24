import 'dart:io';

import 'package:flutter/services.dart';

/// Synchronizes Windows 11 DWM titlebar colors, border color, and rounded
/// chrome with the active Flutter theme without adding extra native plugins.
class DesktopWindowService {
  static const MethodChannel _channel =
      MethodChannel('com.example.notas/desktop_window');

  static String? _lastSignature;

  static Future<void> syncTheme({
    required bool isDark,
    required Color captionColor,
    required Color textColor,
    required Color borderColor,
    int backdropType = 3, // DWMSBT_TRANSIENTWINDOW
  }) async {
    if (!Platform.isWindows ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    final captionArgb = captionColor.toARGB32();
    final textArgb = textColor.toARGB32();
    final borderArgb = borderColor.toARGB32();
    final sig = '$isDark|$captionArgb|$textArgb|$borderArgb|$backdropType';
    if (_lastSignature == sig) return;
    _lastSignature = sig;

    try {
      await _channel.invokeMethod<bool>('setWindowTheme', <String, Object>{
        'isDark': isDark,
        'captionColor': captionArgb,
        'textColor': textArgb,
        'borderColor': borderArgb,
        'backdropType': backdropType,
      });
    } on MissingPluginException {
      // Ignored on older builds or unsupported hosts.
    } catch (_) {
      // Never block rendering if DWM rejects an attribute.
    }
  }
}

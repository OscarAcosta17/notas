import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Synchronizes Windows 11 DWM titlebar colors, border color, rounded chrome,
/// and live window/taskbar icon with the active Flutter theme without adding
/// extra native plugins.
class DesktopWindowService {
  static const MethodChannel _channel =
      MethodChannel('com.example.notas/desktop_window');

  static const Set<String> _validIconKeys = {
    'classic',
    'icon2',
    'icon3',
    'icon4',
    'icon5',
    'icon6',
  };

  static String? _lastSignature;
  static String? _lastIconKey;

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

  /// Extracts the selected `.ico` asset and updates the live Win32 window,
  /// taskbar, and optionally existing Windows shortcuts (`.lnk`).
  static Future<bool> setAppIcon(
    String iconKey, {
    bool force = false,
    bool updateShortcuts = false,
  }) async {
    if (!Platform.isWindows ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return false;
    }

    final resolvedKey = _validIconKeys.contains(iconKey) ? iconKey : 'icon6';
    if (!force && _lastIconKey == resolvedKey) return true;

    try {
      final assetBytes = await rootBundle.load('assets/win_icons/$resolvedKey.ico');
      final supportDir = await getApplicationSupportDirectory();
      final iconsDir = Directory(p.join(supportDir.path, 'icons'));
      if (!await iconsDir.exists()) {
        await iconsDir.create(recursive: true);
      }
      final icoFile = File(p.join(iconsDir.path, '$resolvedKey.ico'));
      final rawBytes = assetBytes.buffer.asUint8List(
        assetBytes.offsetInBytes,
        assetBytes.lengthInBytes,
      );
      await icoFile.writeAsBytes(rawBytes, flush: true);

      final ok = await _channel.invokeMethod<bool>(
        'setWindowIcon',
        <String, Object>{
          'path': icoFile.path,
          'updateShortcuts': updateShortcuts,
        },
      );
      if (ok == true) {
        _lastIconKey = resolvedKey;
      }
      return ok == true;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Launches a Windows process completely detached from the Flutter process
  /// with `SW_HIDE` via Win32 `ShellExecuteExW`, avoiding the console-abort
  /// issue of Dart's `ProcessStartMode.detached` with PowerShell.
  static Future<bool> launchDetachedHiddenProcess({
    required String executable,
    required String arguments,
    String? workingDirectory,
  }) async {
    if (!Platform.isWindows ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return false;
    }

    try {
      final ok = await _channel.invokeMethod<bool>(
        'launchDetachedProcess',
        <String, Object>{
          'executable': executable,
          'arguments': arguments,
          if (workingDirectory != null && workingDirectory.isNotEmpty)
            'workingDirectory': workingDirectory,
        },
      );
      return ok == true;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }
}

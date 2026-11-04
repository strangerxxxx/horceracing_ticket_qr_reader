import 'dart:io';

import 'package:flutter/foundation.dart';

/// 端末ごとの入力手段。カメラの有無でホームの導線を変える。
class DeviceCapabilities {
  static bool? debugHasCamera;
  static bool? debugUsesFilePickerForImages;
  static bool? debugCanOpenAppSettings;
  static bool? debugCanAnalyzeWithMobileScanner;

  static void resetDebug() {
    debugHasCamera = null;
    debugUsesFilePickerForImages = null;
    debugCanOpenAppSettings = null;
    debugCanAnalyzeWithMobileScanner = null;
  }

  /// ライブカメラでQRを読めるか。
  static bool get hasCamera {
    if (debugHasCamera != null) return debugHasCamera!;
    if (kIsWeb) return true;
    return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  }

  /// 画像選択に file_selector を使うか。
  static bool get usesFilePickerForImages {
    if (debugUsesFilePickerForImages != null) {
      return debugUsesFilePickerForImages!;
    }
    if (kIsWeb) return false;
    return Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  }

  static bool get canOpenAppSettings {
    if (debugCanOpenAppSettings != null) return debugCanOpenAppSettings!;
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS;
  }

  /// mobile_scanner の analyzeImage が使えるか。
  static bool get canAnalyzeWithMobileScanner {
    if (debugCanAnalyzeWithMobileScanner != null) {
      return debugCanAnalyzeWithMobileScanner!;
    }
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  }
}

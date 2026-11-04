import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horceracing_ticket_qr_reader/device_capabilities.dart';

void main() {
  tearDown(DeviceCapabilities.resetDebug);

  test('debug overrides replace platform defaults', () {
    DeviceCapabilities.debugHasCamera = false;
    DeviceCapabilities.debugUsesFilePickerForImages = true;
    DeviceCapabilities.debugCanOpenAppSettings = false;
    DeviceCapabilities.debugCanAnalyzeWithMobileScanner = false;

    expect(DeviceCapabilities.hasCamera, isFalse);
    expect(DeviceCapabilities.usesFilePickerForImages, isTrue);
    expect(DeviceCapabilities.canOpenAppSettings, isFalse);
    expect(DeviceCapabilities.canAnalyzeWithMobileScanner, isFalse);
  });

  test('Windows and Linux hide live camera and use a file picker', () {
    if (!(Platform.isWindows || Platform.isLinux)) {
      return;
    }

    expect(DeviceCapabilities.hasCamera, isFalse);
    expect(DeviceCapabilities.usesFilePickerForImages, isTrue);
    expect(DeviceCapabilities.canOpenAppSettings, isFalse);
    expect(DeviceCapabilities.canAnalyzeWithMobileScanner, isFalse);
  });
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horceracing_ticket_qr_reader/a11y_widgets.dart';
import 'package:horceracing_ticket_qr_reader/device_capabilities.dart';
import 'package:horceracing_ticket_qr_reader/main.dart';

void main() {
  setUp(() {
    DeviceCapabilities.debugHasCamera = true;
    DeviceCapabilities.debugUsesFilePickerForImages = false;
    DeviceCapabilities.debugCanOpenAppSettings = true;
  });

  tearDown(DeviceCapabilities.resetDebug);

  testWidgets('home screen shows scan prompt', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('馬券QRリーダー'), findsOneWidget);
    expect(find.text('QRコード読み取り'), findsOneWidget);
    expect(find.text('画像から読み取り'), findsOneWidget);
    expect(find.text('文字列を貼り付け'), findsOneWidget);
    expect(
      find.textContaining('馬券のQRコードは2枚あります'),
      findsOneWidget,
    );
  });

  testWidgets('home scan buttons use the same elevated style', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    expect(find.byType(ElevatedButton), findsNWidgets(3));
    expect(find.byIcon(Icons.content_paste), findsOneWidget);
    expect(find.text('文字列を貼り付け'), findsOneWidget);
  });

  testWidgets('home action buttons wrap instead of overflowing', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MyApp());
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('QRコード読み取り'), findsOneWidget);
    expect(find.text('画像から読み取り'), findsOneWidget);
    expect(find.text('文字列を貼り付け'), findsOneWidget);
  });

  testWidgets('desktop home hides the camera button', (
    WidgetTester tester,
  ) async {
    DeviceCapabilities.debugHasCamera = false;
    DeviceCapabilities.debugUsesFilePickerForImages = true;
    DeviceCapabilities.debugCanOpenAppSettings = false;

    await tester.pumpWidget(const MyApp());

    expect(find.text('QRコード読み取り'), findsNothing);
    expect(find.text('カメラで読み取る'), findsNothing);
    expect(find.text('画像から読み取り'), findsOneWidget);
    expect(find.text('文字列を貼り付け'), findsOneWidget);
    expect(find.text('文字列を貼り付けて解析'), findsOneWidget);
    expect(find.byType(ElevatedButton), findsNWidgets(2));
  });

  testWidgets('A11yLabeledRow exposes combined semantics label', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: A11yLabeledRow(label: '式別', value: '単勝'),
        ),
      ),
    );

    expect(
      tester.getSemantics(find.byType(A11yLabeledRow)),
      matchesSemantics(label: '式別、単勝'),
    );
  });

  testWidgets('A11yLabeledRow uses semanticValue for widget rows', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: A11yLabeledRow(
            label: '馬番',
            semanticValue: '馬番1、馬番2',
            valueWidget: Text('1-2'),
          ),
        ),
      ),
    );

    expect(
      tester.getSemantics(find.byType(A11yLabeledRow)),
      matchesSemantics(label: '馬番、馬番1、馬番2'),
    );
  });
}

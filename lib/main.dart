import 'package:app_settings/app_settings.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'a11y_widgets.dart';
import 'app_theme.dart';
import 'device_capabilities.dart';
import 'history_page.dart';
import 'image_ticket_reader.dart';
import 'paste_ticket_page.dart';
import 'qr_scanner_page.dart';
import 'scan_history_entry.dart';
import 'scan_history_service.dart';
import 'ticket_result_view.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '馬券QRリーダー',
      home: const MyHomePage(),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('ja', 'JP')],
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key});
  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  Map<String, dynamic>? parsedResult;
  String? _currentHistoryId;
  bool _readingImages = false;

  Future<void> _handleParsedTicket(Map<String, dynamic> result) async {
    if (result.containsKey('エラー')) {
      setState(() {
        parsedResult = result;
        _currentHistoryId = null;
      });
      return;
    }

    final id = await ScanHistoryService.add(result);
    if (!mounted) return;
    setState(() {
      parsedResult = result;
      _currentHistoryId = id;
    });
  }

  Future<void> _openPasteTicket() async {
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => const PasteTicketPage()),
    );
    if (!mounted || result == null) return;
    await _handleParsedTicket(result);
  }

  Future<void> _openQRScanner() async {
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => QRScannerPage(
          onTicketParsed: (data) async {
            await _handleParsedTicket(data);
          },
        ),
      ),
    );

    if (!mounted) return;

    if (result != null) {
      await _handleParsedTicket(result);
    }
  }

  Future<void> _pickFromImages({required bool multiple}) async {
    if (_readingImages) return;
    setState(() => _readingImages = true);

    try {
      final picked = await ImageTicketReader.pickImages(multiple: multiple);
      if (!mounted) return;

      if (picked == null) {
        await _showPhotoPermissionDeniedDialog();
        return;
      }
      if (picked.isEmpty) return;

      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => const PopScope(
          canPop: false,
          child: Center(
            child: Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: A11yLoadingIndicator(message: '画像を解析しています…'),
              ),
            ),
          ),
        ),
      );

      final outcome = await ImageTicketReader.parseImages(picked);
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();

      if (outcome.ticket != null) {
        await _handleParsedTicket(outcome.ticket!);
        return;
      }

      if (outcome.message != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(outcome.message!)),
        );
      }
    } catch (_) {
      if (mounted && Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('画像の解析に失敗しました')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _readingImages = false);
      }
    }
  }

  Future<void> _showPhotoPermissionDeniedDialog() async {
    final open = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('写真へのアクセス'),
        content: const Text(
          '画像から読み取るには、設定で写真へのアクセスを許可してください。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('閉じる'),
          ),
          if (DeviceCapabilities.canOpenAppSettings)
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('設定を開く'),
            ),
        ],
      ),
    );
    if (open == true && DeviceCapabilities.canOpenAppSettings) {
      await AppSettings.openAppSettings();
    }
  }

  void _openHistory() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const HistoryPage()),
    );
    if (!mounted) return;
    await _syncHomeWithHistory();
  }

  /// 履歴での削除・払戻更新をホーム表示へ反映する
  Future<void> _syncHomeWithHistory() async {
    final id = _currentHistoryId;
    if (id == null) return;

    try {
      final entries = await ScanHistoryService.load();
      ScanHistoryEntry? found;
      for (final entry in entries) {
        if (entry.id == id) {
          found = entry;
          break;
        }
      }
      if (!mounted) return;
      final matched = found;
      if (matched == null) {
        setState(() {
          parsedResult = null;
          _currentHistoryId = null;
        });
      } else {
        setState(() {
          parsedResult = Map<String, dynamic>.from(matched.data);
        });
      }
    } catch (_) {
      // 同期失敗時はホームの表示を維持
    }
  }

  Future<void> _showAbout() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;

    final versionLabel = info.buildNumber.isEmpty
        ? info.version
        : '${info.version} (${info.buildNumber})';

    showAboutDialog(
      context: context,
      applicationName: '馬券QRリーダー',
      applicationVersion: versionLabel,
      applicationLegalese: 'MIT License',
      children: const [
        SizedBox(height: 16),
        Text(
          '本アプリは非公式です。JRA・地方競馬・netkeiba 等との提携はありません。',
        ),
        SizedBox(height: 12),
        Text(
          '馬券QRの仕様は公開されていないため、読み取り結果が常に正しいとは限りません。',
        ),
        SizedBox(height: 12),
        Text(
          'レース結果・払戻の照合は、まず netkeiba DB の公開ページを参照し、'
          '当日などで結果が無い場合は race.netkeiba / nar.netkeiba の結果ページを参照します。'
          '中央競馬でそれでも結果が無い場合は JRA 公式（jra.go.jp）のレース結果を参照します。'
          '地方競馬の開催日特定には keiba.go.jp の月次データを利用します。'
          'サイトの仕様変更により表示や的中判定が崩れることがあります。',
        ),
        SizedBox(height: 12),
        Text(
          '払戻や的中の最終確認は、必ず公式の窓口・サイトで行ってください。',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('馬券QRリーダー'),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: 'このアプリについて',
            onPressed: _showAbout,
          ),
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: '履歴',
            onPressed: _openHistory,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (DeviceCapabilities.hasCamera)
                  _HomeActionButton(
                    icon: Icons.qr_code_scanner,
                    label: 'QRコード読み取り',
                    hint:
                        'カメラで馬券のQRコード2枚を読み取ります。画面内で続けて読むに切り替えられます',
                    onPressed: _openQRScanner,
                  ),
                _HomeActionButton(
                  icon: Icons.photo_library_outlined,
                  label: '画像から読み取り',
                  hint: DeviceCapabilities.usesFilePickerForImages
                      ? '画像ファイルを選んで馬券のQRコードを読み取ります。長押しで複数選択できます'
                      : 'タップで1枚、長押しで複数の画像を選べます',
                  onPressed: _readingImages
                      ? null
                      : () => _pickFromImages(multiple: false),
                  onLongPress: _readingImages
                      ? null
                      : () => _pickFromImages(multiple: true),
                ),
                _HomeActionButton(
                  icon: Icons.content_paste,
                  label: '文字列を貼り付け',
                  hint: 'QRの生データを貼り付けて馬券内容を解析します',
                  onPressed: _openPasteTicket,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                child: parsedResult != null
                    ? TicketResultView(
                        data: parsedResult!,
                        historyEntryId: _currentHistoryId,
                        onDataUpdated: (updated) {
                          setState(() => parsedResult = updated);
                        },
                        onRescan: DeviceCapabilities.hasCamera
                            ? _openQRScanner
                            : () => _pickFromImages(multiple: false),
                      )
                    : _HomeEmptyState(
                        onScan: DeviceCapabilities.hasCamera
                            ? _openQRScanner
                            : null,
                        onPickImage: () => _pickFromImages(multiple: false),
                        onPickImagesMulti: () =>
                            _pickFromImages(multiple: true),
                        onPaste: _openPasteTicket,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String hint;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;

  const _HomeActionButton({
    required this.icon,
    required this.label,
    required this.hint,
    required this.onPressed,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      hint: hint,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        onLongPress: onLongPress,
        icon: Icon(icon),
        label: Text(label),
      ),
    );
  }
}

class _HomeEmptyState extends StatelessWidget {
  final VoidCallback? onScan;
  final VoidCallback onPickImage;
  final VoidCallback onPickImagesMulti;
  final VoidCallback onPaste;

  const _HomeEmptyState({
    required this.onScan,
    required this.onPickImage,
    required this.onPickImagesMulti,
    required this.onPaste,
  });

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final guide = onScan == null
        ? '馬券のQRコードは2枚あります。2枚が写った画像を選ぶか、'
            'QRの生データを貼り付けて解析してください。'
            '長押しで複数画像も選べます。'
        : '馬券のQRコードは2枚あります。両方をカメラでかざすか、'
            '2枚が写った画像を選んでください。長押しで複数画像も選べます。'
            'クリップボードから文字列を貼り付けて解析することもできます。';
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            A11yStatusMessage(
              guide,
              style: TextStyle(color: muted, height: 1.5),
              liveRegion: true,
            ),
            const SizedBox(height: 16),
            if (onScan != null)
              Semantics(
                button: true,
                label: 'カメラで読み取る',
                hint: '馬券のQRコード2枚をカメラで読み取ります',
                child: TextButton(
                  onPressed: onScan,
                  child: const Text('カメラで読み取る'),
                ),
              ),
            Semantics(
              button: true,
              label: '画像から読み取る',
              hint: DeviceCapabilities.usesFilePickerForImages
                  ? '画像ファイルを選びます。長押しで複数選択できます'
                  : 'タップで1枚、長押しで複数の画像を選びます',
              child: TextButton(
                onPressed: onPickImage,
                onLongPress: onPickImagesMulti,
                child: const Text('画像から読み取る'),
              ),
            ),
            Semantics(
              button: true,
              label: '文字列を貼り付けて解析',
              hint: 'QRの生データを貼り付けて馬券内容を解析します',
              child: TextButton(
                onPressed: onPaste,
                child: const Text('文字列を貼り付けて解析'),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              '非公式アプリです。データ出典などの注意は右上の「このアプリについて」から確認できます。',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 12, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:convert';

import 'package:charset/charset.dart';

/// netkeiba HTML の文字コード判定・デコード。
///
/// 現行ページは UTF-8、古いキャッシュや一部ページは EUC-JP。
class NetkeibaHtml {
  /// UTF-8 として解釈できるなら UTF-8、そうでなければ EUC-JP。
  static String decode(List<int> bodyBytes) {
    try {
      final utf8Text = utf8.decode(bodyBytes);
      if (_looksLikeJapaneseHtml(utf8Text)) return utf8Text;
    } on FormatException {
      // EUC-JP へフォールバック
    }
    return const EucJPCodec(true).decode(bodyBytes);
  }

  static bool _looksLikeJapaneseHtml(String text) {
    return text.contains('回') ||
        text.contains('日目') ||
        text.contains('レース') ||
        text.contains('払戻') ||
        text.contains('単勝') ||
        text.contains('競馬') ||
        text.contains('オッズ');
  }
}

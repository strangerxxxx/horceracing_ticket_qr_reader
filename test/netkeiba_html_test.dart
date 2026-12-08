import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:horceracing_ticket_qr_reader/netkeiba_html.dart';

void main() {
  test('decode prefers valid UTF-8 Japanese HTML', () {
    final bytes = utf8.encode(
      '<p class="smalltxt">2017年10月18日 6回浦和3日目</p>',
    );
    expect(
      NetkeibaHtml.decode(bytes),
      contains('6回浦和3日目'),
    );
  });

  test('decode falls back to EUC-JP for legacy pages', () {
    // "20回" "5日目" in EUC-JP around ASCII markers
    final bytes = <int>[
      ...'20'.codeUnits,
      0xB2, 0xF3, // 回
      ...'5'.codeUnits,
      0xC6, 0xFC, 0xCC, 0xDC, // 日目
    ];
    final text = NetkeibaHtml.decode(bytes);
    expect(text.contains('回'), isTrue);
    expect(text.contains('日目'), isTrue);
  });
}

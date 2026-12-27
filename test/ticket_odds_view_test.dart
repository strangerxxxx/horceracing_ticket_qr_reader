import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horceracing_ticket_qr_reader/http_fetch.dart';
import 'package:horceracing_ticket_qr_reader/race_odds_fetcher.dart';
import 'package:horceracing_ticket_qr_reader/race_result_cache.dart';
import 'package:horceracing_ticket_qr_reader/ticket_result_view.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory cacheDir;

  const unfinishedRaceHtml = '''
<html><body>
<div class="data_intro">
<dl class="racedata fc"><dd><h1>有馬記念</h1></dd></dl>
<p class="smalltxt">2026年12月27日 5回中山8日目</p>
<p>発走 : 15:40</p>
</div>
<table class="race_table_01 nk_tb_common">
<tr><th>着</th><th>枠</th><th>馬番</th><th>馬名</th></tr>
<tr>
<td class="txt_r"></td>
<td class="w1ml"><span>1</span></td>
<td class="txt_r">1</td>
<td class="txt_l"><a href="/horse/2022100001/">テストホース</a></td>
</tr>
</table>
</body></html>
''';

  setUp(() async {
    cacheDir = await Directory.systemTemp.createTemp('ticket_odds_view_');
    RaceResultCache.debugDirectory = cacheDir;
    RaceOddsFetcher.debugClearCache();
  });

  tearDown(() async {
    HttpFetch.debugGet = null;
    HttpFetch.debugPost = null;
    RaceResultCache.debugDirectory = null;
    RaceOddsFetcher.debugClearCache();
    if (await cacheDir.exists()) {
      await cacheDir.delete(recursive: true);
    }
  });

  Future<void> mockNetwork() async {
    final winPlace =
        File('test/fixtures/jra_odds_win_place.json').readAsStringSync();
    final umaren = File('test/fixtures/jra_odds_umaren.json').readAsStringSync();

    HttpFetch.debugGet = (uri, {headers}) async {
      final url = uri.toString();
      if (url.contains('api_get_jra_odds.html') && url.contains('type=1')) {
        return http.Response.bytes(utf8.encode(winPlace), 200);
      }
      if (url.contains('api_get_jra_odds.html') && url.contains('type=4')) {
        return http.Response.bytes(utf8.encode(umaren), 200);
      }
      return http.Response.bytes(
        utf8.encode(unfinishedRaceHtml),
        200,
        headers: {'content-type': 'text/html; charset=utf-8'},
      );
    };
    HttpFetch.debugPost = (uri, {headers, body}) async {
      return http.Response('', 200);
    };
  }

  Future<void> pumpUntilOdds(WidgetTester tester) async {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }

  testWidgets('unconfirmed win ticket shows current odds', (tester) async {
    await mockNetwork();

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TicketResultView(
              data: {
                '開催場': '中山',
                '年': 2026,
                '回': 5,
                '日': 8,
                'レース': 11,
                'URL': 'https://db.netkeiba.com/race/202606050811',
                '券種': '通常',
                '購入内容': [
                  {
                    '式別': '単勝',
                    '馬番': [1],
                    '購入金額': 100,
                  },
                ],
              },
            ),
          ),
        ),
      ),
    );
    await pumpUntilOdds(tester);

    expect(find.text('現在オッズ'), findsOneWidget);
    expect(find.text('4.3倍'), findsOneWidget);
  });

  testWidgets('confirmed ticket does not show current odds', (tester) async {
    await mockNetwork();

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TicketResultView(
              data: {
                '開催場': '中山',
                '年': 2026,
                '回': 5,
                '日': 8,
                'レース': 11,
                'URL': 'https://db.netkeiba.com/race/202606050811',
                '券種': '通常',
                '結果取得済': true,
                '購入内容': [
                  {
                    '式別': '単勝',
                    '馬番': [1],
                    '購入金額': 100,
                  },
                ],
              },
            ),
          ),
        ),
      ),
    );
    await pumpUntilOdds(tester);

    expect(find.text('現在オッズ'), findsNothing);
    expect(find.text('4.3倍'), findsNothing);
  });

  testWidgets('multi combination ticket shows odds range then expands', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await mockNetwork();

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TicketResultView(
              data: {
                '開催場': '中山',
                '年': 2026,
                '回': 5,
                '日': 8,
                'レース': 11,
                'URL': 'https://db.netkeiba.com/race/202606050811',
                '券種': 'ボックス',
                '購入内容': [
                  {
                    '式別': '馬連',
                    '馬番': [1, 2, 3],
                    '購入金額': 100,
                  },
                ],
              },
            ),
          ),
        ),
      ),
    );
    await pumpUntilOdds(tester);

    expect(find.text('9.1 - 18.4倍'), findsOneWidget);
    expect(find.text('12.0倍'), findsNothing);

    await tester.ensureVisible(find.text('9.1 - 18.4倍'));
    await tester.tap(find.text('9.1 - 18.4倍'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('9.1倍'), findsOneWidget);
    expect(find.text('18.4倍'), findsOneWidget);
    expect(find.text('12.0倍'), findsOneWidget);
  });
}

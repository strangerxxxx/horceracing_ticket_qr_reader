import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horceracing_ticket_qr_reader/http_fetch.dart';
import 'package:horceracing_ticket_qr_reader/race_result_cache.dart';
import 'package:horceracing_ticket_qr_reader/race_result_fetcher.dart';
import 'package:http/http.dart' as http;

void main() {
  late Directory cacheDir;

  setUp(() async {
    cacheDir = await Directory.systemTemp.createTemp('race_result_sameday_');
    RaceResultCache.debugDirectory = cacheDir;
  });

  tearDown(() async {
    HttpFetch.debugGet = null;
    HttpFetch.debugPost = null;
    RaceResultCache.debugDirectory = null;
    if (await cacheDir.exists()) {
      await cacheDir.delete(recursive: true);
    }
  });

  const dummyDbHtml = '''
<html><body>
<div class="data_intro">
<dl class="racedata fc"><dd><h1></h1></dd></dl>
<p class="smalltxt">1970年01月01日</p>
</div>
</body></html>
''';

  const jraResultHtml = '''
<title>２歳未勝利 結果・払戻 | 2026年12月27日 中山1R</title>
<h1 class="RaceName">2歳未勝利</h1>
<div class="RaceData01">09:50発走</div>
<tr class="HorseList">
<td class="Num Waku7"><div>7</div></td>
<td class="Num Txt_C"><div>14</div></td>
<td><span class="HorseNameSpan">ソラニワラエバ</span></td>
</tr>
<table class="Payout_Detail_Table">
<tr class="Tansho">
<th>単勝</th>
<td class="Result"><div><span>14</span></div></td>
<td class="Payout"><span>860円</span></td>
</tr>
</table>
''';

  const narResultHtml = '''
<meta name="description" content="2026年12月27日 水沢1R C2十組の結果・払戻です。" />
<div class="RaceName">C2十組</div>
<div class="RaceData01">10:30発走</div>
<tr class="HorseList">
<td class="Num Waku5"><div>5</div></td>
<td class="Num Waku"><div>5</div></td>
<td><a title="テスト馬">テスト馬</a></td>
</tr>
<table class="Payout_Detail_Table">
<tr class="Tansho">
<th>単勝</th>
<td class="Result"><div><span>5</span></div></td>
<td class="Payout"><span>170円</span></td>
</tr>
</table>
''';

  test('fetch uses race.netkeiba when db has no same-day JRA results', () async {
    HttpFetch.debugGet = (uri, {headers}) async {
      final html = uri.host.contains('race.netkeiba.com')
          ? jraResultHtml
          : dummyDbHtml;
      return http.Response.bytes(
        utf8.encode(html),
        200,
        headers: {'content-type': 'text/html; charset=UTF-8'},
      );
    };

    final result = await RaceResultFetcher.fetch(
      'https://db.netkeiba.com/race/202606050801',
      forceRefresh: true,
    );

    expect(result.hasResults, isTrue);
    expect(result.raceName, '2歳未勝利');
    expect(result.raceDateLabel, '2026年12月27日');
    expect(result.payoutsFor('単勝').single.combinationKey, '14');
    expect(result.payoutsFor('単勝').single.payoutPer100Yen, 860);
    expect(result.horseNamesByNumber[14], 'ソラニワラエバ');
  });

  test('fetch uses nar.netkeiba when db has no same-day local results', () async {
    HttpFetch.debugGet = (uri, {headers}) async {
      final html = uri.host.contains('nar.netkeiba.com')
          ? narResultHtml
          : dummyDbHtml;
      return http.Response.bytes(
        utf8.encode(html),
        200,
        headers: {'content-type': 'text/html; charset=UTF-8'},
      );
    };

    final result = await RaceResultFetcher.fetch(
      'https://db.netkeiba.com/race/202636122701',
      forceRefresh: true,
    );

    expect(result.hasResults, isTrue);
    expect(result.raceName, 'C2十組');
    expect(result.raceDateLabel, '2026年12月27日');
    expect(result.payoutsFor('単勝').single.combinationKey, '5');
    expect(result.payoutsFor('単勝').single.payoutPer100Yen, 170);
    expect(result.horseNamesByNumber[5], 'テスト馬');
  });
}

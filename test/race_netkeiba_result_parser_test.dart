import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horceracing_ticket_qr_reader/race_netkeiba_result_parser.dart';

void main() {
  test('parses NAR Torikeshi row with Num Waku horse number', () {
    const html = '''
<table>
<tr class="HorseList">
<td class="Result_Num"><div class="Rank">1</div></td>
<td class="Num Waku1"><div>1</div></td>
<td class="Num Waku"><div>1</div></td>
<td class="Horse_Info"><span class="Horse_Name"><a title="勝ち馬">勝ち馬</a></span></td>
</tr>
<tr class="HorseList Torikeshi">
<td class="Result_Num"><div class="Rank">除外</div></td>
<td class="Num Waku3"><div>3</div></td>
<td class="Num Waku"><div>3</div></td>
<td class="Horse_Info"><span class="Horse_Name">
<a href="https://db.netkeiba.com/horse/2020105055/" title="ドナルビー">ドナルビー</a>
</span></td>
</tr>
</table>
''';

    final parsed = RaceNetkeibaResultParser.parseRefundedHorses(html);
    expect(parsed.horses, {3});
    expect(parsed.frames[3], 3);
    expect(parsed.names[3], 'ドナルビー');
  });

  test('parses JRA Num Txt_C horse number with 取消', () {
    const html = '''
<table>
<tr>
<td>取消</td>
<td class="Num Waku2"><div>2</div></td>
<td class="Num Txt_C"><div>7</div></td>
<td><span class="HorseNameSpan">サンプル馬</span></td>
</tr>
</table>
''';

    final parsed = RaceNetkeibaResultParser.parseRefundedHorses(html);
    expect(parsed.horses, {7});
    expect(parsed.frames[7], 2);
    expect(parsed.names[7], 'サンプル馬');
  });

  test('does not treat 競走中止 as a refund', () {
    const html = '''
<tr class="HorseList Torikeshi">
<td class="Result_Num"><div class="Rank">中止</div></td>
<td class="Num Waku8"><div>8</div></td>
<td class="Num Waku"><div>11</div></td>
<td class="Horse_Info"><a title="ビッグノエルルーフ">ビッグノエルルーフ</a></td>
</tr>
''';
    final parsed = RaceNetkeibaResultParser.parseRefundedHorses(html);
    expect(parsed.horses, isEmpty);
    final result = RaceNetkeibaResultParser.parseHtml(
      html,
      'https://db.netkeiba.com/race/202636122701',
    );
    expect(result.refundedHorseNumbers, isEmpty);
    expect(result.horseNamesByNumber[11], 'ビッグノエルルーフ');
  });

  test('parses post time from RaceData01', () {
    const html = '''
<div class="RaceData01">
15:40発走 /<span> 芝2000m</span>
</div>
''';
    expect(RaceNetkeibaResultParser.parsePostTime(html), '15:40');
  });

  test('parseHtml reads JRA result page payouts horses and meta', () {
    const html = '''
<title>２歳未勝利 結果・払戻 | 2026年12月27日 中山1R レース情報(JRA) - netkeiba</title>
<h1 class="RaceName">2歳未勝利</h1>
<div class="RaceData01">
09:50発走 /<span> ダ1200m</span>
</div>
<table class="RaceTable01 RaceCommon_Table ResultRefund">
<tr class="HorseList">
<td class="Result_Num"><div class="Rank">1</div></td>
<td class="Num Waku7"><div>7</div></td>
<td class="Num Txt_C"><div>14</div></td>
<td class="Horse_Info"><span class="Horse_Name">
<a href="https://db.netkeiba.com/horse/2024101481" title="ソラニワラエバ">
<span class="HorseNameSpan">ソラニワラエバ</span></a></span></td>
</tr>
<tr class="HorseList">
<td class="Result_Num"><div class="Rank">2</div></td>
<td class="Num Waku8"><div>8</div></td>
<td class="Num Txt_C"><div>15</div></td>
<td class="Horse_Info"><span class="Horse_Name">
<span class="HorseNameSpan">サンプル馬</span></span></td>
</tr>
</table>
<table class="Payout_Detail_Table">
<tr class="Header">
<th>式別</th>
<td class="Result">組み合わせ</td>
<td class="Payout">払戻</td>
</tr>
<tr class="Tansho">
<th>単勝</th>
<td class="Result"><div><span>14</span></div></td>
<td class="Payout"><span>860円</span></td>
</tr>
<tr class="Fukusho">
<th>複勝</th>
<td class="Result"><div><span>14</span></div><div><span>15</span></div></td>
<td class="Payout"><span>240円<br />230円</span></td>
</tr>
<tr class="Umaren">
<th>馬連</th>
<td class="Result"><ul><li><span>14</span></li><li><span>15</span></li></ul></td>
<td class="Payout"><span>1,920円</span></td>
</tr>
<tr class="Umatan">
<th>馬単</th>
<td class="Result"><ul><li><span>14</span></li><li><span>15</span></li></ul></td>
<td class="Payout"><span>5,390円</span></td>
</tr>
<tr class="Tan3">
<th>3連単</th>
<td class="Result"><ul><li><span>14</span></li><li><span>15</span></li><li><span>9</span></li></ul></td>
<td class="Payout"><span>161,460円</span></td>
</tr>
</table>
''';
    final result = RaceNetkeibaResultParser.parseHtml(
      html,
      'https://db.netkeiba.com/race/202606050801',
    );
    expect(result.hasResults, isTrue);
    expect(result.layoutRecognized, isTrue);
    expect(result.raceName, '2歳未勝利');
    expect(result.raceDateLabel, '2026年12月27日');
    expect(result.postTime, '09:50');
    expect(result.horseNamesByNumber[14], 'ソラニワラエバ');
    expect(result.frameByHorseNumber[14], 7);
    expect(result.payoutsFor('単勝').single.combinationKey, '14');
    expect(result.payoutsFor('単勝').single.payoutPer100Yen, 860);
    expect(result.payoutsFor('複勝').map((e) => e.combinationKey), ['14', '15']);
    expect(result.payoutsFor('馬連').single.combinationKey, '14-15');
    expect(result.payoutsFor('馬単').single.combinationKey, '14>15');
    expect(result.payoutsFor('三連単').single.combinationKey, '14>15>9');
    expect(result.payoutsFor('三連単').single.payoutPer100Yen, 161460);
  });

  test('parseHtml reads NAR result page with Num Waku horse numbers', () {
    const html = '''
<meta name="description" content="2026年12月27日 水沢1R C2十組の結果・払戻です。" />
<div class="RaceName">C2十組</div>
<div class="RaceData01">
10:30発走 /<span> ダ1400m</span>
</div>
<tr class="HorseList">
<td class="Num Waku5"><div>5</div></td>
<td class="Num Waku"><div>5</div></td>
<td class="Horse_Info"><span class="Horse_Name">
<a href="https://db.netkeiba.com/horse/2023100907/" title="テスト馬">テスト馬</a>
</span></td>
</tr>
<table class="Payout_Detail_Table">
<tr class="Tansho">
<th>単勝</th>
<td  class="Result"><div><span>5</span></div></td>
<td class="Payout"><span>170円</span></td>
</tr>
<tr class="Wide">
<th>ワイド</th>
<td  class="Result">
<ul><li><span>5</span></li><li><span>9</span></li></ul>
<ul><li><span>4</span></li><li><span>5</span></li></ul>
</td>
<td class="Payout"><span>310円<br />3,130円</span></td>
</tr>
</table>
''';
    final result = RaceNetkeibaResultParser.parseHtml(
      html,
      'https://db.netkeiba.com/race/202636122701',
    );
    expect(result.hasResults, isTrue);
    expect(result.raceName, 'C2十組');
    expect(result.raceDateLabel, '2026年12月27日');
    expect(result.postTime, '10:30');
    expect(result.horseNamesByNumber[5], 'テスト馬');
    expect(result.frameByHorseNumber[5], 5);
    expect(result.payoutsFor('単勝').single.payoutPer100Yen, 170);
    expect(result.payoutsFor('ワイド').map((e) => e.combinationKey), ['5-9', '4-5']);
  });

  test('parses JRA shutuba frames and horse numbers', () {
    final html = File('test/fixtures/jra_shutuba_sample.html').readAsStringSync();
    final table = RaceNetkeibaResultParser.parseShutubaTable(html);
    expect(table.frameByHorseNumber[1], 1);
    expect(table.frameByHorseNumber[2], 1);
    expect(table.frameByHorseNumber[16], 8);
    expect(table.horseNamesByNumber[1], 'クロワデュノール');
    expect(table.refundedHorseNumbers, isEmpty);
    expect(table.fieldSize, 16);
  });

  test('parses NAR shutuba frames and scratched horse', () {
    final html = File('test/fixtures/nar_shutuba_sample.html').readAsStringSync();
    final table = RaceNetkeibaResultParser.parseShutubaTable(html);
    expect(table.frameByHorseNumber[1], 1);
    expect(table.frameByHorseNumber[7], 6);
    expect(table.frameByHorseNumber[8], 7);
    expect(table.horseNamesByNumber[7], 'マルジェラ');
    expect(table.refundedHorseNumbers, {7});
    expect(table.fieldSize, 8);
  });

  test('shutuba note cancel button is not treated as a scratched horse', () {
    const html = '''
<tr class="HorseList" id="tr_1">
<td class="Waku1">1</td>
<td class="Umaban1">1</td>
<td class="HorseInfo"><span class="HorseName"><a href="https://db.netkeiba.com/horse/1">テスト馬</a></span></td>
<td><button class="NoteBtn01 Cancel_Btn01 DelHorseNote">削除</button></td>
</tr>
''';
    final table = RaceNetkeibaResultParser.parseShutubaTable(html);
    expect(table.frameByHorseNumber[1], 1);
    expect(table.refundedHorseNumbers, isEmpty);
  });
}

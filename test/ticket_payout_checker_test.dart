import 'package:flutter_test/flutter_test.dart';
import 'package:horceracing_ticket_qr_reader/race_result.dart';
import 'package:horceracing_ticket_qr_reader/race_result_fetcher.dart';
import 'package:horceracing_ticket_qr_reader/ticket_payout_checker.dart';

void main() {
  const sampleHtml = '''
<html><body>
<div class="data_intro">
<dl class="racedata fc">
<dt>11 R</dt>
<dd>
<h1>プリンシパルS(L)<!-- comment --></h1>
</dd>
</dl>
<p class="smalltxt">2025年05月04日 2回東京4日目 3歳オープン&nbsp;&nbsp;(国際)(指)(馬齢)</p>
</div>
<table class="race_table_01 nk_tb_common">
<tr><th>着</th><th>枠</th><th>馬番</th><th>馬名</th></tr>
<tr>
<td class="txt_r">1</td>
<td class="w2ml"><span>2</span></td>
<td class="txt_r">12</td>
<td class="txt_l"><a href="/horse/2022100001/" title="テストホース">テストホース</a></td>
</tr>
<tr>
<td class="txt_r">2</td>
<td class="w1ml"><span>1</span></td>
<td class="txt_r">2</td>
<td class="txt_l"><a href="/horse/2022100002/">サンプルウマ</a></td>
</tr>
<tr>
<td class="txt_r">3</td>
<td class="w3ml"><span>3</span></td>
<td class="txt_r">1</td>
<td class="txt_l"><a href="/horse/2022100003/">ダミーバ</a></td>
</tr>
</table>
<dl class="pay_block">
<table class="pay_table_01" summary="払い戻し">
<tr>
<th class="tan">単勝</th>
<td>12</td>
<td class="txt_r">620</td>
<td class="txt_r">3</td>
</tr>
<tr>
<th class="fuku" align="center">複勝</th>
<td>12<br />2<br />1</td>
<td class="txt_r">220<br />1,200<br />1,440</td>
<td class="txt_r">3<br />11<br />13</td>
</tr>
<tr>
<th class="uren" align="center">馬連</th>
<td>2 - 12</td>
<td class="txt_r">22,790</td>
<td class="txt_r">53</td>
</tr>
<tr>
<th class="utan">馬単</th>
<td>12 → 2</td>
<td class="txt_r">37,200</td>
<td class="txt_r">92</td>
</tr>
<tr>
<th class="sanfuku">三連複</th>
<td>1 - 2 - 12</td>
<td class="txt_r">326,620</td>
<td class="txt_r">300</td>
</tr>
<tr>
<th class="santan">三連単</th>
<td>12 → 2 → 1</td>
<td class="txt_r">1,367,210</td>
<td class="txt_r">1549</td>
</tr>
</table>
</dl>
</body></html>
''';

  test('parseHtml extracts payouts', () {
    final result = RaceResultFetcher.parseHtml(
      sampleHtml,
      'https://db.netkeiba.com/race/202505020411',
    );

    expect(result.hasResults, isTrue);
    expect(result.payoutsFor('単勝').single.combinationKey, '12');
    expect(result.payoutsFor('単勝').single.payoutPer100Yen, 620);
    expect(result.payoutsFor('複勝').map((e) => e.combinationKey), ['12', '2', '1']);
    expect(result.payoutsFor('馬連').single.combinationKey, '2-12');
    expect(result.payoutsFor('馬単').single.combinationKey, '12>2');
    expect(result.payoutsFor('馬単').single.combinationLabel, '12 → 2');
    expect(result.payoutsFor('三連単').single.combinationKey, '12>2>1');
    expect(result.payoutsFor('三連単').single.combinationLabel, '12 → 2 → 1');
    expect(result.payoutsFor('馬連').single.combinationLabel, '2 - 12');
    expect(result.payoutsFor('三連複').single.combinationKey, '1-2-12');
  });

  test('parseHtml extracts horse names from race table', () {
    final result = RaceResultFetcher.parseHtml(
      sampleHtml,
      'https://db.netkeiba.com/race/202505020411',
    );

    expect(result.horseNamesByNumber[12], 'テストホース');
    expect(result.horseNamesByNumber[2], 'サンプルウマ');
    expect(result.horseNamesByNumber[1], 'ダミーバ');
    expect(result.horseName(12), 'テストホース');
    expect(result.frameByHorseNumber[12], 2);
    expect(result.frameByHorseNumber[2], 1);
    expect(result.frameByHorseNumber[1], 3);
    expect(result.fieldSize, 12);
  });

  test('parseHtml accepts absolute horse URLs for frame and names', () {
    const html = '''
<html><body>
<table class="race_table_01 nk_tb_common">
<tr><th>着</th><th>枠</th><th>馬番</th><th>馬名</th></tr>
<tr>
<td class="txt_r">1</td>
<td class="w5ml"><span>5</span></td>
<td class="txt_r">5</td>
<td class="txt_l"><a href="https://db.netkeiba.com/horse/2024103568/" title="コスモイェーガー" id="umalink_1">コスモイェーガー</a></td>
</tr>
<tr>
<td class="txt_r">2</td>
<td class="w2ml"><span>2</span></td>
<td class="txt_r">2</td>
<td class="txt_l"><a href="https://db.netkeiba.com/horse/2024103586/" title="アニエーネ">アニエーネ</a></td>
</tr>
</table>
</body></html>
''';
    final result = RaceResultFetcher.parseHtml(
      html,
      'https://db.netkeiba.com/race/202604030101',
    );

    expect(result.horseNamesByNumber[5], 'コスモイェーガー');
    expect(result.horseNamesByNumber[2], 'アニエーネ');
    expect(result.frameByHorseNumber[5], 5);
    expect(result.frameByHorseNumber[2], 2);
    expect(result.fieldSize, 5);
  });

  test('parseHtml extracts race name and date', () {
    final result = RaceResultFetcher.parseHtml(
      sampleHtml,
      'https://db.netkeiba.com/race/202505020411',
    );

    expect(result.raceName, 'プリンシパルS(L)');
    expect(result.raceDateLabel, '2025年5月4日');
  });

  test('parseHtml reads 発走 from db.netkeiba racedata', () {
    const html = '''
<div class="data_intro">
<dl class="racedata fc">
<dt>8 R</dt>
<dd><h1>パンジー賞</h1>
<p><span>ダ右1400m&nbsp;/&nbsp;発走 : 17:40</span></p>
</dd>
</dl>
<p class="smalltxt">2021年03月20日 23回佐賀1日目</p>
</div>
''';
    final result = RaceResultFetcher.parseHtml(
      html,
      'https://db.netkeiba.com/race/202155032008',
    );
    expect(result.raceName, 'パンジー賞');
    expect(result.raceDateLabel, '2021年3月20日');
    expect(result.postTime, '17:40');
  });

  test('checkPurchase detects win and loss', () {
    final race = RaceResultFetcher.parseHtml(
      sampleHtml,
      'https://db.netkeiba.com/race/202505020411',
    );

    final ticket = {'券種': '通常'};
    final win = TicketPayoutChecker.checkPurchase(
      ticket,
      {'式別': '単勝', '馬番': [12], '購入金額': 100},
      race,
    );
    expect(win.hit, isTrue);
    expect(win.payoutYen, 620);

    final lose = TicketPayoutChecker.checkPurchase(
      ticket,
      {'式別': '単勝', '馬番': [5], '購入金額': 100},
      race,
    );
    expect(lose.hit, isFalse);
    expect(lose.payoutYen, 0);

    final exacta = TicketPayoutChecker.checkPurchase(
      ticket,
      {'式別': '馬単', '馬番': [12, 2], '購入金額': 200},
      race,
    );
    expect(exacta.hit, isTrue);
    expect(exacta.payoutYen, 74400);
  });

  test('summarizePurchase counts combinations and total stake', () {
    final normal = TicketPayoutChecker.summarizePurchase(
      {'券種': '通常'},
      {'式別': '単勝', '馬番': [5], '購入金額': 1000},
    );
    expect(normal.combinationCount, 1);
    expect(normal.totalAmountYen, 1000);

    final ura = TicketPayoutChecker.summarizePurchase(
      {'券種': '通常'},
      {'式別': '馬単', '馬番': [1, 2], 'ウラ': 'あり', '購入金額': 100},
    );
    expect(ura.combinationCount, 2);
    expect(ura.totalAmountYen, 200);

    final box = TicketPayoutChecker.summarizePurchase(
      {'券種': 'ボックス'},
      {'式別': '馬連', '馬番': [1, 2, 3, 4], '購入金額': 100},
    );
    // C(4,2) = 6
    expect(box.combinationCount, 6);
    expect(box.totalAmountYen, 600);

    final ticket = TicketPayoutChecker.summarizeTicket({
      '券種': '通常',
      '購入内容': [
        {'式別': '単勝', '馬番': [1], '購入金額': 500},
        {'式別': '複勝', '馬番': [2], '購入金額': 200},
      ],
    });
    expect(ticket.totalCombinationCount, 2);
    expect(ticket.totalAmountYen, 700);
  });

  test('3連単 1・2着ながし マルチは基本点×6', () {
    // 馬番: 1着=10, 2着=14, 3着=1,2 → 基本2点
    // マルチあり → 2 × 6 = 12点
    final summary = TicketPayoutChecker.summarizePurchase(
      {'券種': 'ながし', 'マルチ': 'あり'},
      {
        '式別': '3連単',
        'ながし': '1・2着ながし',
        '馬番': [
          [10],
          [14],
          [1, 2],
        ],
        '購入金額': 100,
      },
    );
    expect(summary.combinationCount, 12);
    expect(summary.totalAmountYen, 1200);

    final combos = TicketPayoutChecker.expandCombinations(
      ticketType: 'ながし',
      betType: '3連単',
      purchase: {
        'ながし': '1・2着ながし',
        '馬番': [
          [10],
          [14],
          [1, 2],
        ],
      },
      multi: true,
    );
    expect(combos.length, 12);
    expect(combos.contains('10>14>1'), isTrue);
    expect(combos.contains('1>10>14'), isTrue);
    expect(combos.contains('10>14>2'), isTrue);
    expect(combos.contains('2>14>10'), isTrue);
  });

  test('parseHtml marks unrecognized layout when structure is missing', () {
    final result = RaceResultFetcher.parseHtml(
      '<html><body>hello</body></html>',
      'https://example.com/race',
    );
    expect(result.layoutRecognized, isFalse);
    expect(result.hasResults, isFalse);
  });

  test('parseHtml ignores dummy db pages dated 1970-01-01', () {
    const html = '''
<html><body>
<div class="data_intro">
<dl class="racedata fc"><dd><h1></h1></dd></dl>
<p class="smalltxt">1970年01月01日 &nbsp;&nbsp;&nbsp;</p>
</div>
</body></html>
''';
    final result = RaceResultFetcher.parseHtml(
      html,
      'https://db.netkeiba.com/race/202606050801',
    );
    expect(result.hasResults, isFalse);
    expect(result.layoutRecognized, isTrue);
    expect(result.raceDateLabel, isNull);
    expect(result.raceName, isNull);
  });

  test('checkPurchase refunds combinations that include cancelled horses', () {
    final race = RaceResult(
      url: 'https://db.netkeiba.com/race/202445070310',
      payoutsByBetType: {
        'ワイド': [
          const PayoutEntry(
            combinationKey: '1-2',
            combinationLabel: '1 - 2',
            payoutPer100Yen: 150,
          ),
        ],
        '馬連': [
          const PayoutEntry(
            combinationKey: '1-2',
            combinationLabel: '1 - 2',
            payoutPer100Yen: 500,
          ),
        ],
      },
      hasResults: true,
      refundedHorseNumbers: const {3, 4},
      frameByHorseNumber: const {3: 3, 4: 2, 6: 4, 7: 5},
    );

    final wideRefund = TicketPayoutChecker.checkPurchase(
      {'券種': '通常'},
      {
        '式別': 'ワイド',
        '馬番': [3, 7],
        '購入金額': 800,
      },
      race,
    );
    expect(wideRefund.hit, isFalse);
    expect(wideRefund.hasRefund, isTrue);
    expect(wideRefund.refundYen, 800);
    expect(wideRefund.totalReturnYen, 800);
    expect(wideRefund.refundedLabels, isNotEmpty);

    final umaRenRefund = TicketPayoutChecker.checkPurchase(
      {'券種': '通常'},
      {
        '式別': '普通馬複',
        '馬番': [4, 6],
        '購入金額': 100,
      },
      race,
    );
    expect(umaRenRefund.hit, isFalse);
    expect(umaRenRefund.refundYen, 100);

    final unaffected = TicketPayoutChecker.checkPurchase(
      {'券種': '通常'},
      {
        '式別': 'ワイド',
        '馬番': [1, 2],
        '購入金額': 100,
      },
      race,
    );
    expect(unaffected.hit, isTrue);
    expect(unaffected.refundYen, 0);
    expect(unaffected.payoutYen, 150);
  });

  test('wakuren refunds only when frame is emptied or same-frame pair', () {
    final race = RaceResult(
      url: 'https://example.com',
      payoutsByBetType: {
        '枠連': [
          const PayoutEntry(
            combinationKey: '1-2',
            combinationLabel: '1 - 2',
            payoutPer100Yen: 200,
          ),
        ],
      },
      hasResults: true,
      // 枠3は馬3のみ → 枠3を含む枠連は返還
      // 枠4は馬4取消でも馬8が残る → 枠4-5は返還しない、同枠4-4のみ返還
      refundedHorseNumbers: const {3, 4},
      frameByHorseNumber: const {
        1: 1,
        2: 2,
        3: 3,
        4: 4,
        5: 5,
        8: 4,
      },
    );

    final emptiedFrame = TicketPayoutChecker.checkPurchase(
      {'券種': '通常'},
      {
        '式別': '枠連',
        '馬番': [2, 3],
        '購入金額': 100,
      },
      race,
    );
    expect(emptiedFrame.refundYen, 100);

    final sameFramePair = TicketPayoutChecker.checkPurchase(
      {'券種': '通常'},
      {
        '式別': '枠連',
        '馬番': [4, 4],
        '購入金額': 100,
      },
      race,
    );
    expect(sameFramePair.refundYen, 100);

    final survivingFrame = TicketPayoutChecker.checkPurchase(
      {'券種': '通常'},
      {
        '式別': '枠連',
        '馬番': [4, 5],
        '購入金額': 100,
      },
      race,
    );
    expect(survivingFrame.hit, isFalse);
    expect(survivingFrame.refundYen, 0);
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horceracing_ticket_qr_reader/race_odds.dart';
import 'package:horceracing_ticket_qr_reader/race_odds_fetcher.dart';
import 'package:horceracing_ticket_qr_reader/ticket.dart';

void main() {
  test('parse JRA win/place JSON into combination keys', () {
    final json = File('test/fixtures/jra_odds_win_place.json').readAsStringSync();
    final odds = RaceOddsFetcher.parseJraJson(json, raceId: '202606050811');

    expect(odds.quote('単勝', '1')?.label, '4.3');
    expect(odds.quote('複勝', '1')?.label, '1.8 - 2.3');
    expect(odds.quote('単勝', '3')?.low, 12.6);
  });

  test('parse JRA umaren JSON and keep unordered keys', () {
    final json = File('test/fixtures/jra_odds_umaren.json').readAsStringSync();
    final odds = RaceOddsFetcher.parseJraJson(json, raceId: '202606050811');

    expect(odds.quote('馬連', '1-2')?.label, '9.1');
    expect(odds.quote('馬連', '2-1'), isNull);
    expect(odds.quote('普通馬複', '1-3')?.low, 18.4);
  });

  test('parse NAR tanfuku HTML and skip scratched horses', () {
    final html = File('test/fixtures/nar_odds_tanfuku.html').readAsStringSync();
    final odds = RaceOddsFetcher.parseNarTanFukuHtml(
      html,
      raceId: '202636122702',
    );

    expect(odds.quote('単勝', '1')?.label, '4.3');
    expect(odds.quote('単勝', '2')?.low, 8.8);
    expect(odds.quote('単勝', '3'), isNull);
    expect(odds.quote('複勝', '1')?.label, '1.7 - 2.4');
  });

  test('parse NAR umaren HTML including comma odds', () {
    final html = File('test/fixtures/nar_odds_umaren.html').readAsStringSync();
    final odds = RaceOddsFetcher.parseNarCombinationHtml(
      html,
      raceId: '202636122702',
      betType: '馬連',
    );

    expect(odds.quote('馬連', '1-2')?.label, '9.1');
    expect(odds.quote('馬連', '2-3')?.label, '1,054.2');
  });

  test('parse NAR wide HTML as odds range', () {
    final html = File('test/fixtures/nar_odds_wide.html').readAsStringSync();
    final odds = RaceOddsFetcher.parseNarCombinationHtml(
      html,
      raceId: '202636122702',
      betType: 'ワイド',
    );

    expect(odds.quote('ワイド', '1-2')?.label, '3.4 - 3.8');
  });

  test('summarize multi-combination odds as a range', () {
    final json = File('test/fixtures/jra_odds_umaren.json').readAsStringSync();
    final odds = RaceOddsFetcher.parseJraJson(json, raceId: '202606050811');
    final ticket = Ticket.fromMap({
      '券種': 'ボックス',
      '購入内容': [
        {
          '式別': '馬連',
          '馬番': [1, 2, 3],
          '購入金額': 100,
        },
      ],
    });

    final summary = summarizePurchaseOdds(
      ticket: ticket,
      purchase: ticket.purchases.first,
      odds: odds,
    );

    expect(summary.canExpand, isTrue);
    expect(summary.rangeLabel, '9.1 - 18.4');
    expect(
      summary.combinations.map((c) => c.combinationKey).toList(),
      ['1-2', '1-3', '2-3'],
    );
  });

  test('summarize single win odds without expansion', () {
    final json = File('test/fixtures/jra_odds_win_place.json').readAsStringSync();
    final odds = RaceOddsFetcher.parseJraJson(json, raceId: '202606050811');
    final ticket = Ticket.fromMap({
      '券種': '通常',
      '購入内容': [
        {
          '式別': '単勝',
          '馬番': [1],
          '購入金額': 100,
        },
      ],
    });

    final summary = summarizePurchaseOdds(
      ticket: ticket,
      purchase: ticket.purchases.first,
      odds: odds,
    );

    expect(summary.isSingle, isTrue);
    expect(summary.combinations.single.quote.label, '4.3');
  });

  test('NAR trio jiku uses the smallest horse in each combination', () {
    expect(
      RaceOddsFetcher.narJikuHorses('三連複', {'1-2-3', '2-3-4'}),
      {1, 2},
    );
    expect(
      RaceOddsFetcher.narJikuHorses('三連単', {'2>1>3', '2>3>1', '4>1>2'}),
      {2, 4},
    );
  });

  test('formatOddsNumber keeps one decimal and thousands separators', () {
    expect(formatOddsNumber(4.3), '4.3');
    expect(formatOddsNumber(3), '3.0');
    expect(formatOddsNumber(1054.2), '1,054.2');
  });
}

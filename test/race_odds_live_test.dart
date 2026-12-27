@Tags(['live'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:horceracing_ticket_qr_reader/race_odds_fetcher.dart';

void main() {
  test('live JRA odds fetch returns win quote', () async {
    final odds = await RaceOddsFetcher.fetch(
      raceUrl: 'https://db.netkeiba.com/race/202606050811',
      betTypes: const ['単勝', '馬連'],
      forceRefresh: true,
    );
    expect(odds.quote('単勝', '1'), isNotNull);
    expect(odds.quote('馬連', '1-2'), isNotNull);
  });

  test('live NAR odds fetch returns win and umaren quotes', () async {
    final odds = await RaceOddsFetcher.fetch(
      raceUrl: 'https://db.netkeiba.com/race/202636122702',
      betTypes: const ['単勝', '複勝', '馬連'],
      forceRefresh: true,
    );
    expect(odds.quote('単勝', '1'), isNotNull);
    expect(odds.quote('複勝', '1')?.isRange, isTrue);
    expect(odds.quote('馬連', '1-2'), isNotNull);
  });

  test('live NAR trio odds fetch uses jiku pages', () async {
    final odds = await RaceOddsFetcher.fetch(
      raceUrl: 'https://db.netkeiba.com/race/202636122702',
      betTypes: const ['三連複'],
      combinationsByBetType: {
        '三連複': {'1-2-3', '2-3-4'},
      },
      forceRefresh: true,
    );
    expect(odds.quote('三連複', '1-2-3'), isNotNull);
    expect(odds.quote('三連複', '2-3-4'), isNotNull);
  });
}

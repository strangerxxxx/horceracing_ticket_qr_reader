import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horceracing_ticket_qr_reader/http_fetch.dart';
import 'package:horceracing_ticket_qr_reader/race_odds_fetcher.dart';
import 'package:http/http.dart' as http;

void main() {
  tearDown(() {
    HttpFetch.debugGet = null;
    RaceOddsFetcher.debugClearCache();
  });

  test('fetch JRA odds uses JSON API for requested bet types', () async {
    final winPlace =
        File('test/fixtures/jra_odds_win_place.json').readAsStringSync();
    HttpFetch.debugGet = (uri, {headers}) async {
      expect(uri.toString(), contains('api_get_jra_odds.html'));
      expect(uri.queryParameters['type'], '1');
      return http.Response.bytes(utf8.encode(winPlace), 200);
    };

    final odds = await RaceOddsFetcher.fetch(
      raceUrl: 'https://db.netkeiba.com/race/202606050811',
      betTypes: const ['単勝'],
      forceRefresh: true,
    );

    expect(odds.quote('単勝', '1')?.low, 4.3);
    expect(odds.quote('複勝', '2')?.label, '1.6 - 1.9');
  });

  test('fetch NAR odds parses tanfuku HTML', () async {
    final html = File('test/fixtures/nar_odds_tanfuku.html').readAsStringSync();
    HttpFetch.debugGet = (uri, {headers}) async {
      expect(uri.toString(), contains('odds_get_form.html'));
      expect(uri.queryParameters['type'], 'b1');
      return http.Response.bytes(utf8.encode(html), 200);
    };

    final odds = await RaceOddsFetcher.fetch(
      raceUrl: 'https://db.netkeiba.com/race/202636122702',
      betTypes: const ['複勝'],
      forceRefresh: true,
    );

    expect(odds.quote('複勝', '1')?.label, '1.7 - 2.4');
  });
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horceracing_ticket_qr_reader/local_race_url.dart';

void main() {
  test('buildUrl uses western date and netkeiba jyo code', () {
    expect(
      LocalRaceUrlResolver.buildUrl(
        westernYear: 2026,
        jyoCd: '65',
        monthDay: '0109',
        race: 1,
      ),
      'https://db.netkeiba.com/race/202665010901',
    );
    expect(
      LocalRaceUrlResolver.buildUrl(
        westernYear: 2026,
        jyoCd: '65',
        monthDay: '0802',
        race: 2,
      ),
      'https://db.netkeiba.com/race/202665080202',
    );
  });

  test('isReiwaFiscalYear treats small years as Reiwa fiscal year', () {
    expect(LocalRaceUrlResolver.isReiwaFiscalYear(7), isTrue);
    expect(LocalRaceUrlResolver.isReiwaFiscalYear(1), isTrue);
    expect(LocalRaceUrlResolver.isReiwaFiscalYear(18), isTrue);
    expect(LocalRaceUrlResolver.isReiwaFiscalYear(19), isFalse);
    expect(LocalRaceUrlResolver.isReiwaFiscalYear(41), isFalse);
  });

  test('isHeiseiYear treats 19-31 as Heisei', () {
    expect(LocalRaceUrlResolver.isHeiseiYear(29), isTrue);
    expect(LocalRaceUrlResolver.isHeiseiYear(19), isTrue);
    expect(LocalRaceUrlResolver.isHeiseiYear(18), isFalse);
    expect(LocalRaceUrlResolver.isHeiseiYear(32), isFalse);
  });

  test('formatTicketYearLabel distinguishes Reiwa and Heisei', () {
    expect(LocalRaceUrlResolver.formatTicketYearLabel(7), '令和7年度');
    expect(LocalRaceUrlResolver.formatTicketYearLabel(28), '平成28年度');
    expect(LocalRaceUrlResolver.toWesternYear(28), 2016);
  });

  test('formatJraTicketYearLabel uses western 4-digit year', () {
    expect(LocalRaceUrlResolver.formatJraTicketYearLabel(26), '2026年');
    expect(LocalRaceUrlResolver.formatJraTicketYearLabel(7), '2007年');
    expect(LocalRaceUrlResolver.formatJraTicketYearLabel(2026), '2026年');
  });

  test('formatYearLabelForTicket picks JRA vs local by 場コード', () {
    expect(
      LocalRaceUrlResolver.formatYearLabelForTicket({'年': 26}, 26),
      '2026年',
    );
    expect(
      LocalRaceUrlResolver.formatYearLabelForTicket(
        {'年': 7, '場コード': '03'},
        7,
      ),
      '令和7年度',
    );
    expect(
      LocalRaceUrlResolver.formatYearLabelForTicket(
        {'年': 28, '場コード': '36'},
        28,
      ),
      '平成28年度',
    );
  });

  test('parseRoundDayFromHtmlBytes reads UTF-8 回/日目', () {
    final bytes = utf8.encode(
      '<p class="smalltxt">2017年10月18日 6回浦和3日目&nbsp;&nbsp;(別定)</p>',
    );
    final parsed = LocalRaceUrlResolver.parseRoundDayFromHtmlBytes(bytes);
    expect(parsed, isNotNull);
    expect(parsed!.$1, 6);
    expect(parsed.$2, 3);
  });

  test('parseRoundDayFromHtmlBytes reads nar.netkeiba RaceData02', () {
    final bytes = utf8.encode('''
<div class="RaceData02">
<span>10回</span>
<span>水沢</span>
<span>2日目</span>
<span>サラ系一般 C2</span>
</div>
''');
    final parsed = LocalRaceUrlResolver.parseRoundDayFromHtmlBytes(bytes);
    expect(parsed, isNotNull);
    expect(parsed!.$1, 10);
    expect(parsed.$2, 2);
  });

  test('parseRoundDayFromHtmlBytes reads EUC-JP 回/日目', () {
    // "20回帯広(ば)5日目" in EUC-JP, digits are ASCII
    final bytes = <int>[
      ...'xx'.codeUnits,
      ...'20'.codeUnits,
      0xB2, 0xF3, // 回
      0xC2, 0xD3, 0xB9, 0xAD, // 帯広
      ...'('.codeUnits,
      0xA4, 0xD0, // ば (approx; pattern allows gap)
      ...')'.codeUnits,
      ...'5'.codeUnits,
      0xC6, 0xFC, 0xCC, 0xDC, // 日目
    ];

    final parsed = LocalRaceUrlResolver.parseRoundDayFromHtmlBytes(bytes);
    expect(parsed, isNotNull);
    expect(parsed!.$1, 20);
    expect(parsed.$2, 5);
  });

  test('parseVenueDatesFromZipBytes extracts matching venue dates', () {
    final csv = utf8.encode(
      '\uFEFF競馬場,競走年月日,レース番号\n'
      '帯広ば,20260109,1\n'
      '帯広ば,20260109,2\n'
      '門別,20260109,1\n'
      '大井,20260110,1\n',
    );
    final archive = Archive()
      ..addFile(
        ArchiveFile('202601_racelist.csv', csv.length, csv),
      );
    final zipBytes = ZipEncoder().encode(archive);

    final dates = LocalRaceUrlResolver.parseVenueDatesFromZipBytes(
      Uint8List.fromList(zipBytes),
      '帯広',
    );
    expect(dates, {'20260109'});
  });
}

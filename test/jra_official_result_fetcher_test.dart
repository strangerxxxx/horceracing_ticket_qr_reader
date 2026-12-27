import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horceracing_ticket_qr_reader/jra_official_result_fetcher.dart';

void main() {
  late String sampleHtml;

  setUpAll(() {
    sampleHtml = File('test/fixtures/jra_race_result_sample.html')
        .readAsStringSync();
  });

  test('parseRaceId extracts JRA parts', () {
    final parts = JraOfficialResultFetcher.parseRaceId('202604030101');
    expect(parts, isNotNull);
    expect(parts!.year, '2026');
    expect(parts.jyo, '04');
    expect(parts.kai, '03');
    expect(parts.nichi, '01');
    expect(parts.race, '01');
  });

  test('parseRaceId rejects NAR ids', () {
    expect(JraOfficialResultFetcher.parseRaceId('202645010101'), isNull);
  });

  test('findMeetingCname matches archived srl10 prefix', () {
    const html = '''
<a onclick="doAction('/JRADB/accessS.html','pw01srl10042026030120260822/BB')">新潟</a>
<a onclick="doAction('/JRADB/accessS.html','pw01srl10012026020120260822/AA')">札幌</a>
''';
    final parts = JraOfficialResultFetcher.parseRaceId('202604030101')!;
    expect(
      JraOfficialResultFetcher.findMeetingCname(html, parts),
      'pw01srl10042026030120260822/BB',
    );
  });

  test('findMeetingCname prefers same-day srl00 over archived', () {
    const html = '''
<a onclick="return doAction('/JRADB/accessS.html', 'pw01srl00092026040720260921/E7');">4回阪神7日</a>
''';
    final parts = JraOfficialResultFetcher.parseRaceId('202609040701')!;
    expect(
      JraOfficialResultFetcher.findMeetingCname(html, parts),
      'pw01srl00092026040720260921/E7',
    );
  });

  test('findRaceDetailCname matches archived sde10', () {
    const html = '''
<a href="/JRADB/accessS.html?CNAME=pw01sde1004202603010120260822/1A">1R</a>
<a href="/JRADB/accessS.html?CNAME=pw01sde1004202603010220260822/CF">2R</a>
''';
    final parts = JraOfficialResultFetcher.parseRaceId('202604030101')!;
    expect(
      JraOfficialResultFetcher.findRaceDetailCname(html, parts),
      'pw01sde1004202603010120260822/1A',
    );
  });

  test('findRaceDetailCname matches same-day sde01', () {
    const html = '''
<th class="race_num"><a href="/JRADB/accessS.html?CNAME=pw01sde0109202604070120260921/4E"><img alt="1レース" /></a></th>
<th class="race_num"><a href="/JRADB/accessS.html?CNAME=pw01sde0109202604070220260921/AB"><img alt="2レース" /></a></th>
''';
    final parts = JraOfficialResultFetcher.parseRaceId('202609040701')!;
    expect(
      JraOfficialResultFetcher.findRaceDetailCname(html, parts),
      'pw01sde0109202604070120260921/4E',
    );
  });

  test('parseHtml extracts payouts meta and horses from JRA HTML', () {
    final result = JraOfficialResultFetcher.parseHtml(
      sampleHtml,
      'https://db.netkeiba.com/race/202604030101',
    );

    expect(result.hasResults, isTrue);
    expect(result.layoutRecognized, isTrue);
    expect(result.raceName, '2歳未勝利');
    expect(result.raceDateLabel, '2026年8月22日');

    expect(result.horseNamesByNumber[5], 'コスモイェーガー');
    expect(result.horseNamesByNumber[2], 'アニエーネ');
    expect(result.frameByHorseNumber[5], 5);
    expect(result.frameByHorseNumber[2], 2);

    expect(result.payoutsFor('単勝').single.combinationKey, '5');
    expect(result.payoutsFor('単勝').single.payoutPer100Yen, 140);
    expect(
      result.payoutsFor('複勝').map((e) => e.combinationKey),
      ['5', '2'],
    );
    expect(result.payoutsFor('馬連').single.combinationKey, '2-5');
    expect(result.payoutsFor('馬単').single.combinationKey, '5>2');
    expect(result.payoutsFor('ワイド').map((e) => e.combinationKey), [
      '2-5',
      '4-5',
      '2-4',
    ]);
    expect(result.payoutsFor('三連複').single.combinationKey, '2-4-5');
    expect(result.payoutsFor('三連単').single.combinationKey, '5>2>4');
    expect(result.payoutsFor('三連単').single.payoutPer100Yen, 2190);
  });

  test('parsePayouts reads aria attributes on current JRA markup', () {
    const html = '''
<div class="refund_area mt30">
<ul>
<li class="win">
  <dl>
    <dt aria-hidden="true">単勝</dt>
    <dd>
    <div class="line" aria-label="単勝、14番、860円、5番人気">
          <div class="num" aria-hidden="true">14</div>
          <div class="yen" aria-hidden="true">860<span class="unit">円</span></div>
        </div>
      </dd>
  </dl>
</li>
<li class="umaren">
  <dl>
    <dt aria-hidden="true">馬連</dt>
    <dd>
    <div class="line" aria-label="馬連、14番15番、1,920円、9番人気">
          <div class="num" aria-hidden="true">14-15</div>
          <div class="yen" aria-hidden="true">1,920<span class="unit">円</span></div>
        </div>
      </dd>
  </dl>
</li>
</ul>
</div>
''';
    final payouts = JraOfficialResultFetcher.parsePayouts(html);
    expect(payouts['単勝']!.single.combinationKey, '14');
    expect(payouts['単勝']!.single.payoutPer100Yen, 860);
    expect(payouts['馬連']!.single.combinationKey, '14-15');
    expect(payouts['馬連']!.single.payoutPer100Yen, 1920);
  });
}

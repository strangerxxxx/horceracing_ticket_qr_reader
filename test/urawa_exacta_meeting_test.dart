import 'package:flutter_test/flutter_test.dart';
import 'package:horceracing_ticket_qr_reader/local_race_url.dart';
import 'package:horceracing_ticket_qr_reader/parse_local.dart';

/// 浦和 平成29年 第6回3日 11R 馬番連単（第27回埼玉新聞栄冠賞）
const _urawaExactaQr =
    '1561002906000311104468681070080001803110945900912560204080000000020000123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234560684';

void main() {
  test('浦和 馬番連単 QR の開催フィールドを読む', () {
    final ticket = parseHorseracingTicketQrLocal(_urawaExactaQr);
    expect(ticket['開催場'], '浦和');
    expect(ticket['場コード'], '56');
    expect(ticket['年'], 29);
    expect(ticket['回'], 6);
    expect(ticket['日'], 3);
    expect(ticket['レース'], 11);
    expect(LocalRaceUrlResolver.toWesternYear(29), 2017);

    final purchases = ticket['購入内容'] as List;
    expect(purchases, hasLength(1));
    final purchase = purchases.first as Map;
    expect(purchase['式別'], '馬番連単');
    expect(purchase['馬番'], [2, 4, 8]);
    expect(purchase['購入金額'], 200);
  });

  test(
    '浦和 馬番連単の開催URLを特定できる',
    () async {
      final ticket = parseHorseracingTicketQrLocal(_urawaExactaQr);
      final result = await LocalRaceUrlResolver.resolveDetailed(
        racecourseCode: '${ticket['場コード']}',
        venueName: '${ticket['開催場']}',
        year: ticket['年'] as int,
        round: ticket['回'] as int,
        day: ticket['日'] as int,
        race: ticket['レース'] as int,
      );

      expect(result.isSuccess, isTrue, reason: result.failureReason);
      expect(result.url, 'https://db.netkeiba.com/race/201742101811');
      expect(result.calendarYyyymmdd, '20171018');
      expect(result.raceDateLabel, '2017年10月18日');
    },
    tags: ['live'],
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

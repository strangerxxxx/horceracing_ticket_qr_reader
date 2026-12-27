import 'package:flutter_test/flutter_test.dart';
import 'package:horceracing_ticket_qr_reader/netkeiba_urls.dart';

void main() {
  test('raceIdFromDbUrl extracts id', () {
    expect(
      NetkeibaUrls.raceIdFromDbUrl(
        'https://db.netkeiba.com/race/202607030112',
      ),
      '202607030112',
    );
  });

  test('isJraRaceId uses jyo code 01-10', () {
    expect(NetkeibaUrls.isJraRaceId('202607030112'), isTrue);
    expect(NetkeibaUrls.isJraRaceId('202665010901'), isFalse);
  });

  test('displayUrls adds JRA result page from 2008', () {
    expect(
      NetkeibaUrls.displayUrls('https://db.netkeiba.com/race/202607030112'),
      [
        'https://db.netkeiba.com/race/202607030112',
        'https://race.netkeiba.com/race/result.html?race_id=202607030112',
      ],
    );
    expect(
      NetkeibaUrls.displayUrls('https://db.netkeiba.com/race/200707030112'),
      ['https://db.netkeiba.com/race/200707030112'],
    );
    expect(
      NetkeibaUrls.displayUrls('https://db.netkeiba.com/race/200807030112'),
      [
        'https://db.netkeiba.com/race/200807030112',
        'https://race.netkeiba.com/race/result.html?race_id=200807030112',
      ],
    );
  });

  test('displayUrls adds NAR result page from 2016', () {
    expect(
      NetkeibaUrls.displayUrls('https://db.netkeiba.com/race/202665010901'),
      [
        'https://db.netkeiba.com/race/202665010901',
        'https://nar.netkeiba.com/race/result.html?race_id=202665010901',
      ],
    );
    expect(
      NetkeibaUrls.displayUrls('https://db.netkeiba.com/race/201565010901'),
      ['https://db.netkeiba.com/race/201565010901'],
    );
    expect(
      NetkeibaUrls.displayUrls('https://db.netkeiba.com/race/201665010901'),
      [
        'https://db.netkeiba.com/race/201665010901',
        'https://nar.netkeiba.com/race/result.html?race_id=201665010901',
      ],
    );
  });

  test('odds URLs include race id and bet type', () {
    expect(
      NetkeibaUrls.jraOddsApiUrl('202606050811', type: '4'),
      'https://race.netkeiba.com/api/api_get_jra_odds.html'
      '?race_id=202606050811&type=4&action=init',
    );
    expect(
      NetkeibaUrls.narOddsFormUrl('202636122702', type: 'b7', jiku: 2),
      'https://nar.netkeiba.com/odds/odds_get_form.html'
      '?race_id=202636122702&type=b7&jiku=2',
    );
  });

  test('shutuba URLs include race id', () {
    expect(
      NetkeibaUrls.jraShutubaUrl('202606050811'),
      'https://race.netkeiba.com/race/shutuba.html?race_id=202606050811',
    );
    expect(
      NetkeibaUrls.narShutubaUrl('202636122705'),
      'https://nar.netkeiba.com/race/shutuba.html?race_id=202636122705',
    );
  });
}

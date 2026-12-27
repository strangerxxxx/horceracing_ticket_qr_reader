/// netkeiba のレース URL（DB / 中央結果 / 地方結果）を組み立てる。
class NetkeibaUrls {
  static final _dbRaceIdPattern = RegExp(
    r'db\.netkeiba\.com/race/(\d+)',
    caseSensitive: false,
  );

  static const dbRaceBase = 'https://db.netkeiba.com/race/';
  static const jraResultBase =
      'https://race.netkeiba.com/race/result.html?race_id=';
  static const narResultBase =
      'https://nar.netkeiba.com/race/result.html?race_id=';
  static const jraShutubaBase =
      'https://race.netkeiba.com/race/shutuba.html?race_id=';
  static const narShutubaBase =
      'https://nar.netkeiba.com/race/shutuba.html?race_id=';

  /// `https://db.netkeiba.com/race/{id}` から race_id を取り出す。
  static String? raceIdFromDbUrl(String url) =>
      _dbRaceIdPattern.firstMatch(url)?.group(1);

  static int? westernYearFromRaceId(String raceId) {
    if (raceId.length < 4) return null;
    return int.tryParse(raceId.substring(0, 4));
  }

  /// race_id の場コードが中央（01〜10）か。
  static bool isJraRaceId(String raceId) {
    if (raceId.length < 6) return false;
    final jyo = int.tryParse(raceId.substring(4, 6));
    return jyo != null && jyo >= 1 && jyo <= 10;
  }

  static String dbUrl(String raceId) => '$dbRaceBase$raceId';

  static String jraResultUrl(String raceId) => '$jraResultBase$raceId';

  static String narResultUrl(String raceId) => '$narResultBase$raceId';

  static String jraShutubaUrl(String raceId) => '$jraShutubaBase$raceId';

  static String narShutubaUrl(String raceId) => '$narShutubaBase$raceId';

  /// 中央競馬のオッズ JSON API。
  static String jraOddsApiUrl(String raceId, {required String type}) =>
      'https://race.netkeiba.com/api/api_get_jra_odds.html'
      '?race_id=$raceId&type=$type&action=init';

  /// 地方競馬のオッズ HTML（券種別）。
  static String narOddsFormUrl(
    String raceId, {
    required String type,
    int? jiku,
  }) {
    final buffer = StringBuffer(
      'https://nar.netkeiba.com/odds/odds_get_form.html'
      '?race_id=$raceId&type=$type',
    );
    if (jiku != null) {
      buffer.write('&jiku=$jiku');
    }
    return buffer.toString();
  }

  /// 地方 race_id（`YYYY + 場 + MMDD + RR`）から開催日を取り出す。中央は null。
  static DateTime? calendarDateFromRaceId(String raceId) {
    if (raceId.length < 12 || isJraRaceId(raceId)) return null;
    final y = int.tryParse(raceId.substring(0, 4));
    final month = int.tryParse(raceId.substring(6, 8));
    final day = int.tryParse(raceId.substring(8, 10));
    if (y == null || month == null || day == null) return null;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    return DateTime(y, month, day);
  }

  /// DB URL から地方開催日を取り出す。
  static DateTime? calendarDateFromDbUrl(String? url) {
    if (url == null || url.isEmpty) return null;
    final id = raceIdFromDbUrl(url);
    if (id == null) return null;
    return calendarDateFromRaceId(id);
  }
  /// 表示用 URL 一覧（先頭は常に DB。条件を満たせば結果ページも付ける）。
  ///
  /// - 中央・2008年以降: [race.netkeiba.com 結果](https://race.netkeiba.com/race/result.html?race_id=)
  /// - 地方・2016年以降: [nar.netkeiba.com 結果](https://nar.netkeiba.com/race/result.html?race_id=)
  static List<String> displayUrls(String dbUrl) {
    final raceId = raceIdFromDbUrl(dbUrl);
    if (raceId == null) return [dbUrl];

    final year = westernYearFromRaceId(raceId);
    if (year == null) return [dbUrl];

    final urls = <String>[dbUrl];
    if (isJraRaceId(raceId) && year >= 2008) {
      urls.add(jraResultUrl(raceId));
    }
    if (!isJraRaceId(raceId) && year >= 2016) {
      urls.add(narResultUrl(raceId));
    }
    return urls;
  }
}

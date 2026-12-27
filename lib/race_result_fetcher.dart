import 'bet_type.dart';
import 'http_fetch.dart';
import 'jra_official_result_fetcher.dart';
import 'netkeiba_html.dart';
import 'netkeiba_urls.dart';
import 'race_netkeiba_result_parser.dart';
import 'race_result.dart';
import 'race_result_cache.dart';

/// `race_table_01` のパース結果
class RaceTableInfo {
  final Map<int, String> horseNamesByNumber;
  final Map<int, int> frameByHorseNumber;
  final Set<int> refundedHorseNumbers;
  final int? fieldSize;

  const RaceTableInfo({
    this.horseNamesByNumber = const {},
    this.frameByHorseNumber = const {},
    this.refundedHorseNumbers = const {},
    this.fieldSize,
  });
}

/// レース名・開催日・発走時刻のパース結果
class RaceMetaInfo {
  final String? raceName;
  final String? raceDateLabel;

  /// 発走時刻（例: 15:40）
  final String? postTime;

  const RaceMetaInfo({this.raceName, this.raceDateLabel, this.postTime});
}

/// netkeiba DB のレース結果ページから払戻を取得する。
/// 中央競馬で DB に払戻が無い場合は JRA 公式サイトへフォールバックする。
class RaceResultFetcher {
  /// th の class → 式別名（netkeiba 表記）
  static const _betTypeByClass = {
    'tan': '単勝',
    'fuku': '複勝',
    'waku': '枠連',
    'wakutan': '枠単',
    'uren': '馬連',
    'wide': 'ワイド',
    'utan': '馬単',
    'sanfuku': '三連複',
    'santan': '三連単',
  };

  static Future<RaceResult> fetch(
    String url, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final cached = await RaceResultCache.read(url);
      if (cached != null) return cached;
    }

    RaceResult? dbResult;
    Object? dbError;
    try {
      dbResult = await _fetchNetkeibaDb(url);
      if (dbResult.hasResults) {
        return await _finalize(dbResult, url);
      }
    } catch (e) {
      dbError = e;
    }

    // 当日など DB 未掲載のときは race/nar.netkeiba の結果ページを使う
    RaceResult? liveResult;
    try {
      liveResult = await _fetchNetkeibaResultPage(url);
      if (liveResult != null && liveResult.hasResults) {
        final merged = _mergePreferringResults(dbResult, liveResult);
        return await _finalize(merged, url);
      }
    } catch (_) {
      // 結果ページ失敗時は JRA 公式または DB 結果へ進む
    }

    final raceId = NetkeibaUrls.raceIdFromDbUrl(url);
    RaceResult? jraResult;
    if (raceId != null && NetkeibaUrls.isJraRaceId(raceId)) {
      try {
        jraResult = await JraOfficialResultFetcher.fetchByRaceId(
          raceId,
          sourceUrl: url,
        );
        if (jraResult.hasResults) {
          final merged = _mergePreferringResults(
            liveResult ?? dbResult,
            jraResult,
          );
          return await _finalize(merged, url);
        }
      } catch (_) {
        // JRA 失敗時は DB / 結果ページ（または DB エラー）に戻す
      }
    }

    final fallback = _firstRecognized(liveResult, jraResult, dbResult);
    if (fallback != null) {
      return await _finalize(fallback, url);
    }

    if (dbError is HttpFetchException) throw dbError;
    if (dbError != null) {
      throw const HttpFetchException('レース結果の取得に失敗しました');
    }
    throw const HttpFetchException('レース結果の取得に失敗しました');
  }

  static Future<RaceResult> _fetchNetkeibaDb(String url) async {
    final response = await HttpFetch.get(Uri.parse(url));

    if (response.statusCode != 200) {
      throw HttpFetchException(
        'レース結果の取得に失敗しました（HTTP ${response.statusCode}）',
      );
    }

    // netkeiba はページにより UTF-8 / EUC-JP。
    final html = NetkeibaHtml.decode(response.bodyBytes);
    return parseHtml(html, url);
  }

  /// race.netkeiba / nar.netkeiba の結果ページ。DB 未掲載の当日結果向け。
  static Future<RaceResult?> _fetchNetkeibaResultPage(String dbUrl) async {
    final raceId = NetkeibaUrls.raceIdFromDbUrl(dbUrl);
    if (raceId == null) return null;
    final year = NetkeibaUrls.westernYearFromRaceId(raceId);
    if (year == null) return null;

    final String? resultUrl;
    if (NetkeibaUrls.isJraRaceId(raceId) && year >= 2008) {
      resultUrl = NetkeibaUrls.jraResultUrl(raceId);
    } else if (!NetkeibaUrls.isJraRaceId(raceId) && year >= 2016) {
      resultUrl = NetkeibaUrls.narResultUrl(raceId);
    } else {
      resultUrl = null;
    }
    if (resultUrl == null) return null;

    final response = await HttpFetch.get(Uri.parse(resultUrl));
    if (response.statusCode != 200) return null;
    final html = NetkeibaHtml.decode(response.bodyBytes);
    return RaceNetkeibaResultParser.parseHtml(html, dbUrl);
  }

  static RaceResult? _firstRecognized(
    RaceResult? live,
    RaceResult? jra,
    RaceResult? db,
  ) {
    for (final result in [live, jra, db]) {
      if (result == null) continue;
      if (result.layoutRecognized ||
          result.hasResults ||
          result.horseNamesByNumber.isNotEmpty ||
          (result.raceName != null && result.raceName!.isNotEmpty)) {
        return result;
      }
    }
    return live ?? jra ?? db;
  }

  /// DB にメタだけあり JRA に払戻がある場合など、双方を補完する
  static RaceResult _mergePreferringResults(
    RaceResult? primary,
    RaceResult fallback,
  ) {
    if (primary == null) return fallback;
    if (!fallback.hasResults) return primary;

    return RaceResult(
      url: primary.url,
      payoutsByBetType: fallback.payoutsByBetType.isNotEmpty
          ? fallback.payoutsByBetType
          : primary.payoutsByBetType,
      hasResults: fallback.hasResults || primary.hasResults,
      horseNamesByNumber: fallback.horseNamesByNumber.isNotEmpty
          ? fallback.horseNamesByNumber
          : primary.horseNamesByNumber,
      frameByHorseNumber: {
        ...primary.frameByHorseNumber,
        ...fallback.frameByHorseNumber,
      },
      refundedHorseNumbers: {
        ...primary.refundedHorseNumbers,
        ...fallback.refundedHorseNumbers,
      },
      fieldSize: fallback.fieldSize ?? primary.fieldSize,
      raceName: (fallback.raceName != null && fallback.raceName!.isNotEmpty)
          ? fallback.raceName
          : primary.raceName,
      raceDateLabel:
          (fallback.raceDateLabel != null && fallback.raceDateLabel!.isNotEmpty)
              ? fallback.raceDateLabel
              : primary.raceDateLabel,
      postTime: (fallback.postTime != null && fallback.postTime!.isNotEmpty)
          ? fallback.postTime
          : primary.postTime,
      layoutRecognized:
          fallback.layoutRecognized || primary.layoutRecognized,
    );
  }

  static Future<RaceResult> _finalize(RaceResult result, String url) async {
    var enriched = await _enrichRefunds(result, raceIdFromUrl: url);
    enriched = await _enrichShutuba(enriched, raceIdFromUrl: url);
    await _cacheQuietly(url, enriched);
    return enriched;
  }

  /// 結果未確定で枠番が無いとき、出馬表から枠・馬名・取消を補う
  static Future<RaceResult> _enrichShutuba(
    RaceResult result, {
    required String raceIdFromUrl,
  }) async {
    if (result.frameByHorseNumber.isNotEmpty) return result;

    final raceId = NetkeibaUrls.raceIdFromDbUrl(raceIdFromUrl);
    if (raceId == null) return result;
    final year = NetkeibaUrls.westernYearFromRaceId(raceId);
    if (year == null) return result;

    final String? shutubaUrl;
    if (NetkeibaUrls.isJraRaceId(raceId) && year >= 2008) {
      shutubaUrl = NetkeibaUrls.jraShutubaUrl(raceId);
    } else if (!NetkeibaUrls.isJraRaceId(raceId) && year >= 2016) {
      shutubaUrl = NetkeibaUrls.narShutubaUrl(raceId);
    } else {
      shutubaUrl = null;
    }
    if (shutubaUrl == null) return result;

    try {
      final response = await HttpFetch.get(Uri.parse(shutubaUrl));
      if (response.statusCode != 200) return result;
      final html = NetkeibaHtml.decode(response.bodyBytes);
      final table = RaceNetkeibaResultParser.parseShutubaTable(html);
      if (table.frameByHorseNumber.isEmpty &&
          table.horseNamesByNumber.isEmpty) {
        return result;
      }

      final meta = RaceNetkeibaResultParser.parseRaceMeta(html);
      return result.copyWith(
        horseNamesByNumber: {
          ...result.horseNamesByNumber,
          ...table.horseNamesByNumber,
        },
        frameByHorseNumber: {
          ...result.frameByHorseNumber,
          ...table.frameByHorseNumber,
        },
        refundedHorseNumbers: {
          ...result.refundedHorseNumbers,
          ...table.refundedHorseNumbers,
        },
        fieldSize: result.fieldSize ?? table.fieldSize,
        raceName: (result.raceName != null && result.raceName!.isNotEmpty)
            ? result.raceName
            : meta.raceName,
        raceDateLabel:
            (result.raceDateLabel != null && result.raceDateLabel!.isNotEmpty)
                ? result.raceDateLabel
                : meta.raceDateLabel,
        postTime: (result.postTime != null && result.postTime!.isNotEmpty)
            ? result.postTime
            : meta.postTime,
        layoutRecognized: result.layoutRecognized ||
            table.frameByHorseNumber.isNotEmpty,
      );
    } catch (_) {
      return result;
    }
  }

  /// race/nar.netkeiba から返還馬・発走時刻などを補完する
  static Future<RaceResult> _enrichRefunds(
    RaceResult result, {
    required String raceIdFromUrl,
  }) async {
    final needsRefunds = result.refundedHorseNumbers.isEmpty;
    final needsPostTime =
        result.postTime == null || result.postTime!.isEmpty;
    if (!needsRefunds && !needsPostTime) return result;

    final raceId = NetkeibaUrls.raceIdFromDbUrl(raceIdFromUrl);
    if (raceId == null) return result;

    final year = NetkeibaUrls.westernYearFromRaceId(raceId);
    if (year == null) return result;

    final String? resultUrl;
    if (NetkeibaUrls.isJraRaceId(raceId) && year >= 2008) {
      resultUrl = NetkeibaUrls.jraResultUrl(raceId);
    } else if (!NetkeibaUrls.isJraRaceId(raceId) && year >= 2016) {
      resultUrl = NetkeibaUrls.narResultUrl(raceId);
    } else {
      resultUrl = null;
    }
    if (resultUrl == null) return result;

    try {
      final response = await HttpFetch.get(Uri.parse(resultUrl));
      if (response.statusCode != 200) return result;
      final html = response.body;

      final refundParsed = needsRefunds
          ? RaceNetkeibaResultParser.parseRefundedHorses(html)
          : null;
      final postTime =
          needsPostTime ? RaceNetkeibaResultParser.parsePostTime(html) : null;

      final hasRefundUpdate =
          refundParsed != null && refundParsed.horses.isNotEmpty;
      final hasPostTimeUpdate = postTime != null && postTime.isNotEmpty;
      if (!hasRefundUpdate && !hasPostTimeUpdate) return result;

      return result.copyWith(
        refundedHorseNumbers: {
          ...result.refundedHorseNumbers,
          if (hasRefundUpdate) ...refundParsed.horses,
        },
        frameByHorseNumber: {
          ...result.frameByHorseNumber,
          if (hasRefundUpdate) ...refundParsed.frames,
        },
        horseNamesByNumber: {
          ...result.horseNamesByNumber,
          if (hasRefundUpdate) ...refundParsed.names,
        },
        postTime: hasPostTimeUpdate ? postTime : result.postTime,
      );
    } catch (_) {
      return result;
    }
  }

  static Future<void> _cacheQuietly(String url, RaceResult result) async {
    try {
      await RaceResultCache.write(url, result);
    } catch (_) {
      // キャッシュ失敗しても表示は続行する
    }
  }

  /// テスト・デバッグ用に公開
  static RaceResult parseHtml(String html, String url) {
    final table = parseRaceTable(html);
    final meta = parseRaceMeta(html);

    final hasTable = table.horseNamesByNumber.isNotEmpty;
    final hasMeta = (meta.raceName != null && meta.raceName!.isNotEmpty) ||
        (meta.raceDateLabel != null && meta.raceDateLabel!.isNotEmpty);
    final payBlockMatch = RegExp(
      r'class="pay_block"[\s\S]*?</dl>',
      caseSensitive: false,
    ).firstMatch(html);
    final hasPayBlock = payBlockMatch != null;
    final looksLikeDbRacePage = html.contains('class="racedata') ||
        html.contains('class="smalltxt"');
    final layoutRecognized =
        hasTable || hasMeta || hasPayBlock || looksLikeDbRacePage;

    if (!hasPayBlock) {
      return RaceResult(
        url: url,
        payoutsByBetType: const {},
        hasResults: false,
        horseNamesByNumber: table.horseNamesByNumber,
        frameByHorseNumber: table.frameByHorseNumber,
        refundedHorseNumbers: table.refundedHorseNumbers,
        fieldSize: table.fieldSize,
        raceName: meta.raceName,
        raceDateLabel: meta.raceDateLabel,
        postTime: meta.postTime,
        layoutRecognized: layoutRecognized,
      );
    }

    final payBlock = payBlockMatch.group(0)!;
    final payoutsByBetType = <String, List<PayoutEntry>>{};

    final rowPattern = RegExp(
      r'<tr>\s*<th[^>]*class="([^"]+)"[^>]*>[\s\S]*?</th>\s*'
      r'<td[^>]*>([\s\S]*?)</td>\s*'
      r'<td[^>]*>([\s\S]*?)</td>',
      caseSensitive: false,
    );

    for (final match in rowPattern.allMatches(payBlock)) {
      final className = match.group(1)!.split(RegExp(r'\s+')).first;
      final betType = _betTypeByClass[className];
      if (betType == null) continue;

      final comboCells = _splitBr(match.group(2)!);
      final payoutCells = _splitBr(match.group(3)!);

      final entries = <PayoutEntry>[];
      for (var i = 0; i < comboCells.length; i++) {
        final rawLabel = _normalizeSpaces(comboCells[i]);
        if (rawLabel.isEmpty) continue;
        final payoutText = i < payoutCells.length ? payoutCells[i] : '';
        final payout = _parseYen(payoutText);
        if (payout <= 0) continue;

        final key = normalizeCombinationKey(rawLabel, betType);
        if (key.isEmpty) continue;

        entries.add(
          PayoutEntry(
            combinationKey: key,
            combinationLabel: formatCombinationLabel(key, betType),
            payoutPer100Yen: payout,
          ),
        );
      }

      if (entries.isNotEmpty) {
        payoutsByBetType[betType] = entries;
      }
    }

    // pay_block はあるのに式別を1件も読めない → レイアウト変化の可能性
    final recognized = layoutRecognized &&
        (payoutsByBetType.isNotEmpty || hasTable || hasMeta);

    return RaceResult(
      url: url,
      payoutsByBetType: payoutsByBetType,
      hasResults: payoutsByBetType.isNotEmpty,
      horseNamesByNumber: table.horseNamesByNumber,
      frameByHorseNumber: table.frameByHorseNumber,
      refundedHorseNumbers: table.refundedHorseNumbers,
      fieldSize: table.fieldSize,
      raceName: meta.raceName,
      raceDateLabel: meta.raceDateLabel,
      postTime: meta.postTime,
      layoutRecognized: recognized || payoutsByBetType.isNotEmpty,
    );
  }

  /// レース名・開催年月日を読む
  static RaceMetaInfo parseRaceMeta(String html) {
    String? raceName;
    final nameMatch = RegExp(
      r'class="racedata[^"]*"[\s\S]*?<dd>[\s\S]*?<h1>([\s\S]*?)</h1>',
      caseSensitive: false,
    ).firstMatch(html);
    if (nameMatch != null) {
      final name = _normalizeSpaces(
        _stripTags(nameMatch.group(1)!.replaceAll(RegExp(r'<!--[\s\S]*?-->'), '')),
      );
      if (name.isNotEmpty) raceName = name;
    }

    String? raceDateLabel;
    final smallMatch = RegExp(
      r'class="smalltxt"[^>]*>([\s\S]*?)</p>',
      caseSensitive: false,
    ).firstMatch(html);
    if (smallMatch != null) {
      final small = _normalizeSpaces(
        _stripTags(
          smallMatch
              .group(1)!
              .replaceAll('&nbsp;', ' ')
              .replaceAll(RegExp(r'&#\d+;'), ' '),
        ),
      );
      final dateMatch = RegExp(r'(\d{4})年(\d{1,2})月(\d{1,2})日').firstMatch(small);
      if (dateMatch != null) {
        final y = int.parse(dateMatch.group(1)!);
        final m = int.parse(dateMatch.group(2)!);
        final d = int.parse(dateMatch.group(3)!);
        // DB 未掲載のダミーページは 1970年01月01日 になる
        if (!(y == 1970 && m == 1 && d == 1)) {
          raceDateLabel = '$y年$m月$d日';
        }
      }
    }

    return RaceMetaInfo(
      raceName: raceName,
      raceDateLabel: raceDateLabel,
      postTime: parsePostTime(html),
    );
  }

  /// db.netkeiba の「発走 : 17:40」（地方・中央とも racedata 内）
  static String? parsePostTime(String html) {
    final match = RegExp(
      r'発走\s*[:：]\s*(\d{1,2})\s*:\s*(\d{2})',
    ).firstMatch(html);
    if (match == null) return null;
    final h = int.tryParse(match.group(1)!);
    final m = int.tryParse(match.group(2)!);
    if (h == null || m == null) return null;
    if (h > 23 || m > 59) return null;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  /// `race_table_01` から馬番・枠番・馬名・返還対象を読む
  static RaceTableInfo parseRaceTable(String html) {
    final tableMatch = RegExp(
      r'class="race_table_01[^"]*"[\s\S]*?</table>',
      caseSensitive: false,
    ).firstMatch(html);
    if (tableMatch == null) return const RaceTableInfo();

    final names = <int, String>{};
    final frames = <int, int>{};
    final refunded = <int>{};
    final rowPattern = RegExp(r'<tr>([\s\S]*?)</tr>', caseSensitive: false);

    for (final rowMatch in rowPattern.allMatches(tableMatch.group(0)!)) {
      final row = rowMatch.group(1)!;
      final nameMatch = RegExp(
        // 相対 (/horse/…) と絶対 (https://db.netkeiba.com/horse/…) の両方に対応
        r'<a[^>]*href="[^"]*/horse/\d+/?[^"]*"[^>]*>([^<]+)</a>',
        caseSensitive: false,
      ).firstMatch(row);
      if (nameMatch == null) continue;

      final tds = RegExp(r'<td[^>]*>([\s\S]*?)</td>', caseSensitive: false)
          .allMatches(row)
          .map((m) => _normalizeSpaces(_stripTags(m.group(1)!)))
          .toList();
      // 着順 / 枠番 / 馬番 / 馬名 ...
      if (tds.length < 3) continue;
      final placeText = tds[0];
      final frame = int.tryParse(tds[1]);
      final number = int.tryParse(tds[2]);
      if (number == null || number <= 0) continue;

      final name = _normalizeSpaces(nameMatch.group(1)!);
      if (name.isNotEmpty) {
        names[number] = name;
      }
      if (frame != null && frame >= 1 && frame <= 8) {
        frames[number] = frame;
      }
      if (placeText.contains('取消') || placeText.contains('除外')) {
        refunded.add(number);
      }
    }

    final fieldSize = names.isEmpty
        ? null
        : names.keys.reduce((a, b) => a > b ? a : b);

    return RaceTableInfo(
      horseNamesByNumber: names,
      frameByHorseNumber: frames,
      refundedHorseNumbers: refunded,
      fieldSize: fieldSize,
    );
  }

  /// 後方互換: 馬番→馬名のみ
  static Map<int, String> parseHorseNames(String html) =>
      parseRaceTable(html).horseNamesByNumber;

  /// 表示文字列を照合用キーに正規化する
  static String normalizeCombinationKey(String raw, String betType) {
    // Shift_JIS 由来の区切り文字が壊れても、数字列は残るのでそれを使う
    final numbers = RegExp(r'\d+')
        .allMatches(raw)
        .map((m) => int.parse(m.group(0)!).toString())
        .toList();
    if (numbers.isEmpty) return '';

    final ordered = isOrderedBetType(betType);
    if (ordered) {
      return numbers.join('>');
    }

    final sorted = [...numbers]
      ..sort((a, b) => int.parse(a).compareTo(int.parse(b)));
    return sorted.join('-');
  }

  static String keyFromNumbers(List<int> numbers, {required bool ordered}) {
    if (ordered) {
      return numbers.map((n) => n.toString()).join('>');
    }
    final sorted = [...numbers]..sort();
    return sorted.map((n) => n.toString()).join('-');
  }

  /// 照合キーから表示用ラベルを作る（文字化けしない区切り文字を使う）
  static String formatCombinationLabel(String key, String betType) {
    final ordered = isOrderedBetType(betType);
    if (ordered) {
      return key.split('>').join(' → ');
    }
    return key.split('-').join(' - ');
  }

  static List<String> _splitBr(String html) {
    return html
        .split(RegExp(r'<br\s*/?>', caseSensitive: false))
        .map(_stripTags)
        .map(_normalizeSpaces)
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static String _stripTags(String s) =>
      s.replaceAll(RegExp(r'<[^>]+>'), '').trim();

  static String _normalizeSpaces(String s) =>
      s.replaceAll(RegExp(r'\s+'), ' ').trim();

  static int _parseYen(String text) {
    final digits = text.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.isEmpty) return 0;
    return int.tryParse(digits) ?? 0;
  }
}

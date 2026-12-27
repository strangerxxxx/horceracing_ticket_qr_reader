import 'dart:convert';

import 'bet_type.dart';
import 'http_fetch.dart';
import 'netkeiba_html.dart';
import 'netkeiba_urls.dart';
import 'race_odds.dart';
import 'race_result_fetcher.dart';

/// netkeiba から現在オッズを取得する。
///
/// - 中央: `race.netkeiba.com` の JSON API
/// - 地方: `nar.netkeiba.com` のオッズ HTML
class RaceOddsFetcher {
  static const _cacheTtl = Duration(seconds: 60);

  static final _cache = <String, ({RaceOdds odds, DateTime cachedAt})>{};

  /// テスト用にキャッシュを空にする
  static void debugClearCache() => _cache.clear();

  /// [raceUrl] は `https://db.netkeiba.com/race/{id}` 形式。
  /// [betTypes] は購入した式別（正規化前でも可）。
  /// [combinationsByBetType] は地方の三連複・三連単で軸ページを絞るために使う。
  static Future<RaceOdds> fetch({
    required String raceUrl,
    required Iterable<String> betTypes,
    Map<String, Set<String>> combinationsByBetType = const {},
    bool forceRefresh = false,
  }) async {
    final raceId = NetkeibaUrls.raceIdFromDbUrl(raceUrl);
    if (raceId == null) {
      throw const HttpFetchException('レースIDを特定できませんでした');
    }

    final normalizedTypes = {
      for (final type in betTypes)
        if (type.trim().isNotEmpty) normalizeBetType(type),
    };
    if (normalizedTypes.isEmpty) {
      return RaceOdds(raceId: raceId, byBetType: const {});
    }

    if (NetkeibaUrls.isJraRaceId(raceId)) {
      return _fetchJra(
        raceId: raceId,
        betTypes: normalizedTypes,
        forceRefresh: forceRefresh,
      );
    }
    return _fetchNar(
      raceId: raceId,
      betTypes: normalizedTypes,
      combinationsByBetType: combinationsByBetType,
      forceRefresh: forceRefresh,
    );
  }

  static Future<RaceOdds> _fetchJra({
    required String raceId,
    required Set<String> betTypes,
    required bool forceRefresh,
  }) async {
    final apiTypes = <String>{
      for (final betType in betTypes)
        if (_jraApiType(betType) != null) _jraApiType(betType)!,
    };

    var merged = RaceOdds(raceId: raceId, byBetType: const {});
    Object? lastError;
    for (final apiType in apiTypes) {
      try {
        final odds = await _fetchJraType(
          raceId: raceId,
          apiType: apiType,
          forceRefresh: forceRefresh,
        );
        merged = merged.merge(odds);
      } catch (e) {
        lastError = e;
      }
    }

    if (merged.isEmpty && lastError != null) {
      if (lastError is HttpFetchException) throw lastError;
      throw const HttpFetchException('オッズの取得に失敗しました');
    }
    return merged;
  }

  static Future<RaceOdds> _fetchJraType({
    required String raceId,
    required String apiType,
    required bool forceRefresh,
  }) async {
    final cacheKey = 'jra|$raceId|$apiType';
    if (!forceRefresh) {
      final cached = _readCache(cacheKey);
      if (cached != null) return cached;
    }

    final uri = Uri.parse(NetkeibaUrls.jraOddsApiUrl(raceId, type: apiType));
    final response = await HttpFetch.get(uri);
    if (response.statusCode != 200) {
      throw HttpFetchException(
        'オッズの取得に失敗しました（HTTP ${response.statusCode}）',
      );
    }

    final parsed = parseJraJson(
      utf8.decode(response.bodyBytes),
      raceId: raceId,
    );
    _writeCache(cacheKey, parsed);
    return parsed;
  }

  static Future<RaceOdds> _fetchNar({
    required String raceId,
    required Set<String> betTypes,
    required Map<String, Set<String>> combinationsByBetType,
    required bool forceRefresh,
  }) async {
    var merged = RaceOdds(raceId: raceId, byBetType: const {});
    Object? lastError;

    final narTypes = <String>{
      for (final betType in betTypes)
        if (_narFormType(betType) != null) _narFormType(betType)!,
    };

    for (final formType in narTypes) {
      try {
        if (formType == 'b1') {
          final odds = await _fetchNarHtml(
            raceId: raceId,
            formType: 'b1',
            cacheSuffix: 'b1',
            forceRefresh: forceRefresh,
            parse: parseNarTanFukuHtml,
          );
          merged = merged.merge(odds);
          continue;
        }

        if (formType == 'b7' || formType == 'b8') {
          final betType = formType == 'b7' ? '三連複' : '三連単';
          final keys = combinationsByBetType[betType] ?? const <String>{};
          final jikus = narJikuHorses(betType, keys);
          if (jikus.isEmpty) {
            final odds = await _fetchNarHtml(
              raceId: raceId,
              formType: formType,
              cacheSuffix: formType,
              forceRefresh: forceRefresh,
              parse: (html, {required raceId}) => parseNarCombinationHtml(
                html,
                raceId: raceId,
                betType: betType,
              ),
            );
            merged = merged.merge(odds);
            continue;
          }

          for (final jiku in jikus) {
            final odds = await _fetchNarHtml(
              raceId: raceId,
              formType: formType,
              jiku: jiku,
              cacheSuffix: '$formType|$jiku',
              forceRefresh: forceRefresh,
              parse: (html, {required raceId}) => parseNarCombinationHtml(
                html,
                raceId: raceId,
                betType: betType,
              ),
            );
            merged = merged.merge(odds);
          }
          continue;
        }

        final betType = _narBetType(formType);
        if (betType == null) continue;
        final odds = await _fetchNarHtml(
          raceId: raceId,
          formType: formType,
          cacheSuffix: formType,
          forceRefresh: forceRefresh,
          parse: (html, {required raceId}) => parseNarCombinationHtml(
            html,
            raceId: raceId,
            betType: betType,
          ),
        );
        merged = merged.merge(odds);
      } catch (e) {
        lastError = e;
      }
    }

    if (merged.isEmpty && lastError != null) {
      if (lastError is HttpFetchException) throw lastError;
      throw const HttpFetchException('オッズの取得に失敗しました');
    }
    return merged;
  }

  static Future<RaceOdds> _fetchNarHtml({
    required String raceId,
    required String formType,
    required String cacheSuffix,
    required bool forceRefresh,
    required RaceOdds Function(String html, {required String raceId}) parse,
    int? jiku,
  }) async {
    final cacheKey = 'nar|$raceId|$cacheSuffix';
    if (!forceRefresh) {
      final cached = _readCache(cacheKey);
      if (cached != null) return cached;
    }

    final uri = Uri.parse(
      NetkeibaUrls.narOddsFormUrl(raceId, type: formType, jiku: jiku),
    );
    final response = await HttpFetch.get(uri);
    if (response.statusCode != 200) {
      throw HttpFetchException(
        'オッズの取得に失敗しました（HTTP ${response.statusCode}）',
      );
    }

    final html = NetkeibaHtml.decode(response.bodyBytes);
    final parsed = parse(html, raceId: raceId);
    _writeCache(cacheKey, parsed);
    return parsed;
  }

  /// 中央 JSON をパースする（テスト用に公開）
  static RaceOdds parseJraJson(String jsonText, {required String raceId}) {
    final decoded = jsonDecode(jsonText);
    if (decoded is! Map) {
      throw const HttpFetchException('オッズの形式を解釈できませんでした');
    }
    final data = decoded['data'];
    if (data is! Map) {
      return RaceOdds(raceId: raceId, byBetType: const {});
    }
    final oddsRaw = data['odds'];
    if (oddsRaw is! Map) {
      return RaceOdds(
        raceId: raceId,
        byBetType: const {},
        updatedAtLabel: data['official_datetime']?.toString(),
      );
    }

    final byBetType = <String, Map<String, OddsQuote>>{};
    for (final entry in oddsRaw.entries) {
      final apiType = entry.key.toString();
      final quotes = entry.value;
      if (quotes is! Map) continue;

      if (apiType == '1') {
        byBetType['単勝'] = _parseJraQuoteMap(
          quotes,
          betType: '単勝',
          range: false,
        );
        continue;
      }
      if (apiType == '2') {
        byBetType['複勝'] = _parseJraQuoteMap(
          quotes,
          betType: '複勝',
          range: true,
        );
        continue;
      }

      final betType = _jraBetType(apiType);
      if (betType == null) continue;
      byBetType[betType] = _parseJraQuoteMap(
        quotes,
        betType: betType,
        range: betType == 'ワイド',
      );
    }

    return RaceOdds(
      raceId: raceId,
      byBetType: byBetType,
      updatedAtLabel: data['official_datetime']?.toString(),
    );
  }

  static Map<String, OddsQuote> _parseJraQuoteMap(
    Map quotes, {
    required String betType,
    required bool range,
  }) {
    final result = <String, OddsQuote>{};
    for (final entry in quotes.entries) {
      final key = _jraCombinationKey(entry.key.toString(), betType);
      if (key.isEmpty) continue;
      final quote = _quoteFromJraValue(entry.value, range: range);
      if (quote == null) continue;
      result[key] = quote;
    }
    return result;
  }

  static OddsQuote? _quoteFromJraValue(dynamic value, {required bool range}) {
    if (value is! List || value.isEmpty) return null;
    final low = parseOddsNumber(value[0]?.toString() ?? '');
    if (low == null) return null;
    if (!range) return OddsQuote.single(low);
    final high = value.length > 1
        ? parseOddsNumber(value[1]?.toString() ?? '')
        : null;
    return OddsQuote(low: low, high: high ?? low);
  }

  static String _jraCombinationKey(String raw, String betType) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return '';

    final numbers = <int>[];
    if (betType == '単勝' || betType == '複勝') {
      final n = int.tryParse(digits);
      return n == null || n <= 0 ? '' : n.toString();
    }

    if (digits.length.isOdd) return '';
    for (var i = 0; i < digits.length; i += 2) {
      final n = int.tryParse(digits.substring(i, i + 2));
      if (n == null || n <= 0) return '';
      numbers.add(n);
    }
    if (numbers.isEmpty) return '';
    return RaceResultFetcher.keyFromNumbers(
      numbers,
      ordered: isOrderedBetType(betType),
    );
  }

  /// 地方の単勝・複勝 HTML
  static RaceOdds parseNarTanFukuHtml(String html, {required String raceId}) {
    return RaceOdds(
      raceId: raceId,
      byBetType: {
        '単勝': _parseNarHorseOddsBlock(
          html,
          blockId: 'odds_tan_block',
          checkboxPrefix: 'chk_b1_',
          range: false,
        ),
        '複勝': _parseNarHorseOddsBlock(
          html,
          blockId: 'odds_fuku_block',
          checkboxPrefix: 'chk_b2_',
          range: true,
        ),
      },
    );
  }

  static Map<String, OddsQuote> _parseNarHorseOddsBlock(
    String html, {
    required String blockId,
    required String checkboxPrefix,
    required bool range,
  }) {
    final block = _extractBlock(html, blockId);
    if (block == null) return {};

    final result = <String, OddsQuote>{};
    final rowPattern = RegExp(r'<tr>([\s\S]*?)</tr>', caseSensitive: false);
    for (final rowMatch in rowPattern.allMatches(block)) {
      final row = rowMatch.group(1)!;
      final horseMatch = RegExp(
        '$checkboxPrefix(\\d+)',
      ).firstMatch(row);
      if (horseMatch == null) continue;
      final horse = int.tryParse(horseMatch.group(1)!);
      if (horse == null || horse <= 0) continue;
      if (row.contains('取消') || row.contains('除外')) continue;

      final oddsMatch = RegExp(
        r'class="Odds[^"]*"[^>]*>\s*(?:<span[^>]*>)?\s*([^<]+)',
        caseSensitive: false,
      ).firstMatch(row);
      if (oddsMatch == null) continue;
      final quote = parseOddsQuote(oddsMatch.group(1)!, range: range);
      if (quote == null) continue;
      result[horse.toString()] = quote;
    }
    return result;
  }

  /// 地方の組合せオッズ HTML
  static RaceOdds parseNarCombinationHtml(
    String html, {
    required String raceId,
    required String betType,
  }) {
    final normalized = normalizeBetType(betType);
    final quotes = <String, OddsQuote>{};
    final pattern = RegExp(
      r'class="Odds"[^>]*cart-item="[^"]+_c0_([0-9_]+)"[^>]*>\s*([^<\n]+)',
      caseSensitive: false,
    );
    final range = normalized == 'ワイド';

    for (final match in pattern.allMatches(html)) {
      final numbers = match
          .group(1)!
          .split('_')
          .map(int.tryParse)
          .whereType<int>()
          .where((n) => n > 0)
          .toList();
      if (numbers.isEmpty) continue;
      final quote = parseOddsQuote(match.group(2)!, range: range);
      if (quote == null) continue;
      final key = RaceResultFetcher.keyFromNumbers(
        numbers,
        ordered: isOrderedBetType(normalized),
      );
      quotes[key] = quote;
    }

    return RaceOdds(
      raceId: raceId,
      byBetType: {normalized: quotes},
    );
  }

  /// 地方の三連複・三連単で取得すべき軸
  static Set<int> narJikuHorses(String betType, Set<String> combinationKeys) {
    final normalized = normalizeBetType(betType);
    final horses = <int>{};
    for (final key in combinationKeys) {
      final numbers = combinationKeyNumbers(key);
      if (numbers.isEmpty) continue;
      if (normalized == '三連単') {
        horses.add(numbers.first);
      } else if (normalized == '三連複') {
        horses.add(numbers.reduce((a, b) => a < b ? a : b));
      }
    }
    return horses;
  }

  static OddsQuote? parseOddsQuote(String raw, {required bool range}) {
    final text = raw.replaceAll(',', '').trim();
    if (text.isEmpty) return null;
    if (text.contains('取消') || text.contains('除外')) return null;
    if (RegExp(r'^[-−ー]+').hasMatch(text) && !text.contains('.')) {
      return null;
    }

    if (range || text.contains('-') || text.contains('−')) {
      final parts = text.split(RegExp(r'\s*[-−]\s*'));
      if (parts.length >= 2) {
        final low = parseOddsNumber(parts[0]);
        final high = parseOddsNumber(parts[1]);
        if (low == null) return null;
        return OddsQuote(low: low, high: high ?? low);
      }
    }

    final value = parseOddsNumber(text);
    if (value == null) return null;
    return OddsQuote.single(value);
  }

  static double? parseOddsNumber(String raw) {
    final text = raw.replaceAll(',', '').trim();
    if (text.isEmpty) return null;
    final value = double.tryParse(text);
    if (value == null || value <= 0) return null;
    return value;
  }

  static String? _extractBlock(String html, String blockId) {
    final start = RegExp(
      'id\\s*=\\s*"$blockId"',
      caseSensitive: false,
    ).firstMatch(html);
    if (start == null) return null;
    final from = start.start;
    final next = RegExp(
      r'id\s*=\s*"odds_[^"]+_block"',
      caseSensitive: false,
    ).allMatches(html).where((m) => m.start > from).toList();
    final to = next.isEmpty ? html.length : next.first.start;
    return html.substring(from, to);
  }

  static String? _jraApiType(String betType) {
    switch (normalizeBetType(betType)) {
      case '単勝':
      case '複勝':
        return '1';
      case '枠連':
        return '3';
      case '馬連':
        return '4';
      case 'ワイド':
        return '5';
      case '馬単':
        return '6';
      case '三連複':
        return '7';
      case '三連単':
        return '8';
      default:
        return null;
    }
  }

  static String? _jraBetType(String apiType) {
    switch (apiType) {
      case '3':
        return '枠連';
      case '4':
        return '馬連';
      case '5':
        return 'ワイド';
      case '6':
        return '馬単';
      case '7':
        return '三連複';
      case '8':
        return '三連単';
      default:
        return null;
    }
  }

  static String? _narFormType(String betType) {
    switch (normalizeBetType(betType)) {
      case '単勝':
      case '複勝':
        return 'b1';
      case '枠連':
        return 'b3';
      case '馬連':
        return 'b4';
      case 'ワイド':
        return 'b5';
      case '馬単':
        return 'b6';
      case '三連複':
        return 'b7';
      case '三連単':
        return 'b8';
      case '枠単':
        return 'b9';
      default:
        return null;
    }
  }

  static String? _narBetType(String formType) {
    switch (formType) {
      case 'b3':
        return '枠連';
      case 'b4':
        return '馬連';
      case 'b5':
        return 'ワイド';
      case 'b6':
        return '馬単';
      case 'b9':
        return '枠単';
      default:
        return null;
    }
  }

  static RaceOdds? _readCache(String key) {
    final cached = _cache[key];
    if (cached == null) return null;
    if (DateTime.now().difference(cached.cachedAt) >= _cacheTtl) {
      _cache.remove(key);
      return null;
    }
    return cached.odds;
  }

  static void _writeCache(String key, RaceOdds odds) {
    _cache[key] = (odds: odds, cachedAt: DateTime.now());
  }
}

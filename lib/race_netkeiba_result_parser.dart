import 'bet_type.dart';
import 'race_result.dart';

/// race.netkeiba.com / nar.netkeiba.com の結果HTMLから払戻・馬名・返還馬などを読む。
///
/// 中央と地方で馬番セルの class が異なる:
/// - 中央: `Num WakuN`（枠）+ `Num Txt_C`（馬番）
/// - 地方: `Num WakuN`（枠）+ `Num Waku`（馬番・数字なし）
class RaceNetkeibaResultParser {
  static const _betTypeByClass = {
    'Tansho': '単勝',
    'Fukusho': '複勝',
    'Wakuren': '枠連',
    'Wakutan': '枠単',
    'Umaren': '馬連',
    'Wide': 'ワイド',
    'Umatan': '馬単',
    'Fuku3': '三連複',
    'Tan3': '三連単',
  };

  /// 出馬表から枠番・馬番・馬名・取消を読む。結果未確定レース向け。
  static ({
    Map<int, String> horseNamesByNumber,
    Map<int, int> frameByHorseNumber,
    Set<int> refundedHorseNumbers,
    int? fieldSize,
  }) parseShutubaTable(String html) {
    final names = <int, String>{};
    final frames = <int, int>{};
    final refunded = <int>{};

    final rowPattern = RegExp(
      r'<tr[^>]*class="[^"]*HorseList[^"]*"[^>]*>([\s\S]*?)</tr>',
      caseSensitive: false,
    );
    for (final rowMatch in rowPattern.allMatches(html)) {
      final full = rowMatch.group(0)!;
      final row = rowMatch.group(1)!;
      final uma = RegExp(
        r'class="Umaban\d+[^"]*"[^>]*>\s*(\d+)\s*<',
        caseSensitive: false,
      ).firstMatch(row);
      if (uma == null) continue;
      final number = int.tryParse(uma.group(1)!);
      if (number == null || number <= 0) continue;

      final waku = RegExp(
        r'class="Waku(\d+)',
        caseSensitive: false,
      ).firstMatch(row);
      final frame = waku == null ? null : int.tryParse(waku.group(1)!);
      if (frame != null && frame >= 1 && frame <= 8) {
        frames[number] = frame;
      }

      final name = _parseShutubaHorseName(row);
      if (name != null) names[number] = name;

      if (_isShutubaRefundRow(full, row)) {
        refunded.add(number);
      }
    }

    final fieldSize =
        names.isEmpty && frames.isEmpty
            ? null
            : [
                ...names.keys,
                ...frames.keys,
              ].reduce((a, b) => a > b ? a : b);
    return (
      horseNamesByNumber: names,
      frameByHorseNumber: frames,
      refundedHorseNumbers: refunded,
      fieldSize: fieldSize,
    );
  }

  /// 出馬表の取消・除外。メモ削除ボタンの Cancel_Btn は対象外。
  static bool _isShutubaRefundRow(String fullRow, String row) {
    final trClass = RegExp(
          r'^<tr[^>]*class="([^"]*)"',
          caseSensitive: false,
        ).firstMatch(fullRow)?.group(1) ??
        '';
    if (RegExp(
      r'(^|\s)(Cancel|Torikeshi)(\s|$)',
      caseSensitive: false,
    ).hasMatch(trClass)) {
      return true;
    }
    if (RegExp(r'Cancel_Txt', caseSensitive: false).hasMatch(row)) {
      return true;
    }
    return row.contains('取消') || row.contains('除外');
  }

  static String? _parseShutubaHorseName(String row) {
    final link = RegExp(
      r'class="HorseName"[^>]*>\s*<a[^>]*>([^<]+)',
      caseSensitive: false,
    ).firstMatch(row);
    if (link != null) {
      final name = link.group(1)!.trim();
      if (name.isNotEmpty) return name;
    }
    return _parseHorseName(row);
  }

  /// 結果ページ全体を [RaceResult] にする。[url] はキャッシュキー（通常は DB URL）。
  static RaceResult parseHtml(String html, String url) {
    final table = parseRaceTable(html);
    final meta = parseRaceMeta(html);
    final payoutsByBetType = parsePayouts(html);
    final refunded = {
      ...table.refundedHorseNumbers,
      ...parseRefundedHorses(html).horses,
    };

    final hasTable = table.horseNamesByNumber.isNotEmpty;
    final hasMeta = (meta.raceName != null && meta.raceName!.isNotEmpty) ||
        (meta.raceDateLabel != null && meta.raceDateLabel!.isNotEmpty);
    final hasPayTable = RegExp(
      r'class="[^"]*Payout_Detail_Table[^"]*"',
      caseSensitive: false,
    ).hasMatch(html);
    final layoutRecognized = hasTable ||
        hasMeta ||
        hasPayTable ||
        payoutsByBetType.isNotEmpty ||
        html.contains('RaceData01');

    return RaceResult(
      url: url,
      payoutsByBetType: payoutsByBetType,
      hasResults: payoutsByBetType.isNotEmpty,
      horseNamesByNumber: table.horseNamesByNumber,
      frameByHorseNumber: table.frameByHorseNumber,
      refundedHorseNumbers: refunded,
      fieldSize: table.fieldSize,
      raceName: meta.raceName,
      raceDateLabel: meta.raceDateLabel,
      postTime: meta.postTime,
      layoutRecognized: layoutRecognized,
    );
  }

  static ({
    Map<int, String> horseNamesByNumber,
    Map<int, int> frameByHorseNumber,
    Set<int> refundedHorseNumbers,
    int? fieldSize,
  }) parseRaceTable(String html) {
    final names = <int, String>{};
    final frames = <int, int>{};
    final refunded = <int>{};

    final rowPattern = RegExp(
      r'<tr[^>]*>([\s\S]*?)</tr>',
      caseSensitive: false,
    );
    for (final rowMatch in rowPattern.allMatches(html)) {
      final full = rowMatch.group(0)!;
      final row = rowMatch.group(1)!;
      final number = _parseHorseNumber(row);
      if (number == null || number <= 0) continue;

      final name = _parseHorseName(row);
      if (name != null) names[number] = name;

      final frame = _parseFrame(row);
      if (frame != null) frames[number] = frame;

      if (_isRefundRow(full, row)) refunded.add(number);
    }

    final fieldSize =
        names.isEmpty ? null : names.keys.reduce((a, b) => a > b ? a : b);
    return (
      horseNamesByNumber: names,
      frameByHorseNumber: frames,
      refundedHorseNumbers: refunded,
      fieldSize: fieldSize,
    );
  }

  static ({String? raceName, String? raceDateLabel, String? postTime})
      parseRaceMeta(String html) {
    String? raceName;
    final nameMatch = RegExp(
      r'class="RaceName"[^>]*>([\s\S]*?)</(?:h1|div)>',
      caseSensitive: false,
    ).firstMatch(html);
    if (nameMatch != null) {
      final name = _normalizeSpaces(_stripTags(nameMatch.group(1)!));
      if (name.isNotEmpty) raceName = name;
    }

    String? raceDateLabel;
    final dateMatch =
        RegExp(r'(\d{4})年(\d{1,2})月(\d{1,2})日').firstMatch(html);
    if (dateMatch != null) {
      final y = int.parse(dateMatch.group(1)!);
      final m = int.parse(dateMatch.group(2)!);
      final d = int.parse(dateMatch.group(3)!);
      if (!(y == 1970 && m == 1 && d == 1)) {
        raceDateLabel = '$y年$m月$d日';
      }
    }

    return (
      raceName: raceName,
      raceDateLabel: raceDateLabel,
      postTime: parsePostTime(html),
    );
  }

  static Map<String, List<PayoutEntry>> parsePayouts(String html) {
    final payoutsByBetType = <String, List<PayoutEntry>>{};
    final rowPattern = RegExp(
      r'<tr[^>]*class="([^"]+)"[^>]*>([\s\S]*?)</tr>',
      caseSensitive: false,
    );
    final resultCell = RegExp(
      r'<td[^>]*class="[^"]*Result[^"]*"[^>]*>([\s\S]*?)</td>',
      caseSensitive: false,
    );
    final payoutCell = RegExp(
      r'<td[^>]*class="[^"]*Payout[^"]*"[^>]*>([\s\S]*?)</td>',
      caseSensitive: false,
    );

    for (final match in rowPattern.allMatches(html)) {
      final className = match.group(1)!.split(RegExp(r'\s+')).first;
      final betType = _betTypeByClass[className];
      if (betType == null) continue;

      final row = match.group(2)!;
      final resultMatch = resultCell.firstMatch(row);
      final payoutMatch = payoutCell.firstMatch(row);
      if (resultMatch == null || payoutMatch == null) continue;

      final labels = _combinationLabels(resultMatch.group(1)!, betType);
      final payouts = _payoutValues(payoutMatch.group(1)!);
      final entries = <PayoutEntry>[];
      for (var i = 0; i < labels.length; i++) {
        final payout = i < payouts.length ? payouts[i] : 0;
        if (payout <= 0) continue;
        final key = _combinationKey(labels[i], betType);
        if (key.isEmpty) continue;
        entries.add(
          PayoutEntry(
            combinationKey: key,
            combinationLabel: _combinationLabel(key, betType),
            payoutPer100Yen: payout,
          ),
        );
      }
      if (entries.isNotEmpty) {
        payoutsByBetType[betType] = entries;
      }
    }
    return payoutsByBetType;
  }

  static List<List<int>> _combinationLabels(String resultHtml, String betType) {
    final uls = RegExp(r'<ul[^>]*>([\s\S]*?)</ul>', caseSensitive: false)
        .allMatches(resultHtml)
        .toList();
    if (uls.isNotEmpty) {
      return [
        for (final ul in uls)
          if (_numbersIn(ul.group(1)!).isNotEmpty) _numbersIn(ul.group(1)!),
      ];
    }

    final numbers = _numbersIn(resultHtml);
    if (betType == '単勝' || betType == '複勝') {
      return [
        for (final n in numbers) [n],
      ];
    }
    return numbers.isEmpty ? const [] : [numbers];
  }

  static List<int> _numbersIn(String html) {
    return [
      for (final match in RegExp(r'<span[^>]*>\s*(\d+)\s*</span>').allMatches(html))
        int.parse(match.group(1)!),
    ];
  }

  static List<int> _payoutValues(String html) {
    return html
        .split(RegExp(r'<br\s*/?>', caseSensitive: false))
        .map(_stripTags)
        .map((text) {
          final digits = text.replaceAll(RegExp(r'[^\d]'), '');
          if (digits.isEmpty) return 0;
          return int.tryParse(digits) ?? 0;
        })
        .where((yen) => yen > 0)
        .toList();
  }

  static String _combinationKey(List<int> numbers, String betType) {
    if (numbers.isEmpty) return '';
    if (isOrderedBetType(betType)) {
      return numbers.join('>');
    }
    final sorted = [...numbers]..sort();
    return sorted.join('-');
  }

  static String _combinationLabel(String key, String betType) {
    if (isOrderedBetType(betType)) {
      return key.split('>').join(' → ');
    }
    return key.split('-').join(' - ');
  }

  /// 取消・除外は返還。競走中止は Torikeshi でも返還にしない。
  static bool _isRefundRow(String fullRow, String row) {
    if (RegExp(r'>(中止)<').hasMatch(row) || row.contains('中止')) {
      return false;
    }
    return RegExp(r'Torikeshi', caseSensitive: false).hasMatch(fullRow) ||
        RegExp(r'>(取消|除外)<').hasMatch(row);
  }

  static String _stripTags(String s) =>
      s.replaceAll(RegExp(r'<[^>]+>'), '').trim();

  static String _normalizeSpaces(String s) =>
      s.replaceAll(RegExp(r'\s+'), ' ').trim();

  /// 取消・除外行の馬番と枠番
  static ({Set<int> horses, Map<int, int> frames, Map<int, String> names})
      parseRefundedHorses(String html) {
    final horses = <int>{};
    final frames = <int, int>{};
    final names = <int, String>{};

    final rowPattern = RegExp(
      r'<tr[^>]*>([\s\S]*?)</tr>',
      caseSensitive: false,
    );
    for (final rowMatch in rowPattern.allMatches(html)) {
      final full = rowMatch.group(0)!;
      final row = rowMatch.group(1)!;
      if (!_isRefundRow(full, row)) continue;

      final number = _parseHorseNumber(row);
      if (number == null || number <= 0) continue;
      horses.add(number);

      final frame = _parseFrame(row);
      if (frame != null) {
        frames[number] = frame;
      }

      final name = _parseHorseName(row);
      if (name != null) {
        names[number] = name;
      }
    }

    return (horses: horses, frames: frames, names: names);
  }

  /// `RaceData01` の「15:40発走」から発走時刻を読む
  static String? parsePostTime(String html) {
    final match = RegExp(
      r'class="RaceData01"[^>]*>\s*(\d{1,2}:\d{2})\s*発走',
      caseSensitive: false,
    ).firstMatch(html);
    if (match == null) return null;
    final raw = match.group(1)!;
    final parts = raw.split(':');
    if (parts.length != 2) return raw;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return raw;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  static int? _parseHorseNumber(String row) {
    // 中央: Num Txt_C
    final jra = RegExp(
      r'class="Num[^"]*Txt_C[^"]*"[^>]*>\s*<div>(\d+)</div>',
      caseSensitive: false,
    ).firstMatch(row);
    if (jra != null) return int.tryParse(jra.group(1)!);

    // 地方: class="Num Waku"（Waku数字付きは枠番なので除外）
    final nar = RegExp(
      r'class="Num Waku"(?![0-9])[^>]*>\s*<div>(\d+)</div>',
      caseSensitive: false,
    ).firstMatch(row);
    if (nar != null) return int.tryParse(nar.group(1)!);

    return null;
  }

  static int? _parseFrame(String row) {
    final waku = RegExp(
      r'class="Num\s+Waku(\d+)',
      caseSensitive: false,
    ).firstMatch(row);
    if (waku == null) return null;
    final frame = int.tryParse(waku.group(1)!);
    if (frame == null || frame < 1 || frame > 8) return null;
    return frame;
  }

  static String? _parseHorseName(String row) {
    final span = RegExp(
      r'class="HorseNameSpan"[^>]*>([^<]+)<',
      caseSensitive: false,
    ).firstMatch(row);
    if (span != null) {
      final name = span.group(1)!.trim();
      if (name.isNotEmpty) return name;
    }
    final title = RegExp(
      r'<a[^>]*title="([^"]+)"[^>]*>',
      caseSensitive: false,
    ).firstMatch(row);
    if (title != null) {
      final name = title.group(1)!.trim();
      if (name.isNotEmpty) return name;
    }
    final horseName = RegExp(
      r'class="Horse_Name"[^>]*>[\s\S]*?<a[^>]*>([^<]+)</a>',
      caseSensitive: false,
    ).firstMatch(row);
    if (horseName != null) {
      final name = horseName.group(1)!.trim();
      if (name.isNotEmpty) return name;
    }
    return null;
  }
}

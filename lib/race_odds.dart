import 'bet_type.dart';
import 'race_result_fetcher.dart';
import 'ticket.dart';
import 'ticket_payout_checker.dart';

/// 1組合せ分のオッズ（複勝・ワイドは下限〜上限）
class OddsQuote {
  final double low;
  final double high;

  const OddsQuote({required this.low, required this.high});

  factory OddsQuote.single(double value) => OddsQuote(low: value, high: value);

  bool get isRange => (high - low).abs() > 0.001;

  /// 表示用（例: `4.3` / `1.8 - 2.3`）
  String get label {
    if (!isRange) return formatOddsNumber(low);
    return '${formatOddsNumber(low)} - ${formatOddsNumber(high)}';
  }
}

/// レース単位の現在オッズ
class RaceOdds {
  final String raceId;
  final Map<String, Map<String, OddsQuote>> byBetType;
  final String? updatedAtLabel;

  const RaceOdds({
    required this.raceId,
    required this.byBetType,
    this.updatedAtLabel,
  });

  OddsQuote? quote(String betType, String combinationKey) {
    final normalized = normalizeBetType(betType);
    return byBetType[normalized]?[combinationKey];
  }

  bool get isEmpty =>
      byBetType.values.every((quotes) => quotes.isEmpty);

  RaceOdds merge(RaceOdds other) {
    final merged = <String, Map<String, OddsQuote>>{
      for (final entry in byBetType.entries)
        entry.key: Map<String, OddsQuote>.from(entry.value),
    };
    for (final entry in other.byBetType.entries) {
      merged.putIfAbsent(entry.key, () => <String, OddsQuote>{});
      merged[entry.key]!.addAll(entry.value);
    }
    return RaceOdds(
      raceId: raceId,
      byBetType: merged,
      updatedAtLabel: other.updatedAtLabel ?? updatedAtLabel,
    );
  }
}

/// 購入内容1件分のオッズ表示用サマリー
class PurchaseOddsSummary {
  final List<CombinationOdds> combinations;
  final int missingCount;

  const PurchaseOddsSummary({
    required this.combinations,
    this.missingCount = 0,
  });

  bool get isEmpty => combinations.isEmpty;

  bool get isSingle => combinations.length == 1 && missingCount == 0;

  bool get canExpand => combinations.length > 1;

  double? get rangeLow {
    if (combinations.isEmpty) return null;
    return combinations
        .map((c) => c.quote.low)
        .reduce((a, b) => a < b ? a : b);
  }

  double? get rangeHigh {
    if (combinations.isEmpty) return null;
    return combinations
        .map((c) => c.quote.high)
        .reduce((a, b) => a > b ? a : b);
  }

  /// 複数通りのときの範囲表示（例: `3.4 - 12.6`）
  String? get rangeLabel {
    final low = rangeLow;
    final high = rangeHigh;
    if (low == null || high == null) return null;
    if ((high - low).abs() < 0.001) return formatOddsNumber(low);
    return '${formatOddsNumber(low)} - ${formatOddsNumber(high)}';
  }
}

/// 展開時に並べる1通り分
class CombinationOdds {
  final String combinationKey;
  final String combinationLabel;
  final OddsQuote quote;

  const CombinationOdds({
    required this.combinationKey,
    required this.combinationLabel,
    required this.quote,
  });
}

/// 購入内容から表示用オッズを組み立てる
PurchaseOddsSummary summarizePurchaseOdds({
  required Ticket ticket,
  required PurchaseItem purchase,
  required RaceOdds odds,
}) {
  final betType = purchase.betType;
  if (betType == null || betType.isEmpty) {
    return const PurchaseOddsSummary(combinations: []);
  }

  final normalized = normalizeBetType(betType);
  final keys = TicketPayoutChecker.expandCombinations(
    ticketType: ticket.ticketType ?? '通常',
    betType: normalized,
    purchase: purchase.toMap(),
    multi: ticket.multi == true,
  );

  final items = <CombinationOdds>[];
  var missing = 0;
  final sorted = keys.toList()..sort(compareCombinationKeys);
  for (final key in sorted) {
    final quote = odds.quote(normalized, key);
    if (quote == null) {
      missing++;
      continue;
    }
    items.add(
      CombinationOdds(
        combinationKey: key,
        combinationLabel: RaceResultFetcher.formatCombinationLabel(
          key,
          normalized,
        ),
        quote: quote,
      ),
    );
  }

  return PurchaseOddsSummary(combinations: items, missingCount: missing);
}

/// 組合せキーを馬番順に並べる
int compareCombinationKeys(String a, String b) {
  final aParts = _keyNumbers(a);
  final bParts = _keyNumbers(b);
  final n = aParts.length < bParts.length ? aParts.length : bParts.length;
  for (var i = 0; i < n; i++) {
    final cmp = aParts[i].compareTo(bParts[i]);
    if (cmp != 0) return cmp;
  }
  return aParts.length.compareTo(bParts.length);
}

List<int> combinationKeyNumbers(String key) {
  final sep = key.contains('>') ? '>' : '-';
  return [
    for (final part in key.split(sep))
      if (int.tryParse(part) != null) int.parse(part),
  ];
}

List<int> _keyNumbers(String key) => combinationKeyNumbers(key);

/// オッズ数値の表示（小数1桁、千以上はカンマ）
String formatOddsNumber(double value) {
  final rounded = (value * 10).round() / 10.0;
  final negative = rounded < 0;
  final abs = rounded.abs();
  final fixed = abs.toStringAsFixed(1);
  final parts = fixed.split('.');
  final digits = parts[0];
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write(',');
    }
    buffer.write(digits[i]);
  }
  final body = '${buffer.toString()}.${parts[1]}';
  return negative ? '-$body' : body;
}

/// 画面表示用（末尾に倍）
String formatOddsLabel(String oddsText) => '$oddsText倍';

import 'package:material_ui/material_ui.dart';

import 'a11y_widgets.dart';
import 'bet_type.dart';
import 'frame_color.dart';
import 'race_odds.dart';
import 'race_result.dart';

/// 未確定馬券の現在オッズ表示。
///
/// 1通りならそのオッズ、複数通りなら範囲を出し、展開して各通りを表示する。
class PurchaseOddsView extends StatelessWidget {
  final PurchaseOddsSummary summary;
  final String betType;
  final RaceResult? raceResult;
  final bool loading;
  final String? error;

  const PurchaseOddsView({
    super.key,
    required this.summary,
    required this.betType,
    this.raceResult,
    this.loading = false,
    this.error,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const _OddsStatusRow(value: '取得中 ...');
    }
    if (error != null) {
      return _OddsStatusRow(value: error!);
    }
    if (summary.isEmpty) {
      return const _OddsStatusRow(value: '取得できませんでした');
    }

    if (summary.isSingle) {
      final item = summary.combinations.first;
      return _OddsStatusRow(
        value: formatOddsLabel(item.quote.label),
        semanticValue: '現在オッズ、${formatOddsLabel(item.quote.label)}',
      );
    }

    final range = summary.rangeLabel;
    if (range == null) {
      return const _OddsStatusRow(value: '取得できませんでした');
    }

    final rangeText = formatOddsLabel(range);
    final missingNote = summary.missingCount > 0
        ? '（${summary.missingCount}通りは取得できませんでした）'
        : '';

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: Semantics(
        label: '現在オッズ、$rangeText。展開すると各組合せのオッズを表示します$missingNote',
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 4),
          title: Row(
            children: [
              SizedBox(
                width: 80,
                child: Text(
                  '現在オッズ',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  rangeText,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(left: 80, top: 2),
            child: Text(
              'タップして各組合せを表示$missingNote',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          children: [
            for (final item in summary.combinations)
              _CombinationOddsRow(
                item: item,
                betType: betType,
                raceResult: raceResult,
              ),
          ],
        ),
      ),
    );
  }
}

class _OddsStatusRow extends StatelessWidget {
  final String value;
  final String? semanticValue;

  const _OddsStatusRow({
    required this.value,
    this.semanticValue,
  });

  @override
  Widget build(BuildContext context) {
    return A11yLabeledRow(
      label: '現在オッズ',
      value: value,
      semanticValue: semanticValue,
    );
  }
}

class _CombinationOddsRow extends StatelessWidget {
  final CombinationOdds item;
  final String betType;
  final RaceResult? raceResult;

  const _CombinationOddsRow({
    required this.item,
    required this.betType,
    this.raceResult,
  });

  @override
  Widget build(BuildContext context) {
    final oddsText = formatOddsLabel(item.quote.label);
    return Semantics(
      label: '${item.combinationLabel}、$oddsText',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 0, 4),
        child: Row(
          children: [
            Expanded(
              child: ExcludeSemantics(
                child: _CombinationBadges(
                  combinationKey: item.combinationKey,
                  betType: betType,
                  raceResult: raceResult,
                ),
              ),
            ),
            ExcludeSemantics(
              child: Text(
                oddsText,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CombinationBadges extends StatelessWidget {
  final String combinationKey;
  final String betType;
  final RaceResult? raceResult;

  const _CombinationBadges({
    required this.combinationKey,
    required this.betType,
    this.raceResult,
  });

  @override
  Widget build(BuildContext context) {
    final normalized = normalizeBetType(betType);
    final numberIsFrame = isFrameBetType(normalized);
    final ordered = isOrderedBetType(normalized);
    final numbers = combinationKeyNumbers(combinationKey);
    if (numbers.isEmpty) {
      return Text(
        combinationKey,
        style: const TextStyle(fontWeight: FontWeight.w500),
      );
    }

    if (normalized == '単勝' || normalized == '複勝') {
      final n = numbers.first;
      final name = raceResult?.horseName(n);
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _badge(n, numberIsFrame: false),
          if (name != null && name.isNotEmpty) ...[
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ],
      );
    }

    final separator = ordered ? ' > ' : ' - ';
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 0,
      runSpacing: 4,
      children: [
        for (var i = 0; i < numbers.length; i++) ...[
          if (i > 0) A11ySeparatorText(separator),
          _badge(numbers[i], numberIsFrame: numberIsFrame),
        ],
      ],
    );
  }

  Widget _badge(int number, {required bool numberIsFrame}) {
    final frame = resolveFrameNumber(
      number: number,
      numberIsFrame: numberIsFrame,
      frameByHorseNumber: raceResult?.frameByHorseNumber,
      fieldSize: raceResult?.fieldSize,
    );
    return NumberBadge(
      number: number,
      frameNumber: frame,
      numberIsFrame: numberIsFrame,
    );
  }
}

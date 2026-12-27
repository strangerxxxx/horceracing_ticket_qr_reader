import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:horceracing_ticket_qr_reader/race_result.dart';
import 'package:horceracing_ticket_qr_reader/race_result_cache.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('race_result_cache_');
    RaceResultCache.debugDirectory = tempDir;
  });

  tearDown(() async {
    RaceResultCache.debugDirectory = null;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  RaceResult sample({required bool hasResults}) {
    return RaceResult(
      url: 'https://race.netkeiba.com/race/result.html?race_id=202605020101',
      payoutsByBetType: hasResults
          ? {
              '単勝': [
                const PayoutEntry(
                  combinationKey: '1',
                  combinationLabel: '1',
                  payoutPer100Yen: 350,
                ),
              ],
            }
          : const {},
      hasResults: hasResults,
      horseNamesByNumber: const {1: 'テスト馬'},
      frameByHorseNumber: const {1: 1},
      fieldSize: 16,
      raceName: 'テストS',
      raceDateLabel: '2026年5月2日',
      postTime: '15:40',
    );
  }

  test('RaceResult JSON round-trip', () {
    final original = sample(hasResults: true);
    final restored = RaceResult.fromJson(original.toJson());

    expect(restored.url, original.url);
    expect(restored.hasResults, isTrue);
    expect(restored.raceName, 'テストS');
    expect(restored.horseNamesByNumber[1], 'テスト馬');
    expect(restored.frameByHorseNumber[1], 1);
    expect(restored.payoutsFor('単勝').single.payoutPer100Yen, 350);
  });

  test('result without post time is not kept as a long-term cache', () async {
    final stored = RaceResult(
      url: 'https://db.netkeiba.com/race/202155032008',
      payoutsByBetType: const {},
      hasResults: true,
      raceName: 'パンジー賞',
      layoutRecognized: true,
    );
    await RaceResultCache.write(stored.url, stored);
    expect(await RaceResultCache.read(stored.url), isNull);
  });

  test('cache hit returns stored result with payouts', () async {
    final url = sample(hasResults: true).url;
    await RaceResultCache.write(url, sample(hasResults: true));

    final cached = await RaceResultCache.read(url);
    expect(cached, isNotNull);
    expect(cached!.raceName, 'テストS');
    expect(cached.hasResults, isTrue);
  });

  test('incomplete result is fresh within TTL', () async {
    final url = sample(hasResults: false).url;
    await RaceResultCache.write(url, sample(hasResults: false));

    final cached = await RaceResultCache.read(url);
    expect(cached, isNotNull);
    expect(cached!.hasResults, isFalse);
  });

  test('incomplete result without frames is not reused', () async {
    final result = RaceResult(
      url: 'https://db.netkeiba.com/race/202606050811',
      payoutsByBetType: const {},
      hasResults: false,
      raceName: '有馬記念',
      postTime: '15:40',
      layoutRecognized: true,
    );
    await RaceResultCache.write(result.url, result);
    expect(await RaceResultCache.read(result.url), isNull);
  });

  test('corrupt cache is ignored', () async {
    final url = 'https://example.com/race';
    await RaceResultCache.write(url, sample(hasResults: true));
    final files = tempDir.listSync().whereType<File>().toList();
    expect(files, isNotEmpty);
    await files.first.writeAsString('not-json');

    expect(await RaceResultCache.read(url), isNull);
  });

  test('unrecognized layout is not kept forever', () async {
    final result = RaceResult(
      url: 'https://example.com/broken',
      payoutsByBetType: const {},
      hasResults: false,
      layoutRecognized: false,
    );
    await RaceResultCache.write(result.url, result);
    final files = tempDir.listSync().whereType<File>().toList();
    expect(files, isNotEmpty);

    final old = DateTime.now().toUtc().subtract(const Duration(hours: 1));
    await files.first.writeAsString(
      jsonEncode({
        'cachedAt': old.toIso8601String(),
        'result': result.toJson(),
      }),
    );

    expect(await RaceResultCache.read(result.url), isNull);
  });

  test('layoutRecognized survives JSON round-trip', () {
    final original = const RaceResult(
      url: 'https://example.com/r',
      payoutsByBetType: {},
      hasResults: false,
      layoutRecognized: false,
    );
    final restored = RaceResult.fromJson(original.toJson());
    expect(restored.layoutRecognized, isFalse);
  });

  test('complete cache is not overwritten by incomplete result', () async {
    final url = sample(hasResults: true).url;
    await RaceResultCache.write(url, sample(hasResults: true));
    await RaceResultCache.write(url, sample(hasResults: false));

    final cached = await RaceResultCache.read(url);
    expect(cached, isNotNull);
    expect(cached!.hasResults, isTrue);
    expect(cached.raceName, 'テストS');
  });
}

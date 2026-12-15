import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/games/core/data/game_data_store.dart';
import 'package:ai4asd/features/games/core/data/game_event.dart';

GameEvent _event({
  String ts = '2026-12-20T15:30:21',
  String game = 'g1',
  String level = 'L2',
  int trial = 3,
  String stimulus = 'bubble',
  GameResult result = GameResult.independent,
  int prompt = 0,
  bool vocal = true,
  int durationMs = 8200,
  String giver = '妈妈',
}) {
  return GameEvent(
    ts: ts,
    game: game,
    level: level,
    trial: trial,
    stimulus: stimulus,
    result: result,
    prompt: prompt,
    vocal: vocal,
    vocalNote: '',
    durationMs: durationMs,
    giver: giver,
    note: '',
  );
}

void main() {
  late Directory dir;
  late GameDataStore store;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ai4asd_data_');
    store = GameDataStore(gamesDir: dir, now: () => DateTime(2026, 12, 20));
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('事件 12 字段与顺序、ts 本地 ISO 格式', () {
    expect(formatGameTimestamp(DateTime(2026, 12, 20, 15, 30, 21)),
        '2026-12-20T15:30:21');
    final json = _event().toJson();
    expect(json.keys.toList(), [
      'ts',
      'game',
      'level',
      'trial',
      'stimulus',
      'result',
      'prompt',
      'vocal',
      'vocal_note',
      'duration_ms',
      'giver',
      'note',
    ]);
    expect(json['result'], 'independent');
    expect(json['vocal'], isTrue);
    expect(json['duration_ms'], 8200);
    final roundTrip = GameEvent.fromJson(json);
    expect(roundTrip.stimulus, 'bubble');
    expect(roundTrip.result, GameResult.independent);
  });

  test('追加写入当天文件且保留字段顺序', () async {
    await store.appendEvent(_event());
    await store.appendEvent(_event(trial: 4, stimulus: 'yogurt'));
    final file = File('${dir.path}/events/2026-12-20.json');
    expect(file.existsSync(), isTrue);
    final raw = file.readAsStringSync();
    final decoded = jsonDecode(raw) as List;
    expect(decoded.length, 2);
    final first = decoded.first as Map<String, dynamic>;
    expect(first.keys.toList().take(4).toList(),
        ['ts', 'game', 'level', 'trial']);
    expect((decoded.last as Map)['trial'], 4);
    final loaded = await store.loadEvents('2026-12-20');
    expect(loaded.length, 2);
    expect(loaded.first.giver, '妈妈');
  });

  test('跨天分文件', () async {
    await store.appendEvent(_event(ts: '2026-12-20T23:59:59'));
    await store.appendEvent(_event(ts: '2026-12-21T00:00:01'));
    expect(File('${dir.path}/events/2026-12-20.json').existsSync(), isTrue);
    expect(File('${dir.path}/events/2026-12-21.json').existsSync(), isTrue);
  });

  test('写失败不抛异常并写 game_error.log', () async {
    File('${dir.path}/events').writeAsStringSync('not a directory');
    await store.appendEvent(_event());
    final log = File('${dir.path}/game_error.log');
    expect(log.existsSync(), isTrue);
    expect(log.readAsStringSync(), contains('写入事件失败'));
  });
}

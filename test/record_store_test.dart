import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/core/record/json_record_store.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';

import 'support/test_data.dart';

PracticeEvent event({
  required String ts,
  required String day,
  required String target,
}) =>
    PracticeEvent(
      ts: ts,
      day: day,
      taskType: 'say',
      targetId: target,
      promptLevel: PromptLevel.p,
    );

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ai4asd_records');
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('追加后可按天读回', () async {
    final store = JsonRecordStore(root: dir);
    await store.append(event(ts: '2026-12-11T20:00:00', day: '2026-12-11', target: 'a'));
    await store.append(event(ts: '2026-12-12T09:00:00', day: '2026-12-12', target: 'b'));

    final all = await store.loadRange(fromDay: '2026-12-11', toDay: '2026-12-12');
    expect(all.map((e) => e.targetId), ['a', 'b']);

    final oneDay = await store.loadRange(fromDay: '2026-12-12', toDay: '2026-12-12');
    expect(oneDay.single.targetId, 'b');
  });

  test('跨零点归属开始日：day 字段决定落盘文件', () async {
    final store = JsonRecordStore(root: dir);
    await store.append(event(ts: '2026-12-13T00:05:00', day: '2026-12-12', target: 'a'));

    expect(File('${dir.path}/2026-12-12.json').existsSync(), isTrue);
    expect(File('${dir.path}/2026-12-13.json').existsSync(), isFalse);
    final loaded = await store.loadRange(fromDay: '2026-12-12', toDay: '2026-12-12');
    expect(loaded.single.day, '2026-12-12');
  });

  test('损坏文件重命名 .bad 且不影响其他日期', () async {
    File('${dir.path}/2026-12-12.json').writeAsStringSync('{ 坏数据');
    final store = JsonRecordStore(root: dir);
    await store.append(event(ts: '2026-12-13T09:00:00', day: '2026-12-13', target: 'b'));

    final all = await store.loadRange(fromDay: '2026-12-12', toDay: '2026-12-13');
    expect(all.single.targetId, 'b');
    expect(File('${dir.path}/2026-12-12.json.bad').existsSync(), isTrue);
    expect(File('${dir.path}/2026-12-12.json').existsSync(), isFalse);
  });

  test('空目录返回空列表', () async {
    final store = JsonRecordStore(root: Directory('${dir.path}/missing'));
    expect(await store.loadRange(fromDay: '2026-12-01', toDay: '2026-12-31'), isEmpty);
  });

  test('空/纯空白文件同日追加：成功且不隔离', () async {
    for (final content in ['', '   \n']) {
      File('${dir.path}/2026-12-12.json').writeAsStringSync(content);
      final store = JsonRecordStore(root: dir);
      await store.append(
        event(ts: '2026-12-12T09:00:00', day: '2026-12-12', target: 'a'),
      );

      final loaded = await store.loadRange(fromDay: '2026-12-12', toDay: '2026-12-12');
      expect(loaded.single.targetId, 'a', reason: 'content=$content');
      expect(
        File('${dir.path}/2026-12-12.json.bad').existsSync(),
        isFalse,
        reason: 'content=$content',
      );
      File('${dir.path}/2026-12-12.json').deleteSync();
    }
  });

  test('损坏文件同日追加：隔离旧文件并写入新事件', () async {
    File('${dir.path}/2026-12-12.json').writeAsStringSync('{ 坏数据');
    final store = JsonRecordStore(root: dir);
    await store.append(
      event(ts: '2026-12-12T09:00:00', day: '2026-12-12', target: 'b'),
    );

    final bad = File('${dir.path}/2026-12-12.json.bad');
    expect(bad.existsSync(), isTrue);
    expect(bad.readAsStringSync(), '{ 坏数据');
    final loaded = await store.loadRange(fromDay: '2026-12-12', toDay: '2026-12-12');
    expect(loaded.single.targetId, 'b');
  });

  test('并发追加同日记录：串行化后两条都保留', () async {
    final store = JsonRecordStore(root: dir);
    await Future.wait([
      store.append(
        event(ts: '2026-12-12T09:00:00', day: '2026-12-12', target: 'a'),
      ),
      store.append(
        event(ts: '2026-12-12T09:00:01', day: '2026-12-12', target: 'b'),
      ),
    ]);

    final loaded = await store.loadRange(fromDay: '2026-12-12', toDay: '2026-12-12');
    expect(loaded.map((e) => e.targetId).toSet(), {'a', 'b'});
  });

  test('追加成功不残留 .tmp 文件（写临时文件后原子替换）', () async {
    final store = JsonRecordStore(root: dir);
    await store.append(
      event(ts: '2026-12-12T09:00:00', day: '2026-12-12', target: 'a'),
    );

    final leftovers = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.tmp'))
        .toList();
    expect(leftovers, isEmpty);
  });

  test('deleteDay：删掉当天文件，其他日期不受影响', () async {
    final store = JsonRecordStore(root: dir);
    await store.append(event(ts: '2026-12-11T20:00:00', day: '2026-12-11', target: 'a'));
    await store.append(event(ts: '2026-12-12T09:00:00', day: '2026-12-12', target: 'b'));

    await store.deleteDay('2026-12-12');

    expect(File('${dir.path}/2026-12-12.json').existsSync(), isFalse);
    expect(File('${dir.path}/2026-12-11.json').existsSync(), isTrue);
    final all = await store.loadRange(fromDay: '2026-12-11', toDay: '2026-12-12');
    expect(all.map((e) => e.targetId), ['a']);
  });

  test('deleteDay：文件或目录不存在时静默成功，可重复调用', () async {
    final store = JsonRecordStore(root: Directory('${dir.path}/missing'));
    await store.deleteDay('2026-12-12');
    await store.deleteDay('2026-12-12');
    expect(
      await store.loadRange(fromDay: '2026-12-01', toDay: '2026-12-31'),
      isEmpty,
    );
  });

  test('deleteDay：InMemory 实现只清当天', () async {
    final store = InMemoryRecordStore()
      ..events.add(event(ts: '2026-12-11T20:00:00', day: '2026-12-11', target: 'a'))
      ..events.add(event(ts: '2026-12-12T09:00:00', day: '2026-12-12', target: 'b'));

    await store.deleteDay('2026-12-12');

    expect(store.events.map((e) => e.day), ['2026-12-11']);
  });

  test('loadAll 返回所有日期的记录', () async {
    final dir = Directory.systemTemp.createTempSync('record_load_all');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = JsonRecordStore(root: dir);
    await store.append(PracticeEvent(ts: '2026-12-12T10:00:00.000', day: '2026-12-12', taskType: 'say', targetId: 'food_0', promptLevel: PromptLevel.p));
    await store.append(PracticeEvent(ts: '2025-01-01T10:00:00.000', day: '2025-01-01', taskType: 'say', targetId: 'food_0', promptLevel: PromptLevel.p));

    expect((await store.loadAll()).map((e) => e.day), ['2025-01-01', '2026-12-12']);
  });
}

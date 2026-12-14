import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/core/eval/eval_models.dart';
import 'package:ai4asd/core/eval/json_eval_store.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';

import 'support/test_data.dart';

EvalResult evalResult({
  required String ts,
  required String day,
  double score = 0.5,
  Map<String, PromptLevel> answers = const {},
}) => EvalResult(
  ts: ts,
  day: day,
  ageBand: '3岁',
  values: List.filled(6, score),
  answers: answers,
);

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ai4asd_evals');
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  File evalFile() => File('${dir.path}/evals.json');

  test('追加后按 ts 升序读回', () async {
    final store = JsonEvalStore(file: evalFile());

    final later = evalResult(ts: '2026-12-13T10:00:00.000', day: '2026-12-13');
    final earlier = evalResult(
      ts: '2026-11-15T10:00:00.000',
      day: '2026-11-15',
      score: 0.3,
    );
    await store.append(later);
    await store.append(earlier);

    final all = await store.loadAll();
    expect(all.map((e) => e.day), ['2026-11-15', '2026-12-13']);
  });

  test('文件不存在返回空历史', () async {
    final store = JsonEvalStore(file: evalFile());

    expect(await store.loadAll(), isEmpty);
    expect(evalFile().existsSync(), isFalse);
  });

  test('损坏文件隔离为 .bad 并按空历史启动', () async {
    final file = evalFile()..writeAsStringSync('not json');
    final store = JsonEvalStore(file: file);

    expect(await store.loadAll(), isEmpty);
    expect(File('${file.path}.bad').existsSync(), isTrue);
    expect(file.existsSync(), isFalse);
  });

  test('JSON 不是数组时同样隔离', () async {
    final file = evalFile()..writeAsStringSync('{"ts": "x"}');
    final store = JsonEvalStore(file: file);

    expect(await store.loadAll(), isEmpty);
    expect(File('${file.path}.bad').existsSync(), isTrue);
    expect(file.existsSync(), isFalse);
  });

  test('已有 .bad 时再次损坏：覆盖旧 .bad 保留最新现场', () async {
    final bad = File('${evalFile().path}.bad')..writeAsStringSync('old bad');
    final file = evalFile()..writeAsStringSync('not json');
    final store = JsonEvalStore(file: file);

    expect(await store.loadAll(), isEmpty);
    expect(bad.readAsStringSync(), 'not json');
    expect(file.existsSync(), isFalse);
  });

  test('损坏文件后追加：隔离旧文件并写入新记录', () async {
    final file = evalFile()..writeAsStringSync('{ 坏数据');
    final store = JsonEvalStore(file: file);

    await store.append(
      evalResult(ts: '2026-12-13T10:00:00.000', day: '2026-12-13'),
    );

    final bad = File('${file.path}.bad');
    expect(bad.existsSync(), isTrue);
    expect(bad.readAsStringSync(), '{ 坏数据');
    final all = await store.loadAll();
    expect(all.single.day, '2026-12-13');
  });

  test('读取 I/O 错误向上抛，不当成损坏隔离', () async {
    final file = evalFile()..writeAsStringSync('[]');
    final store = JsonEvalStore(
      file: file,
      readRaw: (_) => throw const FileSystemException('文件被占用'),
    );

    await expectLater(store.loadAll(), throwsA(isA<FileSystemException>()));
    expect(file.existsSync(), isTrue, reason: '原文件不得被改名');
    expect(File('${file.path}.bad').existsSync(), isFalse);
  });

  test('空白文件按空历史处理且不隔离', () async {
    final store = JsonEvalStore(file: evalFile());

    for (final content in ['', '   \n']) {
      evalFile().writeAsStringSync(content);

      expect(await store.loadAll(), isEmpty, reason: 'content=$content');
      expect(
        File('${evalFile().path}.bad').existsSync(),
        isFalse,
        reason: 'content=$content',
      );
    }
  });

  test('数组中的非对象条目被跳过', () async {
    final entry = evalResult(ts: '2026-12-13T10:00:00.000', day: '2026-12-13');
    evalFile().writeAsStringSync('[1, "x", ${jsonEncode(entry.toJson())}]');
    final store = JsonEvalStore(file: evalFile());

    final all = await store.loadAll();
    expect(all.single.day, '2026-12-13');
  });

  test('追加时目录不存在会创建', () async {
    final file = File('${dir.path}/nested/evals.json');
    final store = JsonEvalStore(file: file);

    await store.append(
      evalResult(ts: '2026-12-13T10:00:00.000', day: '2026-12-13'),
    );

    expect(file.existsSync(), isTrue);
    expect((await store.loadAll()).single.day, '2026-12-13');
  });

  test('values 与 answers 往返保留', () async {
    final store = JsonEvalStore(file: evalFile());
    await store.append(
      evalResult(
        ts: '2026-12-13T10:00:00.000',
        day: '2026-12-13',
        score: 0.6,
        answers: const {'q_num_1': PromptLevel.p, 'q_num_2': PromptLevel.e},
      ),
    );

    final all = await store.loadAll();
    expect(all.single.values, everyElement(closeTo(0.6, 1e-9)));
    expect(all.single.answers['q_num_1'], PromptLevel.p);
    expect(all.single.answers['q_num_2'], PromptLevel.e);
    expect(all.single.ageBand, '3岁');
  });

  test('并发追加：两条都保留', () async {
    final store = JsonEvalStore(file: evalFile());

    await Future.wait([
      store.append(
        evalResult(ts: '2026-12-13T10:00:00.000', day: '2026-12-13'),
      ),
      store.append(
        evalResult(ts: '2026-12-13T10:00:01.000', day: '2026-12-13'),
      ),
    ]);

    final all = await store.loadAll();
    expect(all, hasLength(2));
    expect(all.map((e) => e.ts), [
      '2026-12-13T10:00:00.000',
      '2026-12-13T10:00:01.000',
    ]);
  });

  test('追加成功不残留 .tmp 文件（写临时文件后原子替换）', () async {
    final store = JsonEvalStore(file: evalFile());
    await store.append(
      evalResult(ts: '2026-12-13T10:00:00.000', day: '2026-12-13'),
    );

    final leftovers = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.tmp'))
        .toList();
    expect(leftovers, isEmpty);
  });

  test('InMemory 实现按 ts 升序读回', () async {
    final store = InMemoryEvalStore()
      ..results.add(
        evalResult(ts: '2026-12-13T10:00:00.000', day: '2026-12-13'),
      )
      ..results.add(
        evalResult(ts: '2026-11-15T10:00:00.000', day: '2026-11-15'),
      );

    final all = await store.loadAll();
    expect(all.map((e) => e.day), ['2026-11-15', '2026-12-13']);
  });
}

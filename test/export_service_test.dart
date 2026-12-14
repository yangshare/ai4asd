import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/core/eval/eval_models.dart';
import 'package:ai4asd/core/record/export_service.dart';
import 'package:ai4asd/core/record/file_sharer.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';

import 'support/test_data.dart';

PracticeEvent _event(String ts, String day) => PracticeEvent(
  ts: ts,
  day: day,
  taskType: 'say',
  targetId: 'food_0',
  promptLevel: PromptLevel.p,
);

EvalResult _eval(String ts, String day) => EvalResult(
  ts: ts,
  day: day,
  ageBand: '3岁',
  values: List.filled(6, 0.5),
  answers: const {},
);

class _RecordingSharer implements FileSharer {
  final List<String> paths = [];
  final List<String?> subjects = [];

  @override
  Future<void> shareFile(String path, {String? subject}) async {
    paths.add(path);
    subjects.add(subject);
  }
}

class _ThrowingSharer implements FileSharer {
  @override
  Future<void> shareFile(String path, {String? subject}) async {
    throw StateError('分享失败');
  }
}

void main() {
  test('导出写文件并调用分享器', () async {
    final dir = Directory.systemTemp.createTempSync('export_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = InMemoryRecordStore()
      ..events.add(_event('2026-12-13T10:00:00.000', '2026-12-13'));
    final evals = InMemoryEvalStore();
    final sharer = _RecordingSharer();

    final service = ExportService(
      recordStore: store,
      evalStore: evals,
      fileSharer: sharer,
      tempDir: () async => dir,
      now: () => DateTime(2026, 12, 13, 21, 30),
    );
    await service.exportAll();

    expect(sharer.paths.single, endsWith('ai4asd-export-2026-12-13.json'));
    expect(sharer.subjects.single, 'ai4asd 训练记录');
    final decoded = jsonDecode(
      File(sharer.paths.single).readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(decoded['app'], 'ai4asd');
    expect(decoded['exportedAt'], '2026-12-13T21:30:00.000');
    expect((decoded['records'] as List).length, 1);
    expect(decoded['evaluations'], isEmpty);
  });

  test('同日第二次导出使用不同文件名，第一次文件保持不变', () async {
    final dir = Directory.systemTemp.createTempSync('export_twice');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = InMemoryRecordStore()
      ..events.add(_event('2026-12-13T10:00:00.000', '2026-12-13'));
    final sharer = _RecordingSharer();
    final service = ExportService(
      recordStore: store,
      evalStore: InMemoryEvalStore(),
      fileSharer: sharer,
      tempDir: () async => dir,
      now: () => DateTime(2026, 12, 13, 9),
    );

    await service.exportAll();
    final firstPath = sharer.paths.single;
    final firstContent = File(firstPath).readAsStringSync();
    expect(firstPath, endsWith('ai4asd-export-2026-12-13.json'));

    await service.exportAll();

    expect(sharer.paths, hasLength(2));
    expect(sharer.paths[1], isNot(firstPath));
    expect(
      File(firstPath).readAsStringSync(),
      firstContent,
      reason: '第一次导出的文件可能仍被分享目标异步读取',
    );
  });

  test('只有评估历史也可导出', () async {
    final dir = Directory.systemTemp.createTempSync('export_eval_only');
    addTearDown(() => dir.deleteSync(recursive: true));
    final evals = InMemoryEvalStore()
      ..results.add(_eval('2026-12-13T11:00:00.000', '2026-12-13'));
    final sharer = _RecordingSharer();

    final service = ExportService(
      recordStore: InMemoryRecordStore(),
      evalStore: evals,
      fileSharer: sharer,
      tempDir: () async => dir,
      now: () => DateTime(2026, 12, 13),
    );
    await service.exportAll();

    final decoded = jsonDecode(
      File(sharer.paths.single).readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(decoded['records'], isEmpty);
    expect((decoded['evaluations'] as List).length, 1);
  });

  test('无内容时抛 ExportException', () async {
    final service = ExportService(
      recordStore: InMemoryRecordStore(),
      evalStore: InMemoryEvalStore(),
      fileSharer: _RecordingSharer(),
      tempDir: () async => Directory.systemTemp,
      now: () => DateTime(2026, 12, 13),
    );
    await expectLater(service.exportAll(), throwsA(isA<ExportException>()));
  });

  test('分享失败时删除已写文件', () async {
    final dir = Directory.systemTemp.createTempSync('export_fail');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = InMemoryRecordStore()
      ..events.add(_event('2026-12-13T10:00:00.000', '2026-12-13'));
    final service = ExportService(
      recordStore: store,
      evalStore: InMemoryEvalStore(),
      fileSharer: _ThrowingSharer(),
      tempDir: () async => dir,
      now: () => DateTime(2026, 12, 13),
    );
    // 必须 await：否则下一行会在 exportAll 仍挂起时检查目录，断言恒真。
    await expectLater(service.exportAll(), throwsA(isA<StateError>()));
    expect(
      dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')),
      isEmpty,
    );
  });

  test('临时目录不存在时自动创建', () async {
    final parent = Directory.systemTemp.createTempSync('export_mkdir');
    addTearDown(() => parent.deleteSync(recursive: true));
    final nested = Directory('${parent.path}${Platform.pathSeparator}not-yet');
    final store = InMemoryRecordStore()
      ..events.add(_event('2026-12-13T10:00:00.000', '2026-12-13'));
    final sharer = _RecordingSharer();

    final service = ExportService(
      recordStore: store,
      evalStore: InMemoryEvalStore(),
      fileSharer: sharer,
      tempDir: () async => nested,
      now: () => DateTime(2026, 12, 13),
    );
    await service.exportAll();

    expect(nested.existsSync(), isTrue);
    expect(File(sharer.paths.single).existsSync(), isTrue);
  });
}

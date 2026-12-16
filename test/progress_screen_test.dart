import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/eval/eval_models.dart';
import 'package:ai4asd/core/eval/eval_store.dart';
import 'package:ai4asd/core/record/file_sharer.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/core/storage/storage_keys.dart';
import 'package:ai4asd/core/ui/line_chart.dart';
import 'package:ai4asd/features/progress/progress_controller.dart';
import 'package:ai4asd/features/progress/progress_screen.dart';

import 'support/test_data.dart';

class _RecordingSharer implements FileSharer {
  final List<String> paths = [];

  @override
  Future<void> shareFile(String path, {String? subject}) async =>
      paths.add(path);
}

/// 词库加载即抛错：让 `progressProvider` 进入错误态。
class _FailingWordBankRepository implements WordBankRepository {
  const _FailingWordBankRepository();

  @override
  Future<WordBank> load() async => throw StateError('bank load failed');
}

Future<ProviderContainer> _pumpProgress(
  WidgetTester tester, {
  Map<String, Object> initialPrefs = const {
    StorageKeys.todayCompletions:
        '{"2026-12-12":{"day":"2026-12-12","done":2,"total":3}}',
  },
  List<PracticeEvent> events = const [
    PracticeEvent(
      ts: '2026-12-12T10:00:00.000',
      day: '2026-12-12',
      taskType: 'say',
      targetId: 'food_0',
      promptLevel: PromptLevel.p,
    ),
    PracticeEvent(
      ts: '2026-12-12T10:01:00.000',
      day: '2026-12-12',
      taskType: 'say',
      targetId: 'food_0',
      promptLevel: PromptLevel.p,
    ),
    PracticeEvent(
      ts: '2026-12-12T10:02:00.000',
      day: '2026-12-12',
      taskType: 'mand',
      targetId: 'r_biscuit',
      promptLevel: PromptLevel.p,
      reinforcerId: 'r_biscuit',
    ),
  ],
  List<EvalResult> evalHistory = const [],
  FileSharer? sharer,
  Future<Directory> Function()? tempDir,
  WordBankRepository bankRepository = const FakeWordBankRepository(),
}) async {
  SharedPreferences.setMockInitialValues(initialPrefs);
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final store = InMemoryRecordStore()..events.addAll(events);
  final evalStore = InMemoryEvalStore()..results.addAll(evalHistory);
  final container = ProviderContainer(
    overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      recordStoreProvider.overrideWithValue(store),
      wordBankRepositoryProvider.overrideWithValue(bankRepository),
      evalStoreProvider.overrideWithValue(evalStore),
      fileSharerProvider.overrideWithValue(sharer ?? _RecordingSharer()),
      exportTempDirProvider.overrideWithValue(
        tempDir ?? () async => Directory.systemTemp,
      ),
      nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: ProgressScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('概览显示三个数、周报与两个 Tab', (tester) async {
    await _pumpProgress(tester);
    expect(find.text('概览'), findsOneWidget);
    expect(find.text('词表'), findsOneWidget);
    expect(find.text('新掌握'), findsOneWidget);
    expect(find.text('主动表达'), findsOneWidget);
    expect(find.text('完成天数'), findsOneWidget);
    expect(find.textContaining('这周完成 1 天训练'), findsOneWidget);
  });

  testWidgets('空数据：三个数为 0，周报空态，两张图都在', (tester) async {
    // 加高视口：两张图表都在首屏内构建，避免 ListView 懒构建影响断言。
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await _pumpProgress(tester, initialPrefs: const {}, events: const []);

    expect(find.text('这周还没有训练记录，先完成一次今日计划吧。'), findsOneWidget);
    expect(find.text('0'), findsNWidgets(3));
    expect(find.byType(LineChart), findsNWidgets(2));
    // 没有任何记录时两张图都传空数据，各自显示占位文案（§6.1 空状态）。
    expect(find.text('数据还不够'), findsNWidgets(2));
  });

  testWidgets('主动说出率曲线使用 30 天日期轴，缺失日补 null', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await _pumpProgress(tester);

    final sayChart = tester.widget<LineChart>(
      find.byKey(const ValueKey('say-rate-chart')),
    );
    expect(sayChart.labels.length, 30);
    expect(sayChart.labels.first, '11-13');
    expect(sayChart.labels.last, '12-12');
    expect(sayChart.series.single.values.length, 30);
    expect(sayChart.series.single.values, contains(null));
    expect(sayChart.series.single.values.last, 1.0);

    final masteryChart = tester.widget<LineChart>(
      find.byKey(const ValueKey('mastery-chart')),
    );
    expect(masteryChart.labels.length, 30);
    expect(masteryChart.series.single.values.length, 30);
    expect(masteryChart.series.single.values, isNot(contains(null)));
  });

  testWidgets('评估到期：顶部显示「该复评了」', (tester) async {
    await _pumpProgress(
      tester,
      evalHistory: [
        EvalResult(
          ts: '2026-11-01T10:00:00.000',
          day: '2026-11-01',
          ageBand: '3岁（25~36月）',
          values: List.filled(6, 0.5),
          answers: const {},
        ),
      ],
    );

    expect(find.text('该复评了'), findsOneWidget);
  });

  testWidgets('词表 Tab 显示筛选与词表内容', (tester) async {
    await _pumpProgress(tester);
    await tester.tap(find.text('词表'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(FilterChip, '全部'), findsOneWidget);
    expect(find.text('食物'), findsOneWidget);
    expect(find.text('饼干'), findsOneWidget);
  });

  test('无监听后释放缓存：重新读取会反映新训练记录', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = PrefsService(await SharedPreferences.getInstance());
    final store = InMemoryRecordStore();
    final container = ProviderContainer(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        recordStoreProvider.overrideWithValue(store),
        wordBankRepositoryProvider.overrideWithValue(
          const FakeWordBankRepository(),
        ),
        evalStoreProvider.overrideWithValue(InMemoryEvalStore()),
        nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
      ],
    );
    addTearDown(container.dispose);

    // 模拟进步页挂载：保持监听让 provider 常驻。
    final sub = container.listen(progressProvider, (_, _) {});
    final before = await container.read(progressProvider.future);
    expect(before.hasRecords, isFalse);

    await store.append(
      PracticeEvent(
        ts: '2026-12-12T10:00:00.000',
        day: '2026-12-12',
        taskType: 'say',
        targetId: 'food_0',
        promptLevel: PromptLevel.p,
      ),
    );

    // 离开进步页：监听关闭后 provider 释放缓存，下次进入重新加载。
    sub.close();
    await Future<void>.delayed(Duration.zero);
    final after = await container.read(progressProvider.future);
    expect(after.hasRecords, isTrue);
  });

  testWidgets('无内容时点击导出只提示不分享', (tester) async {
    final sharer = _RecordingSharer();
    await _pumpProgress(
      tester,
      initialPrefs: const {},
      events: const [],
      sharer: sharer,
    );

    await tester.tap(find.byIcon(Icons.ios_share));
    await tester.pump();

    expect(find.text('还没有可导出的内容'), findsOneWidget);
    expect(sharer.paths, isEmpty);
  });

  testWidgets('聚合失败时导出仍可用', (tester) async {
    final sharer = _RecordingSharer();
    // 专属临时目录：不再和其它并发运行的测试文件争 systemTemp 里的同名文件。
    final tempDir = Directory.systemTemp.createTempSync('progress_export');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    await _pumpProgress(
      tester,
      bankRepository: const _FailingWordBankRepository(),
      sharer: sharer,
      tempDir: () async => tempDir,
    );
    expect(find.textContaining('进步数据加载失败'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.ios_share));
    // 导出会写真实临时文件：runAsync 让当前 dart:io 的 Future 在真实时间
    // 里完成，pump 再推进依赖它的后续步骤；交替进行直到分享被调用。
    // 不设时间预算：旧版 50 轮 × 20ms = 1 秒，并发负载下不够，正是偶发失败
    // 的根因。2000 轮只是防死循环的护栏（实测约 6 轮完成）。
    for (var i = 0; i < 2000 && sharer.paths.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    // 导出会写真实临时文件：只清理本用例创建的那一份。
    addTearDown(() async {
      for (final path in sharer.paths) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
    });

    expect(sharer.paths, hasLength(1));
  });
}

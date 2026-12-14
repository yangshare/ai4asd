import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/clock.dart';
import '../../core/eval/eval_models.dart';
import '../../core/eval/eval_store.dart';
import '../../core/plan/day_utils.dart';
import '../../core/progress/progress_models.dart';
import '../../core/record/export_service.dart';
import '../../core/record/file_sharer.dart';
import '../../core/record/record_store.dart';
import '../../core/ui/line_chart.dart';
import 'progress_controller.dart';
import 'word_list_tab.dart';

/// 进步页（规格 §6.1）：概览 / 词表两个 Tab；AppBar 提供记录导出。
class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(progressProvider).value;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('进步'),
          actions: [
            IconButton(
              icon: const Icon(Icons.ios_share),
              tooltip: '导出记录',
              // 数据未就绪（加载中/失败）时无内容可判断，先禁用。
              onPressed:
                  data == null ? null : () => _export(context, ref, data),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: '概览'),
              Tab(text: '词表'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _OverviewTab(),
            _WordTab(),
          ],
        ),
      ),
    );
  }

  /// 导出全部记录与评估历史（规格 §7）。
  ///
  /// 空数据只提示、不触发系统分享面板；成功时分享面板本身就是反馈。
  Future<void> _export(
    BuildContext context,
    WidgetRef ref,
    ProgressData data,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!data.hasRecords && data.evalHistory.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('还没有可导出的内容')),
      );
      return;
    }
    final service = ExportService(
      recordStore: ref.read(recordStoreProvider),
      evalStore: ref.read(evalStoreProvider),
      fileSharer: ref.read(fileSharerProvider),
      tempDir: ref.read(exportTempDirProvider),
      now: ref.read(nowProvider),
    );
    try {
      await service.exportAll();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('导出失败：$e')));
    }
  }
}

class _OverviewTab extends ConsumerWidget {
  const _OverviewTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(progressProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('进步数据加载失败：$error'),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => ref.invalidate(progressProvider),
              child: const Text('重试'),
            ),
          ],
        ),
      ),
      data: (data) => _OverviewBody(data: data),
    );
  }
}

class _WordTab extends ConsumerWidget {
  const _WordTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(progressProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('词表加载失败：$error'),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => ref.invalidate(progressProvider),
              child: const Text('重试'),
            ),
          ],
        ),
      ),
      data: (data) => WordListTab(words: data.snapshot.words),
    );
  }
}

class _OverviewBody extends ConsumerWidget {
  const _OverviewBody({required this.data});

  static const Color _sayRateColor = Color(0xFF63B8FF);
  static const Color _masteryColor = Color(0xFFFFB74D);

  final ProgressData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = data.snapshot;
    final summary = snapshot.summary;
    final evalDue = isEvalDue(
      today: snapshot.today,
      history: data.evalHistory,
    );
    // 没有任何记录时两张图都传空数据，各自显示「数据还不够」占位（§6.1）。
    final labels =
        data.hasRecords ? _last30Labels(snapshot.today) : const <String>[];
    final List<double?> sayRateValues =
        data.hasRecords ? _sayRateValues(snapshot) : const [];
    final List<double?> masteryValues = data.hasRecords
        ? [for (final p in snapshot.masterySeries) p.value]
        : const [];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (evalDue) ...[
          Card(
            color: const Color(0xFFFFF3E0),
            child: ListTile(
              leading: const Icon(
                Icons.assignment_late,
                color: Color(0xFFE65100),
              ),
              title: const Text('该复评了'),
              subtitle: const Text('距上次评估超过 4 周，点击去评估'),
              trailing: const Icon(Icons.chevron_right),
              // 复评保存后回来重新加载，到期的横幅随新历史消失。
              onTap: () async {
                await context.push('/eval');
                ref.invalidate(progressProvider);
              },
            ),
          ),
          const SizedBox(height: 12),
        ],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '本周周报',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  data.report,
                  style: const TextStyle(fontSize: 16, height: 1.5),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                value: summary.newlyMastered,
                label: '新掌握',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatCard(
                value: summary.spontaneousCount,
                label: '主动表达',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatCard(
                value: summary.completedDays,
                label: '完成天数',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _ChartCard(
          title: '主动说出率（近 30 天）',
          child: LineChart(
            key: const ValueKey('say-rate-chart'),
            labels: labels,
            maxY: 1.0,
            percent: true,
            series: [
              LineSeries(
                name: '主动说出率',
                color: _sayRateColor,
                values: sayRateValues,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _ChartCard(
          title: '累计掌握词数（近 30 天）',
          child: LineChart(
            key: const ValueKey('mastery-chart'),
            labels: labels,
            series: [
              LineSeries(
                name: '累计掌握词数',
                color: _masteryColor,
                values: masteryValues,
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 近 30 天日期标签（`MM-DD`），从 today-29 到 today。
  static List<String> _last30Labels(String today) => [
        for (var i = 29; i >= 0; i--) _mmdd(shiftDay(today, -i)),
      ];

  /// 主动说出率对齐 30 天日期轴：没有 mand 事件的日子补 null。
  static List<double?> _sayRateValues(ProgressSnapshot snapshot) {
    final byDay = {
      for (final p in snapshot.sayRateSeries) p.day: p.value,
    };
    return [
      for (var i = 29; i >= 0; i--) byDay[shiftDay(snapshot.today, -i)],
    ];
  }

  static String _mmdd(String day) =>
      day.length >= 10 ? day.substring(5) : day;
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        child: Column(
          children: [
            Text(
              '$value',
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Color(0xFF63B8FF),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(fontSize: 14, color: Color(0xFF757575)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}

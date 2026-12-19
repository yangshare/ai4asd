import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/clock.dart';
import '../../core/plan/day_utils.dart';
import '../../core/plan/plan_models.dart';
import '../../core/storage/prefs_service.dart';
import '../../core/ui/double_back_exit.dart';
import 'hint_banner.dart';
import 'onboarding_view.dart';
import 'today_complete_view.dart';
import 'today_controller.dart';
import 'today_hints.dart';
import 'today_state.dart';

/// 今日计划首屏（规格 §5）：第 N 天 + 任务卡片 + 打勾 + 完成页。
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(todayProvider);
    return _MidnightHintRefresher(
      child: DoubleBackExit(
        child: Scaffold(
          appBar: AppBar(
            title: const Text('今日计划'),
            actions: [
              IconButton(
                key: const ValueKey('today-games-entry'),
                tooltip: '游戏',
                icon: const Icon(Icons.sports_esports),
                onPressed: () => context.push('/games'),
              ),
              IconButton(
                tooltip: '进步',
                icon: const Icon(Icons.insights),
                onPressed: () => context.push('/progress'),
              ),
              IconButton(
                key: const ValueKey('today-practice-entry'),
                tooltip: '练习',
                icon: const Icon(Icons.grid_view),
                onPressed: () => context.push('/practice'),
              ),
              IconButton(
                tooltip: '设置',
                icon: const Icon(Icons.settings),
                onPressed: () => context.push('/settings'),
              ),
              IconButton(
                tooltip: '家长中心',
                icon: const Icon(Icons.family_restroom),
                onPressed: () => context.push('/profile'),
              ),
              // 重置入口藏在 ⋮ 菜单里（设计文档 §3）：纠错与测试工具，
              // 不放孩子的主动线上；无计划时（引导 / 加载中 / 失败）不显示。
              if (async.value?.plan != null)
                PopupMenuButton<String>(
                  tooltip: '更多',
                  icon: const Icon(Icons.more_vert),
                  onSelected: (value) {
                    if (value == 'reset') _confirmReset(context, ref);
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'reset', child: Text('重置今日计划')),
                  ],
                ),
            ],
          ),
          body: async.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('今日计划加载失败：$e'),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => ref.invalidate(todayProvider),
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
            data: (today) {
              if (today.onboarding) return OnboardingView(today: today);
              if (today.isComplete) return TodayCompleteView(today: today);
              return _TodayBody(today: today);
            },
          ),
        ),
      ),
    );
  }
}

/// 跨午夜自动让今日提示重算。
///
/// App 整夜开着时，复评/饱和提示按昨天的日期算出来后会一直缓存；
/// 到点刷新一次，保证过了 0 点能看到新一天的提示。
class _MidnightHintRefresher extends ConsumerStatefulWidget {
  const _MidnightHintRefresher({required this.child});

  final Widget child;

  @override
  ConsumerState<_MidnightHintRefresher> createState() =>
      _MidnightHintRefresherState();
}

class _MidnightHintRefresherState
    extends ConsumerState<_MidnightHintRefresher> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    final now = ref.read(nowProvider)();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    final wait = nextMidnight.difference(now);
    if (wait <= Duration.zero) return;
    _timer = Timer(wait, () {
      ref.invalidate(todayHintsProvider);
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 重置今日计划：二次确认 → 清进度与今天的记录 → SnackBar。
///
/// 不复用 `showAppDialog`（core/ui/app_dialog.dart）：它只给 VoidCallback、
/// 拿不到确认结果，而重置是异步动作且要先确认再执行；这里用 `showDialog<bool>`
/// 直接拿布尔结果（同 `profile_screen.dart` 的用法）。
Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('重置今日计划？'),
      content: const Text(
        '今天已完成的进度和训练记录将被删除，且无法恢复。'
        '今天的词不变，会从头再练一遍。',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('确认重置'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  if (!context.mounted) return;
  await ref.read(todayProvider.notifier).resetToday();
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('今日计划已重置')));
}

class _TodayBody extends ConsumerWidget {
  const _TodayBody({required this.today});

  final TodayState today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = today.plan!;
    final sayCursor = today.say.cursor;
    final mandRounds = today.mandLog.length;
    final prefs = ref.watch(sharedPrefsProvider);
    // 提示是附加信息：加载中/失败一律按空列表兜底，绝不挡住任务卡片。
    final hints = ref.watch(todayHintsProvider).value ?? const <TodayHint>[];

    final cards = <Widget>[
      _TaskCard(
        index: 1,
        title: '认一认',
        subtitle: '${today.sayWordCount} 个词 · 约 5 分钟',
        status: today.say.done
            ? '已完成'
            : sayCursor > 0
            ? '进行中 $sayCursor/${today.sayWordCount}'
            : '未开始',
        finished: today.say.finished,
        onTap: () => context.push('/today/say'),
      ),
      _TaskCard(
        index: 2,
        title: '要哪个',
        subtitle: '${today.mandRoundTarget} 轮 · 约 5 分钟',
        status: today.mand.done
            ? '已完成'
            : today.mand.skipped
            ? '已跳过'
            : mandRounds > 0
            ? '进行中 $mandRounds/${today.mandRoundTarget}'
            : '未开始',
        finished: today.mand.finished,
        onTap: () => context.push('/today/mand'),
      ),
      // 旧版当天计划（2 件事）保持原样：计划里没有 instruction 就不显示。
      if (plan.taskOf(TaskType.instruction) != null)
        _TaskCard(
          index: 3,
          title: '听指令',
          subtitle: '${today.instructionItemCount} 个指令 · 约 5 分钟',
          status: today.instruction.done
              ? '已完成'
              : today.instruction.skipped
              ? '已跳过'
              : today.instruction.cursor > 0
              ? '进行中 ${today.instruction.cursor}/${today.instructionItemCount}'
              : '未开始',
          finished: today.instruction.finished,
          onTap: () => context.push('/today/instruction'),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final hint in hints) ...[
            HintBanner(
              message: hint.message,
              // 返回后重算提示：复评保存后消失，新的提要求记录也能立刻
              // 触发饱和提示（provider 平时只在关闭时失效）。
              onTap: switch (hint.kind) {
                TodayHintKind.reeval => () async {
                  await context.push('/eval');
                  if (context.mounted) ref.invalidate(todayHintsProvider);
                },
                TodayHintKind.saturation => () async {
                  await context.push('/today/mand');
                  if (context.mounted) ref.invalidate(todayHintsProvider);
                },
              },
              onDismiss: () async {
                // 关闭按「当前时钟日」记录，与 provider 的判断口径一致：
                // 跨零点未重载时，写状态里的旧日期会让提示第二天复活。
                await dismissTodayHint(
                  prefs,
                  hint.kind,
                  dayString(ref.read(nowProvider)()),
                );
                ref.invalidate(todayHintsProvider);
              },
            ),
            const SizedBox(height: 8),
          ],
          Text(
            '第 ${today.dayIndex} 天 · 今日${plan.tasks.length}件事',
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            '约 ${plan.totalMinutes} 分钟 · 做完就收工',
            style: const TextStyle(fontSize: 16, color: Color(0xFF8D6E63)),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // 宽窗口三张卡横排；窄窗口（手机竖屏）纵向排列可滚动。
                if (constraints.maxWidth >= 700) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < cards.length; i++) ...[
                        if (i > 0) const SizedBox(width: 20),
                        Expanded(child: cards[i]),
                      ],
                    ],
                  );
                }
                return ListView(
                  children: [
                    for (var i = 0; i < cards.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      SizedBox(height: 220, child: cards[i]),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.index,
    required this.title,
    required this.subtitle,
    required this.status,
    required this.finished,
    required this.onTap,
  });

  final int index;
  final String title;
  final String subtitle;
  final String status;
  final bool finished;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: finished ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: const Color(0xFFFF9800),
                    child: Text(
                      '$index',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Expanded 吃掉全部剩余宽度：标题左对齐、右侧图标贴卡片右缘；
                  // 窄屏（手机竖屏）下标题用省略号收缩而不是横向溢出。
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Icon(
                    finished ? Icons.check_circle : Icons.play_circle_fill,
                    size: 36,
                    color: finished
                        ? const Color(0xFF4CAF50)
                        : const Color(0xFFFF9800),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(subtitle, style: const TextStyle(fontSize: 16)),
              const Spacer(),
              Text(
                status,
                style: TextStyle(
                  fontSize: 16,
                  color: finished
                      ? const Color(0xFF4CAF50)
                      : const Color(0xFF8D6E63),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

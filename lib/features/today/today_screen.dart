import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/double_back_exit.dart';
import 'onboarding_view.dart';
import 'today_complete_view.dart';
import 'today_controller.dart';
import 'today_state.dart';

/// 今日计划首屏（规格 §5）：第 N 天 + 任务卡片 + 打勾 + 完成页。
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(todayProvider);
    return DoubleBackExit(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('今日计划'),
          actions: [
            IconButton(
              tooltip: '课程库',
              icon: const Icon(Icons.grid_view),
              onPressed: () => context.push('/library'),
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
    );
  }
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
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('今日计划已重置')),
  );
}

class _TodayBody extends StatelessWidget {
  const _TodayBody({required this.today});

  final TodayState today;

  @override
  Widget build(BuildContext context) {
    final plan = today.plan!;
    final sayCursor = today.say.cursor;
    final mandRounds = today.mandLog.length;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _TaskCard(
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
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: _TaskCard(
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
                ),
              ],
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

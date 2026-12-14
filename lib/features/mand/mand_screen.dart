import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/plan/plan_models.dart';
import '../../core/plan/reinforcers.dart';
import '../../core/speech/prompt_level.dart';
import '../today/today_controller.dart';
import '../today/today_state.dart';
import 'mand_controller.dart';

/// 要哪个任务页（规格 §5.2）：线下提要求，App 只负责等待计时、提示与记录。
class MandScreen extends ConsumerStatefulWidget {
  const MandScreen({super.key});

  @override
  ConsumerState<MandScreen> createState() => _MandScreenState();
}

class _MandScreenState extends ConsumerState<MandScreen> {
  bool _started = false;
  bool _alreadyDone = false;

  /// 通知器缓存：dispose 时不能再用 ref（Riverpod 在组件卸载后禁用 ref），
  /// 因此 initState 取好后由 [dispose] 直接终止会话计时器。
  late final MandController _sessionController;

  @override
  void initState() {
    super.initState();
    _sessionController = ref.read(mandProvider.notifier);
  }

  @override
  void dispose() {
    // 非按钮退出（系统返回/手势/路由替换）不会经过任何按钮：这里兜底终止
    // 会话，避免后台 5 分钟计时器把未做完的任务静默标成「已完成」。
    _sessionController.abortSession();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(todayProvider);
    final state = ref.watch(mandProvider);

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('要哪个'),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (today) {
          if (!_started && !_alreadyDone) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _startOnce(today);
            });
          }
          // 已完成（含刚做完）：只显示结算，不再启动会话。
          if (_alreadyDone || state.phase == MandPhase.finished) {
            final view = state.phase == MandPhase.finished
                ? state
                : MandState(
                    phase: MandPhase.finished,
                    skipped: today.mand.skipped,
                    log: today.mandLog,
                  );
            return _MandFinishedView(
              state: view,
              onBack: () => Navigator.of(context).maybePop(),
            );
          }
          if (!_started) {
            return const Center(child: CircularProgressIndicator());
          }
          switch (state.phase) {
            case MandPhase.setup:
              return _SetupView(state: state, today: today);
            case MandPhase.waiting:
            case MandPhase.prompted:
            case MandPhase.feedback:
              return _RoundView(state: state, reinforcers: today.reinforcers);
            case MandPhase.finished:
              return const SizedBox.shrink();
          }
        },
      ),
    );
  }

  void _startOnce(TodayState today) {
    if (!mounted || _started || _alreadyDone) return;
    // 已完成：不启动会话，直接展示结算。
    if (today.mand.finished) {
      setState(() => _alreadyDone = true);
      return;
    }
    setState(() => _started = true);
    final planReinforcers =
        today.plan?.taskOf(TaskType.mand)?.reinforcers ?? const <String>[];
    final selected = today.mandReinforcers.isNotEmpty
        ? today.mandReinforcers
        : planReinforcers;
    final effective = selected.isEmpty
        ? defaultReinforcers.take(3).map((r) => r.id).toList()
        : selected;
    ref.read(mandProvider.notifier).start(
          selected: effective,
          log: today.mandLog,
          roundTarget: today.mandRoundTarget,
        );
  }
}

class _SetupView extends ConsumerWidget {
  const _SetupView({required this.state, required this.today});

  final MandState state;
  final TodayState today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(mandProvider.notifier);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '选 2~3 样孩子现在真想要的东西',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text('放到看得见、够不着的地方。开始后 App 会计时 5 秒，别急着给。'),
          const SizedBox(height: 20),
          Expanded(
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final r in today.reinforcers)
                    FilterChip(
                      label: Text(r.name),
                      selected: state.selectedReinforcers.contains(r.id),
                      onSelected: (_) => notifier.toggleReinforcer(r.id),
                    ),
                ],
              ),
            ),
          ),
          Row(
            children: [
              OutlinedButton(
                onPressed: notifier.skip,
                child: const Text('跳过顺延'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: state.selectedReinforcers.length >= 2
                    ? notifier.confirmSetup
                    : null,
                child: const Text('开始'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RoundView extends ConsumerWidget {
  const _RoundView({required this.state, required this.reinforcers});

  final MandState state;
  final List<Reinforcer> reinforcers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(mandProvider.notifier);
    var reinforcerName = '';
    for (final r in reinforcers) {
      if (r.id == state.currentReinforcerId) {
        reinforcerName = r.name;
        break;
      }
    }
    final enabled = state.phase == MandPhase.waiting ||
        state.phase == MandPhase.prompted;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '第 ${state.currentRoundNumber}/${state.roundTarget} 轮',
            style: const TextStyle(fontSize: 18, color: Color(0xFF8D6E63)),
          ),
          const SizedBox(height: 12),
          // 矮窗口（桌面端窗口拉矮/小屏）下内容放不下时滚动，而不是溢出到
          // 底部按钮行下方；视口有富余时仍垂直居中。
          // minWidth 让卡片撑满宽度：ConstrainedBox 只写 minHeight 会把外层
          // 的紧宽度约束放松，Column 收缩到最宽一行、整块贴左。
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: constraints.maxWidth,
                    minHeight: constraints.maxHeight,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '强化物：$reinforcerName',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 24),
                      if (state.phase == MandPhase.waiting) ...[
                        Text(
                          '${state.secondsLeft}',
                          style: const TextStyle(
                            fontSize: 88,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFFF9800),
                          ),
                        ),
                        const Text(
                          '别急着给，等他开口',
                          style: TextStyle(fontSize: 24),
                        ),
                      ] else if (state.phase == MandPhase.prompted) ...[
                        const Text(
                          '给点提示：手势指一下 + 说首字',
                          style: TextStyle(
                              fontSize: 24, color: Color(0xFFE65100)),
                        ),
                        const SizedBox(height: 8),
                        const Text('他说出来后，点下面的按钮记录。'),
                      ] else if (state.phase == MandPhase.feedback) ...[
                        Text(
                          state.message ?? '',
                          style: const TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF2E7D32),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (state.phase != MandPhase.feedback) ...[
            const SizedBox(height: 12),
            // Wrap 而非 Row：窄窗口下按钮换行，不横向溢出。
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: notifier.skip,
                  child: const Text('跳过顺延'),
                ),
                FilledButton(
                  onPressed: enabled
                      ? () => notifier.judge(PromptLevel.p)
                      : null,
                  child: const Text('主动说出'),
                ),
                FilledButton(
                  onPressed: enabled
                      ? () => notifier.judge(PromptLevel.e)
                      : null,
                  child: const Text('提示后说出'),
                ),
                OutlinedButton(
                  onPressed: enabled
                      ? () => notifier.judge(PromptLevel.f)
                      : null,
                  child: const Text('没说'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MandFinishedView extends StatelessWidget {
  const _MandFinishedView({required this.state, required this.onBack});

  final MandState state;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            state.skipped ? Icons.skip_next : Icons.emoji_events,
            size: 90,
            color: const Color(0xFFFFC107),
          ),
          const SizedBox(height: 16),
          Text(
            state.skipped ? '今天先跳过，明天再试' : '要哪个完成！',
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          if (!state.skipped) ...[
            Text(
              '主动说出率 ${state.completedRounds == 0 ? 0 : (state.pCount * 100 / state.completedRounds).round()}%',
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '主动说出 ${state.pCount} 次 · 提示后 ${state.eCount} 次 · 没说 ${state.fCount} 次',
              style: const TextStyle(fontSize: 18),
            ),
          ],
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: onBack,
            child: const Text('返回今日计划'),
          ),
        ],
      ),
    );
  }
}

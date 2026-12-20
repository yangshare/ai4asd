import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/ui/number_pad.dart';
import '../features/eval/eval_screen.dart';
import '../features/games/core/lifecycle/game_shell_screen.dart';
import '../features/games/home/game_mode_select_screen.dart';
import '../features/games/home/games_home_screen.dart';
import '../features/instruction/instruction_screen.dart';
import '../features/mand/mand_screen.dart';
import '../features/practice/practice_home_screen.dart';
import '../features/practice/practice_select_screen.dart';
import '../features/practice/practice_session_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/progress/progress_screen.dart';
import '../features/say/say_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/settings/word_bank_screen.dart';
import '../features/today/today_screen.dart';

/// 路由表（对应原版 SceneMgr/SceneConfig 注册表）。
///
/// /                 今日计划（新首页）
/// /today/say        认一认
/// /today/mand       要哪个
/// /today/instruction  听指令
/// /settings         设置页
/// /profile          家长中心（门禁后）
/// /eval             认知评估
/// /progress         进步（概览 + 词表）
/// /practice         练习首页（?domain=1..7）
/// /practice/:domainId/:categoryId  选训练内容（领域 2 有子内容的课为逻辑单选页）
/// /practice/:domainId/:categoryId/session  练习会话
final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    // 首页 = 今日计划（规格 §11.3）。
    GoRoute(path: '/', builder: (ctx, state) => const TodayScreen()),
    GoRoute(path: '/games', builder: (ctx, state) => const GamesHomeScreen()),
    GoRoute(
      path: '/games/:gameId',
      builder: (ctx, state) => GameModeSelectScreen(
        gameId: state.pathParameters['gameId'] ?? '',
      ),
    ),
    GoRoute(
      path: '/games/:gameId/:modeId',
      builder: (ctx, state) => GameShellScreen(
        gameId: state.pathParameters['gameId'] ?? '',
        modeId: state.pathParameters['modeId'] ?? '',
      ),
    ),
    GoRoute(
      path: '/today/say',
      builder: (ctx, state) => const SayScreen(),
    ),
    GoRoute(
      path: '/today/mand',
      builder: (ctx, state) => const MandScreen(),
    ),
    GoRoute(
      path: '/today/instruction',
      builder: (ctx, state) => const InstructionScreen(),
    ),
    GoRoute(path: '/settings', builder: (ctx, state) => const SettingsScreen()),
    GoRoute(
      path: '/settings/words',
      builder: (ctx, state) => const WordBankScreen(),
    ),
    GoRoute(
        path: '/profile',
        builder: (ctx, state) => const _ParentGated(child: ProfileScreen())),
    GoRoute(path: '/eval', builder: (ctx, state) => const EvalScreen()),
    GoRoute(
      path: '/progress',
      builder: (ctx, state) => const ProgressScreen(),
    ),
    // 练习：7 个领域页签首页 → 选内容 → 会话（规格 2026-12-19）。
    GoRoute(
      path: '/practice',
      builder: (ctx, state) => PracticeHomeScreen(
        initialDomainId: int.tryParse(state.uri.queryParameters['domain'] ?? ''),
      ),
    ),
    GoRoute(
      path: '/practice/:domainId/:categoryId/session',
      builder: (ctx, state) => PracticeSessionScreen(
        domainId: int.tryParse(state.pathParameters['domainId'] ?? '') ?? 0,
        categoryId: state.pathParameters['categoryId'] ?? '',
        start: state.extra is PracticeStartConfig
            ? state.extra as PracticeStartConfig
            : null,
        logicContentId: state.uri.queryParameters['content'],
      ),
    ),
    GoRoute(
      path: '/practice/:domainId/:categoryId',
      builder: (ctx, state) => PracticeSelectScreen(
        domainId: int.tryParse(state.pathParameters['domainId'] ?? '') ?? 0,
        categoryId: state.pathParameters['categoryId'] ?? '',
        initialContentId: state.uri.queryParameters['content'],
      ),
    ),
  ],
);

/// 家长门禁包装：进家长中心先过两位数算术验证（原版 UIParentAuth）。
class _ParentGated extends ConsumerStatefulWidget {
  const _ParentGated({required this.child});

  final Widget child;

  @override
  ConsumerState<_ParentGated> createState() => _ParentGatedState();
}

class _ParentGatedState extends ConsumerState<_ParentGated> {
  bool _passed = false;
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ask());
  }

  void _ask() {
    if (_asked || !mounted) return;
    _asked = true;
    showModalBottomSheet<void>(
      context: context,
      // 数字键盘较高：默认 9/16 屏高的面板装不下；允许占满全高，
      // 再配合内部滚动，矮窗口/大字号下不会溢出。
      isScrollControlled: true,
      isDismissible: true,
      enableDrag: false,
      builder: (_) => _AuthSheetBody(onPassed: () {
        if (mounted) setState(() => _passed = true);
      }),
    ).then((_) {
      // 未通过验证 → 退出家长中心。
      if (mounted && !_passed && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  Widget build(BuildContext context) =>
      _passed ? widget.child : const Scaffold(body: SizedBox.shrink());
}

/// 独立 AuthSheetBody 避免 profile_screen 与 router 循环 import。
class _AuthSheetBody extends StatefulWidget {
  const _AuthSheetBody({required this.onPassed});

  final VoidCallback onPassed;

  @override
  State<_AuthSheetBody> createState() => _AuthSheetBodyState();
}

class _AuthSheetBodyState extends State<_AuthSheetBody> {
  late int _a;
  late int _b;
  String _input = '';
  bool _wrong = false;

  @override
  void initState() {
    super.initState();
    final rng = DateTime.now().millisecondsSinceEpoch;
    _a = 10 + rng % 80;
    _b = 1 + rng % 9;
  }

  @override
  Widget build(BuildContext context) {
    final body = Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('家长验证',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Text('请计算：$_a + $_b = ?', style: const TextStyle(fontSize: 26)),
          const SizedBox(height: 8),
          Container(
            height: 52,
            width: 160,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border.all(
                  color: _wrong ? Colors.red : const Color(0xFFBDBDBD)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(_wrong ? '不对哦，再试试' : _input,
                style: TextStyle(
                    fontSize: 22,
                    color: _wrong ? Colors.red : Colors.black)),
          ),
          const SizedBox(height: 12),
          NumberPad(
            onKey: (k) => setState(() {
              if (_input.length < 3) _input += k;
            }),
            onDelete: () => setState(() => _input = _input.isEmpty
                ? ''
                : _input.substring(0, _input.length - 1)),
            onClear: () => setState(() => _input = ''),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('取消'),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: () {
                  if (int.tryParse(_input) == _a + _b) {
                    Navigator.of(context).pop();
                    widget.onPassed();
                  } else {
                    setState(() {
                      _wrong = true;
                      _input = '';
                    });
                  }
                },
                child: const Text('确认'),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    );

    // 面板内容（标题 + 题目 + 数字键盘）在矮窗口下超出可用高度：
    // 交给滚动视图，而不是让 Column 溢出。
    return SafeArea(
      child: SingleChildScrollView(child: body),
    );
  }
}


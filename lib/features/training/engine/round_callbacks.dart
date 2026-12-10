import 'package:material_ui/material_ui.dart';

import 'answer_guard.dart';
import '../../../content/models/training_round.dart';
import 'answer_payload.dart';

/// 引擎暴露给题型模板的窄接口：模板不直接依赖 Provider，
/// 只能提交答案 / 请求提示——保持模板与引擎单向依赖。
abstract class RoundEngineApi {
  void submitAnswer(AnswerPayload payload);
  void requestHint();
}

/// 模板构建参数：一个回合渲染所需的全部依赖（由 TrainingScaffold 每次
/// 引擎 state 变化时重建，数据单向流动）。
class RoundTemplateArgs {
  const RoundTemplateArgs({
    required this.round,
    required this.engine,
    required this.guard,
    required this.toast,
    this.hintVisible = false,
  });

  final TrainingRound round;
  final RoundEngineApi engine;

  /// 2 秒防抖锁（引擎持有、各模板共用）。
  final AnswerGuard guard;

  /// 轻提示（防抖文案/校验文案用）。
  final void Function(String message) toast;

  /// autoHint 高亮（hintVisible=true 时模板高亮正确项）。
  final bool hintVisible;

  RoundTemplateArgs copyWith({bool? hintVisible}) => RoundTemplateArgs(
        round: round,
        engine: engine,
        guard: guard,
        toast: toast,
        hintVisible: hintVisible ?? this.hintVisible,
      );
}

/// 题型模板抽象：后续题型（遮罩/篮子/方向/数字/序列/拼图/描红/填色/迷宫）
/// 注册新实现即可，不动引擎。
abstract class RoundTemplate {
  const RoundTemplate();

  /// 模板键：回合数据 templateKey 字段 → 注册表查找。
  String get id;

  Widget build(BuildContext context, RoundTemplateArgs args);
}

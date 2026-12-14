import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/core/eval/eval_models.dart';
import 'package:ai4asd/features/eval/eval_questions.dart';

void main() {
  test('题库 24 题，每维 4 题，ID 唯一', () {
    expect(evalQuestions, hasLength(24));
    for (final d in EvalDimension.values) {
      expect(
        evalQuestions.where((q) => q.dimension == d),
        hasLength(4),
        reason: '${d.name} 应有 4 题',
      );
    }
    expect(evalQuestions.map((q) => q.id).toSet(), hasLength(24));
  });

  test('题目按维度分组，顺序与 EvalDimension 一致', () {
    var previous = 0;
    for (final q in evalQuestions) {
      expect(
        q.dimension.index,
        greaterThanOrEqualTo(previous),
        reason: '${q.id} 顺序错乱',
      );
      previous = q.dimension.index;
    }
  });

  test('ID 前缀与维度匹配，每维编号 1~4', () {
    const prefixes = {
      EvalDimension.quantity: 'q_num_',
      EvalDimension.language: 'q_lang_',
      EvalDimension.semantic: 'q_sem_',
      EvalDimension.social: 'q_soc_',
      EvalDimension.general: 'q_gk_',
      EvalDimension.fineMotor: 'q_fm_',
    };
    for (final entry in prefixes.entries) {
      final ids = evalQuestions
          .where((q) => q.dimension == entry.key)
          .map((q) => q.id)
          .toList();
      expect(ids, [for (var i = 1; i <= 4; i++) '${entry.value}$i']);
    }
  });

  test('题干与评分指导均非空且题干不重复', () {
    for (final q in evalQuestions) {
      expect(q.stem.trim(), isNotEmpty, reason: '${q.id} 题干为空');
      expect(q.guidance.trim(), isNotEmpty, reason: '${q.id} 指导为空');
    }
    expect(
      evalQuestions.map((q) => q.stem).toSet(),
      hasLength(24),
      reason: '题干不应重复',
    );
  });

  test('六维中文标签与顺序', () {
    expect(EvalDimension.values.map((d) => d.label).toList(), [
      '数与量',
      '语言理解',
      '语义认知',
      '社交沟通',
      '常识认知',
      '精细动作',
    ]);
  });

  test('年龄段文案六档与现有页面一致', () {
    expect(evalAgeBands, [
      '1岁（0~12月）',
      '2岁（13~24月）',
      '3岁（25~36月）',
      '4岁（37~48月）',
      '5岁（49~60月）',
      '6岁（61~72月）',
    ]);
  });

  test('选项文案统一为 P/E/F 三档', () {
    expect(evalOptionLabels, [
      'P_无提示完成',
      'E_提示后完成',
      'F_示范后完成或未完成',
    ]);
  });

  test('题库忠实转录附录 A（每维抽查）', () {
    EvalQuestion byId(String id) =>
        evalQuestions.firstWhere((q) => q.id == id);

    expect(
      byId('q_num_1').stem,
      '在桌上放 5 块积木，对孩子说「给我 3 块积木」。',
    );
    expect(byId('q_num_1').guidance, '无提示拿对 3 块。');
    expect(
      byId('q_lang_1').stem,
      '准备杯子、球、勺子，对孩子说「把杯子给我」「把球放桌上」「拿勺子」中的 3 条指令。',
    );
    expect(byId('q_lang_1').guidance, '无提示完成至少 2 条。');
    expect(
      byId('q_sem_1').stem,
      '准备杯子、梳子、勺子，问「哪个用来喝水？」「哪个用来梳头？」「哪个用来吃饭？」。',
    );
    expect(byId('q_sem_1').guidance, '无提示配对至少 2 组。');
    expect(
      byId('q_soc_1').stem,
      '在孩子背后 1 米处叫他的名字 3 次（每次间隔 5 秒）。',
    );
    expect(byId('q_soc_1').guidance, '3 次中至少 2 次转头或看过来。');
    expect(
      byId('q_gk_1').stem,
      '出示红、黄、蓝 3 张色卡，问「哪个是红色？」「哪个是黄色？」「哪个是蓝色？」。',
    );
    expect(byId('q_gk_1').guidance, '无提示答对 3 个。');
    expect(
      byId('q_fm_4').stem,
      '给孩子一本薄绘本，让他一页一页翻 3 页。',
    );
    expect(byId('q_fm_4').guidance, '无提示翻 3 页。');
  });
}

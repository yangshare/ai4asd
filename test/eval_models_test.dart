import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/core/eval/eval_models.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';
import 'package:ai4asd/features/eval/eval_questions.dart';

void main() {
  test('题库 24 题，每维 4 题，ID 唯一', () {
    expect(evalQuestions.length, 24);
    for (final d in EvalDimension.values) {
      expect(evalQuestions.where((q) => q.dimension == d).length, 4);
    }
    expect(evalQuestions.map((q) => q.id).toSet().length, 24);
  });

  test('每维取平均，缺失按 F', () {
    final allP = {for (final q in evalQuestions) q.id: PromptLevel.p};
    expect(evalDimensionValues(allP), everyElement(1.0));

    final allF = {for (final q in evalQuestions) q.id: PromptLevel.f};
    expect(evalDimensionValues(allF), everyElement(closeTo(0.3, 1e-9)));

    expect(evalDimensionValues(const {}), everyElement(closeTo(0.3, 1e-9)));
  });

  test('单维得分只受该维题目影响', () {
    final quantityP = {
      for (final q in evalQuestions)
        q.id: q.dimension == EvalDimension.quantity
            ? PromptLevel.p
            : PromptLevel.f,
    };
    final values = evalDimensionValues(quantityP);
    expect(values, hasLength(6));
    expect(values[EvalDimension.quantity.index], 1.0);
    for (final d in EvalDimension.values) {
      if (d == EvalDimension.quantity) continue;
      expect(values[d.index], closeTo(0.3, 1e-9));
    }
  });

  test('建议档位边界', () {
    expect(suggestTier(List.filled(6, 0.449)), 1);
    expect(suggestTier(List.filled(6, 0.45)), 2);
    expect(suggestTier(List.filled(6, 0.749)), 2);
    expect(suggestTier(List.filled(6, 0.75)), 3);
  });

  test('EvalResult JSON 往返', () {
    final result = EvalResult(
      ts: '2026-12-13T10:00:00.000',
      day: '2026-12-13',
      ageBand: '3岁（25~36月）',
      values: const [1, 0.6, 0.3, 1, 0.6, 0.3],
      answers: const {'q_num_1': PromptLevel.p, 'q_num_2': PromptLevel.e},
    );
    final back = EvalResult.fromJson(result.toJson());
    expect(back.ts, result.ts);
    expect(back.day, result.day);
    expect(back.ageBand, result.ageBand);
    expect(back.answers['q_num_2'], PromptLevel.e);
    expect(back.values, result.values);
    expect(back.version, 1);
  });

  test('EvalResult.fromJson 容错：values 补齐/截断，未知等级按 F', () {
    final short = EvalResult.fromJson(const {
      'values': [1, '0.6'],
      'answers': {'q_num_1': 'P', 'q_num_2': 'X'},
    });
    expect(short.values, hasLength(6));
    expect(short.values[0], 1.0);
    expect(short.values[1], closeTo(0.6, 1e-9));
    expect(short.values.sublist(2), everyElement(0.0));
    expect(short.answers['q_num_1'], PromptLevel.p);
    expect(short.answers['q_num_2'], PromptLevel.f);
    expect(short.ts, '');
    expect(short.day, '');
    expect(short.ageBand, '');
    expect(short.version, 1);

    final long = EvalResult.fromJson(const {
      'values': [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8],
    });
    expect(long.values, hasLength(6));
    expect(long.values.last, closeTo(0.6, 1e-9));
  });

  test('复评到期：第 28 天 true，第 27 天 false', () {
    EvalResult at(String day) => EvalResult(
      ts: '${day}T10:00:00.000',
      day: day,
      ageBand: '3岁（25~36月）',
      values: const [0.5, 0.5, 0.5, 0.5, 0.5, 0.5],
      answers: const {},
    );
    expect(isEvalDue(today: '2026-12-13', history: [at('2026-11-15')]), isTrue);
    expect(
      isEvalDue(today: '2026-12-13', history: [at('2026-11-16')]),
      isFalse,
    );
    expect(isEvalDue(today: '2026-12-13', history: const []), isFalse);
  });

  test('复评到期取历史中最近一次评估', () {
    EvalResult at(String day) => EvalResult(
      ts: '${day}T10:00:00.000',
      day: day,
      ageBand: '3岁（25~36月）',
      values: const [0.5, 0.5, 0.5, 0.5, 0.5, 0.5],
      answers: const {},
    );
    expect(
      isEvalDue(
        today: '2026-12-13',
        history: [at('2026-11-15'), at('2026-12-01')],
      ),
      isFalse,
    );
    expect(
      isEvalDue(
        today: '2026-12-13',
        history: [at('2026-12-01'), at('2026-11-15')],
      ),
      isFalse,
    );
    expect(isEvalDue(today: '2026-12-29', history: [at('2026-12-01')]), isTrue);
    expect(
      isEvalDue(today: '2026-12-13', history: [at('2026-11-15')], days: 29),
      isFalse,
    );
  });

  test('复评到期忽略损坏日期（不得抛异常）', () {
    EvalResult at(String day) => EvalResult(
      ts: '${day}T10:00:00.000',
      day: day,
      ageBand: '3岁（25~36月）',
      values: const [0.5, 0.5, 0.5, 0.5, 0.5, 0.5],
      answers: const {},
    );
    expect(isEvalDue(today: '2026-12-13', history: [at('')]), isFalse);
    expect(
      isEvalDue(today: '2026-12-13', history: [at(''), at('2026-11-15')]),
      isTrue,
    );
    expect(
      isEvalDue(
        today: '2026-12-13',
        history: [at('not-a-day'), at('2026-11-16')],
      ),
      isFalse,
    );
    expect(
      isEvalDue(
        today: '2026-12-13',
        history: [at('not-a-day'), at('2026-11-15')],
      ),
      isTrue,
    );
  });

  test('复评到期忽略未来日期与越界日期，不掩盖较早的有效评估', () {
    EvalResult at(String day) => EvalResult(
      ts: '${day}T10:00:00.000',
      day: day,
      ageBand: '3岁（25~36月）',
      values: const [0.5, 0.5, 0.5, 0.5, 0.5, 0.5],
      answers: const {},
    );
    // 只有未来日期：不算到期。
    expect(
      isEvalDue(today: '2026-12-13', history: [at('2026-12-20')]),
      isFalse,
    );
    // 未来日期不得掩盖 28 天前的有效评估。
    expect(
      isEvalDue(
        today: '2026-12-13',
        history: [at('2026-11-15'), at('2026-12-20')],
      ),
      isTrue,
    );
    // 越界日期（DateTime.utc 会归一化为 2027-01-01）同样不得参与比较。
    expect(
      isEvalDue(
        today: '2026-12-13',
        history: [at('2026-11-15'), at('2026-13-01')],
      ),
      isTrue,
    );
  });

  test('daysSinceLatestEval 与 isEvalDue 同口径', () {
    EvalResult at(String day) => EvalResult(
      ts: '${day}T10:00:00.000',
      day: day,
      ageBand: '3岁（25~36月）',
      values: const [0.5, 0.5, 0.5, 0.5, 0.5, 0.5],
      answers: const {},
    );
    expect(
      daysSinceLatestEval(today: '2026-12-13', history: [at('2026-11-15')]),
      28,
    );
    expect(
      daysSinceLatestEval(today: '2026-12-13', history: [at('2026-12-20')]),
      isNull,
    );
    expect(
      daysSinceLatestEval(
        today: '2026-12-13',
        history: [at('2026-11-15'), at('2026-12-20')],
      ),
      28,
    );
  });

  test('复评到期：today 非法时返回 false', () {
    EvalResult at(String day) => EvalResult(
      ts: '${day}T10:00:00.000',
      day: day,
      ageBand: '3岁（25~36月）',
      values: const [0.5, 0.5, 0.5, 0.5, 0.5, 0.5],
      answers: const {},
    );
    expect(isEvalDue(today: '', history: [at('2026-11-15')]), isFalse);
    expect(isEvalDue(today: 'bad', history: [at('2026-11-15')]), isFalse);
  });
}

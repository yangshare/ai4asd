import '../plan/day_utils.dart';
import '../speech/prompt_level.dart';

/// 六维评估维度（规格 §5.1）。
///
/// 枚举顺序即雷达图与落盘 `values` 的顺序，后续不得随意调整。
enum EvalDimension {
  quantity('数与量'),
  language('语言理解'),
  semantic('语义认知'),
  social('社交沟通'),
  general('常识认知'),
  fineMotor('精细动作');

  const EvalDimension(this.label);
  final String label;
}

/// 单道评估题（规格 §5.1）。
///
/// [stem] 为家长照着做的题干，[guidance] 为 P 的通过标准。
class EvalQuestion {
  const EvalQuestion({
    required this.id,
    required this.dimension,
    required this.stem,
    required this.guidance,
  });

  final String id;
  final EvalDimension dimension;
  final String stem;
  final String guidance;
}

/// 单题评分：P = 1.0，E = 0.6，F = 0.3（规格 §5.2）。
double evalScore(PromptLevel level) {
  switch (level) {
    case PromptLevel.p:
      return 1.0;
    case PromptLevel.e:
      return 0.6;
    case PromptLevel.f:
      return 0.3;
  }
}

/// 六维均值 → 建议档位（规格 §5.2）：`< 0.45` → 1，`[0.45, 0.75)` → 2，
/// `>= 0.75` → 3。
///
/// 建议档位只用于展示，不写入 `settings.tier`。
int suggestTier(List<double> values) {
  if (values.isEmpty) return 1;
  final mean = values.reduce((a, b) => a + b) / values.length;
  if (mean < 0.45) return 1;
  if (mean < 0.75) return 2;
  return 3;
}

/// 一次评估结果（规格 §5.3）。
class EvalResult {
  const EvalResult({
    required this.ts,
    required this.day,
    required this.ageBand,
    required this.values,
    required this.answers,
    this.version = 1,
  });

  /// 设备本地时间 ISO8601。
  final String ts;

  /// 归属日（YYYY-MM-DD）。
  final String day;

  /// 选择的年龄段文案（只作元数据，不影响题目）。
  final String ageBand;

  /// 六维得分，顺序同 [EvalDimension]。
  final List<double> values;

  /// qid → P/E/F。
  final Map<String, PromptLevel> answers;

  final int version;

  factory EvalResult.fromJson(Map<String, dynamic> json) => EvalResult(
    ts: json['ts']?.toString() ?? '',
    day: json['day']?.toString() ?? '',
    ageBand: json['ageBand']?.toString() ?? '',
    values: _parseValues(json['values']),
    answers: _parseAnswers(json['answers']),
    version: _asInt(json['version'], 1),
  );

  Map<String, dynamic> toJson() => {
    'ts': ts,
    'day': day,
    'ageBand': ageBand,
    'values': values,
    'answers': {
      for (final entry in answers.entries) entry.key: entry.value.code,
    },
    'version': version,
  };

  /// 六维定长：不足补 0，超出截断（防止坏数据撑坏雷达图）。
  static List<double> _parseValues(Object? raw) {
    final parsed = <double>[];
    if (raw is List) {
      for (final item in raw) {
        parsed.add(_asDouble(item));
      }
    }
    final values = parsed.take(EvalDimension.values.length).toList();
    while (values.length < EvalDimension.values.length) {
      values.add(0.0);
    }
    return values;
  }

  /// 未知/缺失等级按 F 处理（宁可不算完成，也不虚增，沿用记录口径）。
  static Map<String, PromptLevel> _parseAnswers(Object? raw) {
    if (raw is! Map) return {};
    return {
      for (final entry in raw.entries)
        entry.key.toString():
            PromptLevel.tryParse(entry.value?.toString()) ?? PromptLevel.f,
    };
  }

  static double _asDouble(Object? v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0;
    return 0;
  }

  static int _asInt(Object? v, int fallback) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }
}

/// 复评到期（规格 §5.4）：历史为空返回 false；取历史中 `day <= today`
/// 的最大可解析 [EvalResult.day]，与 [today] 相差 `>= days` 天即为到期。
///
/// 损坏日期（缺失/非数字/格式不对/越界归一化）与未来日期不参与比较：
/// `evals.json` 中出现部分损坏但 JSON 合法的条目时，复评提示应退化而不是
/// 被一条脏数据永久掩盖。
bool isEvalDue({
  required String today,
  required List<EvalResult> history,
  int days = 28,
}) {
  final elapsed = daysSinceLatestEval(today: today, history: history);
  return elapsed != null && elapsed >= days;
}

/// 距最近一次有效评估的天数；没有 `day <= today` 的可解析评估时返回 null。
int? daysSinceLatestEval({
  required String today,
  required List<EvalResult> history,
}) {
  final todayDate = parseEvalDay(today);
  if (todayDate == null) return null;
  final latest = latestEvalOnOrBefore(today: today, history: history);
  if (latest == null) return null;
  return todayDate.difference(parseEvalDay(latest.day)!).inDays;
}

/// 历史中 `day <= today` 的最大可解析日期对应的评估；没有则返回 null。
///
/// 复评到期、评估页横幅与「重新评估」的年龄段回落共用这一口径。
EvalResult? latestEvalOnOrBefore({
  required String today,
  required List<EvalResult> history,
}) {
  final todayDate = parseEvalDay(today);
  if (todayDate == null) return null;
  EvalResult? latest;
  DateTime? latestDay;
  for (final result in history) {
    final day = parseEvalDay(result.day);
    if (day == null || day.isAfter(todayDate)) continue;
    if (latestDay == null || day.isAfter(latestDay)) {
      latest = result;
      latestDay = day;
    }
  }
  return latest;
}

/// 解析评估日期：必须是 `YYYY-MM-DD` 且为真实日期。
///
/// `DateTime.utc` 会把越界日期（如 `2026-13-01`）静默归一化到下一年，
/// 解析后回写比较可识别这类损坏，避免它们参与复评比较。
DateTime? parseEvalDay(String day) {
  final parts = day.split('-');
  if (parts.length != 3) return null;
  try {
    final parsed = parseDay(day);
    return dayString(parsed) == day ? parsed : null;
  } on FormatException {
    return null;
  }
}

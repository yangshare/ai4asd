import '../speech/prompt_level.dart';

/// 一次判定 = 一条记录（规格 §9.1）。
///
/// 落盘位置由 RecordStore 按 [day] 决定；跨零点仍归属任务开始日。
class PracticeEvent {
  const PracticeEvent({
    required this.ts,
    required this.day,
    required this.taskType,
    required this.targetId,
    required this.promptLevel,
    this.attempts = 1,
    this.durationMs = 0,
    this.reinforcerId,
    this.skipped = false,
  });

  /// 设备本地时间 ISO8601（如 2026-12-12T10:31:00.000）。
  final String ts;

  /// 归属日（YYYY-MM-DD）：任务开始时确定，跨零点不变。
  final String day;

  /// 'say' | 'mand' | 'instruction'。
  final String taskType;

  /// 目标 id：say/instruction 为 wordId；mand 为强化物 id。
  final String targetId;

  final PromptLevel promptLevel;

  /// 本次判定前的尝试次数（一期恒为 1）。
  final int attempts;

  /// 从出题到判定的耗时（毫秒）。
  final int durationMs;

  /// 提要求任务使用的强化物 id（其余任务为 null）。
  final String? reinforcerId;

  /// 该目标是否被跳过（认一认 F = 跳过该词；提要求整任务跳过不写事件）。
  final bool skipped;

  factory PracticeEvent.fromJson(Map<String, dynamic> json) => PracticeEvent(
        ts: json['ts']?.toString() ?? '',
        day: json['day']?.toString() ?? '',
        taskType: json['taskType']?.toString() ?? '',
        targetId: json['targetId']?.toString() ?? '',
        // 容错：未知/缺失等级按 F 处理（宁可不算掌握，也不虚增）。
        promptLevel:
            PromptLevel.tryParse(json['promptLevel']?.toString()) ??
                PromptLevel.f,
        attempts: _asInt(json['attempts'], 1),
        durationMs: _asInt(json['durationMs'], 0),
        reinforcerId: json['reinforcerId']?.toString(),
        skipped: json['skipped'] == true,
      );

  Map<String, dynamic> toJson() => {
        'ts': ts,
        'day': day,
        'taskType': taskType,
        'targetId': targetId,
        'promptLevel': promptLevel.code,
        'attempts': attempts,
        'durationMs': durationMs,
        'reinforcerId': reinforcerId,
        'skipped': skipped,
      };

  static int _asInt(Object? v, int fallback) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }
}

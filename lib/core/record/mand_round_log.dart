import '../speech/prompt_level.dart';

/// 提要求任务的一轮结果（用于续做与结算，不直接落 PracticeEvent 文件）。
class MandRoundLog {
  const MandRoundLog({
    required this.level,
    required this.ts,
    this.reinforcerId,
  });

  final PromptLevel level;
  final String? reinforcerId;
  final String ts;

  factory MandRoundLog.fromJson(Map<String, dynamic> json) => MandRoundLog(
        level: PromptLevel.tryParse(json['level']?.toString()) ??
            PromptLevel.f,
        reinforcerId: json['reinforcerId']?.toString(),
        ts: json['ts']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
        'level': level.code,
        'reinforcerId': reinforcerId,
        'ts': ts,
      };
}

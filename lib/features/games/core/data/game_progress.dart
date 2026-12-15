import 'game_event.dart';

/// 每游戏进度：当前关卡 id + g1 连续正确计数。
class GameProgress {
  const GameProgress({required this.levelId, this.streak = 0});

  final String levelId;
  final int streak;

  Map<String, dynamic> toJson() => {'levelId': levelId, 'streak': streak};

  factory GameProgress.fromJson(Map<String, dynamic> json) {
    return GameProgress(
      levelId: json['levelId'] is String ? json['levelId'] as String : '',
      streak: json['streak'] is num ? (json['streak'] as num).toInt() : 0,
    );
  }

  GameProgress copyWith({String? levelId, int? streak}) => GameProgress(
        levelId: levelId ?? this.levelId,
        streak: streak ?? this.streak,
      );

  @override
  bool operator ==(Object other) =>
      other is GameProgress &&
      other.levelId == levelId &&
      other.streak == streak;

  @override
  int get hashCode => Object.hash(levelId, streak);
}

String _nextLevelId(List<String> levelIds, String currentLevelId) {
  if (levelIds.isEmpty) return currentLevelId;
  final index = levelIds.indexOf(currentLevelId);
  if (index < 0) return levelIds.first;
  if (index >= levelIds.length - 1) return levelIds.last;
  return levelIds[index + 1];
}

/// 一轮 Trial 结束后的进度结算（§5.8）。
///
/// - `roundCompleted=false`：中途退出，不改变进度与 streak。
/// - `passType` 为空（g2–g5）：完成一轮即过关。
GameProgress settleRoundProgress({
  required List<String> levelIds,
  required GameProgress current,
  required bool roundCompleted,
  String? passType,
  int passCount = 0,
  List<GameEvent> roundEvents = const [],
  int trialsPerRound = 0,
}) {
  if (!roundCompleted) return current;
  if (passType == null || passType.isEmpty) {
    return GameProgress(
      levelId: _nextLevelId(levelIds, current.levelId),
      streak: 0,
    );
  }
  switch (passType) {
    case 'streak':
      var streak = current.streak;
      for (final event in roundEvents) {
        if (event.result == GameResult.independent) {
          streak += 1;
        } else {
          streak = 0;
        }
      }
      final need = passCount <= 0 ? 1 : passCount;
      if (streak >= need) {
        return GameProgress(
          levelId: _nextLevelId(levelIds, current.levelId),
          streak: 0,
        );
      }
      return GameProgress(levelId: current.levelId, streak: streak);
    case 'vocal_or_calm':
      final anyVocal = roundEvents.any((e) => e.vocal);
      final allDone =
          trialsPerRound > 0 && roundEvents.length >= trialsPerRound;
      if (anyVocal || allDone) {
        return GameProgress(
          levelId: _nextLevelId(levelIds, current.levelId),
          streak: 0,
        );
      }
      return current;
    case 'parent_judge':
      return GameProgress(
        levelId: _nextLevelId(levelIds, current.levelId),
        streak: 0,
      );
    default:
      return GameProgress(
        levelId: _nextLevelId(levelIds, current.levelId),
        streak: 0,
      );
  }
}

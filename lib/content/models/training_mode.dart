/// 三档训练模式（对应原版 G101Setting 的三个 toggle）。
///
/// - teachEasy 教学初：单个内容强制选择、固定顺序逐题教、多引导（示范卡+手指引导）。
/// - teachHard 教学高：单个内容、题量/难度更高、引导减少。
/// - general 泛化：内容池 ≥2、randomShuffle 洗牌随机训练。
enum TrainingMode { teachEasy, teachHard, general }

extension TrainingModeX on TrainingMode {
  /// 回合题干前的模式标签：「教学：」「泛化：」。
  String get label => switch (this) {
        TrainingMode.teachEasy => '教学：',
        TrainingMode.teachHard => '教学：',
        TrainingMode.general => '泛化：',
      };

  String get serializedName => switch (this) {
        TrainingMode.teachEasy => 'teachEasy',
        TrainingMode.teachHard => 'teachHard',
        TrainingMode.general => 'general',
      };

  static TrainingMode tryParse(Object? value) => switch (value?.toString()) {
        'teachEasy' => TrainingMode.teachEasy,
        'teachHard' => TrainingMode.teachHard,
        'general' => TrainingMode.general,
        _ => TrainingMode.teachEasy,
      };
}

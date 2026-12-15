/// 三档训练模式（对应原版 G101Setting 的三个 toggle）。
///
/// - teachEasy 教学初：单个内容强制选择、固定顺序逐题教、多引导（示范卡+手指引导）。
/// - teachHard 教学高：单个内容、题量/难度更高、引导减少。
/// - general 泛化：内容池 ≥2、randomShuffle 洗牌随机训练。
enum TrainingMode { teachEasy, teachHard, general }

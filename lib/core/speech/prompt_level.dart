/// 提示等级（P/E/F 三级，沿用竞品评估模块的约定，规格 §6）：
/// - P 无提示独立完成；
/// - E 手势/辅助提示后完成；
/// - F 示范后完成，或未完成。
///
/// 记录口径：每次尝试记录「最少提示等级」，对错只是提示等级的副产品。
enum PromptLevel {
  p,
  e,
  f;

  /// 落盘/上屏用的单字母编码（P/E/F）。
  String get code => name.toUpperCase();

  /// 完成判定：P/E 视为完成，F 视为未完成（认一认 F 会跳过该词）。
  bool get isCompleted => this != PromptLevel.f;

  static PromptLevel? tryParse(String? raw) {
    switch (raw?.trim().toUpperCase()) {
      case 'P':
        return PromptLevel.p;
      case 'E':
        return PromptLevel.e;
      case 'F':
        return PromptLevel.f;
      default:
        return null;
    }
  }
}

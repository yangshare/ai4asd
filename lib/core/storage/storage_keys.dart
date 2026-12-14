/// 本地存储键域（shared_preferences 前缀分组设计）。
///
/// 原版键名还原自情报 01/02/06 文档（StorageMgr 分散键），此处按域前缀化：
/// - `settings.*`   全局设置（即时持久化，无保存按钮）
/// - `progress.<courseId>.*`  每课程训练参数（中断恢复：重进跳过设置面板）
/// - `profile.*`    孩子档案（替代账号体系）
/// - `favorites`    收藏课程列表（纯本地，无同步）
/// - `agreement`    协议同意标记
class StorageKeys {
  StorageKeys._();

  // ---- settings.* ----
  static const settingsMusic = 'settings.music';
  static const settingsEffect = 'settings.effect';
  static const settingsAutoHint = 'settings.autoHint';
  static const settingsAnswerConfirm = 'settings.answerConfirm';
  static const settingsAutoClock = 'settings.autoClock';

  // ---- progress.<courseId>.* ----
  static String progressSceneMode(String courseId) =>
      'progress.$courseId.sceneMode';
  static String progressSceneGrade(String courseId) =>
      'progress.$courseId.sceneGrade';
  static String progressCardCount(String courseId) =>
      'progress.$courseId.cardCount';
  static String progressSelectedContents(String courseId) =>
      'progress.$courseId.selectedContents';
  static String progressSettingSaved(String courseId) =>
      'progress.$courseId.settingSaved';

  // ---- profile.* ----
  static const profileNickname = 'profile.nickname';
  static const profileAgeBand = 'profile.ageBand';
  static const profileFirstDay = 'profile.firstDay';

  // ---- 其他 ----
  static const favorites = 'favorites';
  static const agreement = 'agreement';
  static const locale = 'locale';

  // ---- words.* ----
  static const seedMasteredWords = 'words.seedMastered';
  static const wordsDisabled = 'words.disabled';

  // ---- settings.tier ----
  static const settingsTier = 'settings.tier';

  // ---- settings.instructionSteps ----
  /// 听指令当前步数（1 一步 / 2 两步），只在生成新计划时改写。
  static const settingsInstructionSteps = 'settings.instructionSteps';

  // ---- today.*（当日计划与进度，跨天重算） ----
  static const todayDay = 'today.day';
  static const todayPlan = 'today.plan';
  static const todaySayCursor = 'today.sayCursor';
  static const todaySayDone = 'today.sayDone';
  static const todayMandDone = 'today.mandDone';
  static const todayMandSkipped = 'today.mandSkipped';
  static const todayMandLog = 'today.mandLog';
  static const todayMandReinforcers = 'today.mandReinforcers';
  static const todayInstructionCursor = 'today.instructionCursor';
  static const todayInstructionDone = 'today.instructionDone';
  static const todayInstructionSkipped = 'today.instructionSkipped';
  static const todayCompletions = 'today.completions';

  // ---- mand.*（提要求跨天记录） ----
  /// 最近跳过提要求的日期（JSON 数组，只保留近 30 天），用于连续跳过判断。
  static const mandSkipDays = 'mand.skipDays';

  // ---- hints.*（今日页轻提示，按天关闭） ----
  static const hintsReevalDismissed = 'hints.reevalDismissed';
  static const hintsSaturationDismissed = 'hints.saturationDismissed';
}

/// 2 秒答题防抖锁（对应原版 enableAnswer + lastClickTime，
/// 文案「不要点太快哦，请稍等2秒！」t2:3122）。
///
/// 语义：两次有效提交之间至少间隔 [minInterval]；
/// 窗口内的提交被拒绝（调用方负责 toast 提示）。
/// 时间源可注入（单测用 fake clock，不真 sleep）。
class AnswerGuard {
  AnswerGuard({
    DateTime Function()? now,
    this.minInterval = const Duration(seconds: 2),
  }) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final Duration minInterval;

  DateTime _lastAcquire = DateTime.fromMillisecondsSinceEpoch(0);

  /// 尝试获取提交资格：true=放行（记录本次时间）；false=防抖窗口内拒绝。
  bool tryAcquire() {
    final t = _now();
    if (t.difference(_lastAcquire) < minInterval) {
      return false;
    }
    _lastAcquire = t;
    return true;
  }

  /// 回合切换时重置（新回合立即可答）。
  void reset() =>
      _lastAcquire = DateTime.fromMillisecondsSinceEpoch(0);
}

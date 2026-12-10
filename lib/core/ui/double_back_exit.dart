import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app_toast.dart';

/// 双击返回退出包装（对应原版 KeyBoardListener 的两级退出文案）：
/// 首次按返回提示「再按一次退出」，2 秒内再按一次真正退出。
class DoubleBackExit extends StatefulWidget {
  const DoubleBackExit({super.key, required this.child});

  final Widget child;

  @override
  State<DoubleBackExit> createState() => _DoubleBackExitState();
}

class _DoubleBackExitState extends State<DoubleBackExit> {
  DateTime _lastBack = DateTime.fromMillisecondsSinceEpoch(0);

  Future<bool> _onWillPop() async {
    final now = DateTime.now();
    final inWindow = now.difference(_lastBack) < const Duration(seconds: 2);
    _lastBack = now;
    if (inWindow) {
      await SystemNavigator.pop();
      return false;
    }
    AppToast.show(context, '再按一次退出');
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onWillPop();
      },
      child: widget.child,
    );
  }
}

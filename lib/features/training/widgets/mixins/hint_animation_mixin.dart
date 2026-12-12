import 'package:material_ui/material_ui.dart';

/// 提示动画 mixin：卡片闪烁（blinkCard）+ 弹跳强调（bounceEffect）
/// 的统一入口（对应原版 fingerGuide/autoHint 的闪烁提示形态）。
mixin HintAnimationMixin<T extends StatefulWidget> on State<T>
    implements TickerProvider {
  AnimationController? _blinkController;

  /// 启动闪烁：每帧交替 0.35~1.0 透明度，循环 3 次后停。
  Animation<double> startBlink() {
    _blinkController?.dispose();
    final controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
      value: 1.0,
    );
    _blinkController = controller;
    controller.repeat(reverse: true, min: 0.35, max: 1.0);
    return controller;
  }

  void stopBlink() {
    _blinkController?.stop();
    _blinkController?.dispose();
    _blinkController = null;
  }

  @override
  void dispose() {
    _blinkController?.dispose();
    _blinkController = null;
    super.dispose();
  }
}

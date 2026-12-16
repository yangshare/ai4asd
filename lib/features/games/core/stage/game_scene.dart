import 'package:material_ui/material_ui.dart';

import 'game_stage.dart';

/// 游戏场景分层：背景铺满整个舞台，内容位于居中的 1920×1200 安全区；
/// 可选 veil 覆盖整个舞台，overlay 与安全区共用同一缩放坐标系。
class GameScene extends StatelessWidget {
  const GameScene({
    super.key,
    required this.background,
    required this.child,
    this.veil,
    this.overlay,
  });

  final Widget background;
  final Widget child;
  final Widget? veil;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(child: background),
        Positioned.fill(child: _ContentSafeArea(child: child)),
        if (veil != null) Positioned.fill(child: veil!),
        if (overlay != null)
          Positioned.fill(child: _ContentSafeArea(child: overlay!)),
      ],
    );
  }
}

class _ContentSafeArea extends StatelessWidget {
  const _ContentSafeArea({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: GameStage.designWidth,
          height: GameStage.designHeight,
          child: child,
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

/// 按矩形宽高的百分比向四周外扩（15%/20% 命中区判定共用）。
Rect inflateByPercent(Rect rect, double percent) {
  final dx = rect.width * percent;
  final dy = rect.height * percent;
  return Rect.fromLTRB(
    rect.left - dx,
    rect.top - dy,
    rect.right + dx,
    rect.bottom + dy,
  );
}

/// 1920×1200 设计坐标舞台：等比例 contain 缩放 + 深色 letterbox。
class GameStage extends StatelessWidget {
  const GameStage({super.key, required this.child});

  final Widget child;

  static const double width = 1920;
  static const double height = 1200;

  /// 全局坐标 → 1920×1200 设计坐标（用于需要从 RenderBox 换算的场景）。
  static Offset globalToDesign(BuildContext context, Offset globalOffset) {
    final render = context.findRenderObject();
    if (render is! RenderBox) return globalOffset;
    final local = render.globalToLocal(globalOffset);
    final scaleX = render.size.width / width;
    final scaleY = render.size.height / height;
    return Offset(local.dx / scaleX, local.dy / scaleY);
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(width: width, height: height, child: child),
      ),
    );
  }
}

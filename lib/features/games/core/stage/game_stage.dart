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

import 'package:material_ui/material_ui.dart';

/// 16:9 固定舞台适配：设计坐标 1280×720（原版 OrientationAdapter 的
/// 设计分辨率），letterbox 缩放到任意屏幕。
///
/// 业务布局一律按 1280×720 设计稿写死尺寸，Stage 负责缩放——
/// 避免响应式布局碎片化。
class Stage extends StatelessWidget {
  const Stage({super.key, required this.child});

  final Widget child;

  static const double designWidth = 1280;
  static const double designHeight = 720;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: designWidth,
          height: designHeight,
          child: child,
        ),
      ),
    );
  }
}

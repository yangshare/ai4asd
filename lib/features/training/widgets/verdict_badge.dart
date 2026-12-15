import 'package:material_ui/material_ui.dart';

import '../engine/judging.dart';

/// 答对/答错瞬时反馈徽标（对=绿色勾；错=红色叉）。
///
/// 由模板叠加在目标卡片内（`Positioned.fill`）：不改变卡片布局、不拦截点击。
/// [kind] 非空必填；仅 correct / incorrect 渲染图标，skipped 渲染空占位
/// （引擎对 skipped 本就立即切题，不会出现该值）。
class VerdictBadge extends StatelessWidget {
  const VerdictBadge({super.key, required this.kind});

  final VerdictKind kind;

  @override
  Widget build(BuildContext context) {
    if (kind == VerdictKind.skipped) return const SizedBox.shrink();
    return IgnorePointer(
      child: Center(
        child: Icon(
          kind == VerdictKind.correct ? Icons.check_circle : Icons.cancel,
          size: 120,
          color: kind == VerdictKind.correct
              ? const Color(0xAA4CAF50)
              : const Color(0x99E53935),
        ),
      ),
    );
  }
}

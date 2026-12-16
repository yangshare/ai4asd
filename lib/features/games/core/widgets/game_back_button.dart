import 'package:material_ui/material_ui.dart';

import 'game_pressable.dart';

/// 常驻可见返回按钮：120×120 白色圆底 + 灰色 reply 图标，轻点返回。
class GameBackButton extends StatelessWidget {
  const GameBackButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '返回',
      child: GamePressable(
        onTap: onTap,
        child: Container(
          width: 120,
          height: 120,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xE0FFFFFF),
            boxShadow: [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: const Icon(Icons.reply, size: 64, color: Color(0xFF6D6D6D)),
        ),
      ),
    );
  }
}

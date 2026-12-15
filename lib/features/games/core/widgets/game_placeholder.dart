import 'package:material_ui/material_ui.dart';

/// 缺图占位块：纯色圆角块 + 素材 ID 小字（仅占位时可见）。
class GamePlaceholder extends StatelessWidget {
  const GamePlaceholder({
    super.key,
    required this.ref,
    required this.width,
    required this.height,
  });

  final String ref;
  final double width;
  final double height;

  static const List<Color> _palette = [
    Color(0xFFFFB74D),
    Color(0xFF81C784),
    Color(0xFF64B5F6),
    Color(0xFFE57373),
    Color(0xFFBA68C8),
    Color(0xFF4DD0E1),
    Color(0xFFFFD54F),
    Color(0xFFA1887F),
  ];

  @override
  Widget build(BuildContext context) {
    final color = _palette[ref.hashCode.abs() % _palette.length];
    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.all(12),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Text(
        ref,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
    );
  }
}

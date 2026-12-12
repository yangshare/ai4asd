import 'package:material_ui/material_ui.dart';

/// 缺图占位卡面：按 label 哈希取色 + 首字大写展示。
///
/// 题面图片素材未到位期间的兜底渲染（情报风险#6）。
class PlaceholderImage extends StatelessWidget {
  const PlaceholderImage({super.key, required this.label, this.size = 96});

  final String label;
  final double size;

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
    final color = _palette[(label.hashCode.abs()) % _palette.length];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: Text(
        label.isEmpty ? '?' : label.characters.first.toUpperCase(),
        style: const TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// 卡面图加载：有 url 走 Image.asset（本地 assets 约定），缺图回落占位。
/// url 解析收敛到此处（素材后补只换数据不改 UI）。
class CardImage extends StatelessWidget {
  const CardImage({super.key, required this.url, required this.label,
      this.size = 96});

  final String? url;
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = resolveCardAsset(url);
    if (asset == null) {
      return PlaceholderImage(label: label, size: size);
    }
    return Image.asset(
      asset,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => PlaceholderImage(label: label, size: size),
    );
  }

  /// 'cards/白菜.png'（内容包相对路径）→ 'assets/content/cards/白菜.png'；
  /// null/空 → null（占位）。
  static String? resolveCardAsset(String? url) {
    if (url == null || url.trim().isEmpty) return null;
    final p = url.trim();
    if (p.startsWith('assets/')) return p;
    return 'assets/content/$p';
  }
}

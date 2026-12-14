import 'package:material_ui/material_ui.dart';

/// 今日页轻提示横幅：信息图标 + 文案 + 关闭按钮。
///
/// 整条可点（[onTap] 跳到对应任务/页面）；右侧关闭按钮按天收起提示。
/// 只占一行高度，不阻塞下方任务卡片。
class HintBanner extends StatelessWidget {
  const HintBanner({
    super.key,
    required this.message,
    required this.onDismiss,
    this.onTap,
  });

  final String message;
  final VoidCallback? onTap;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFFF3E0),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          child: Row(
            children: [
              const Icon(Icons.info_outline, color: Color(0xFFE65100)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(message, style: const TextStyle(fontSize: 16)),
              ),
              IconButton(
                tooltip: '关闭提示',
                icon: const Icon(Icons.close),
                onPressed: onDismiss,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

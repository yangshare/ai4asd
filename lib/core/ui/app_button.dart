import 'package:material_ui/material_ui.dart';

/// 统一按钮：防二连点 + 可选点击音（对应原版 BtnCommonEventMgr
/// 的 isPreventSecondClick + BtnCommonSoundEventPlugin）。
///
/// 防抖窗口内重复点击直接吞掉（不回调）；点击音由 [onTap] 调用方
/// 或外部 AudioService 处理，本组件保持零依赖。
class AppButton extends StatefulWidget {
  const AppButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.debounceMs = 600,
    this.style,
    this.padding,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final int debounceMs;
  final ButtonStyle? style;
  final EdgeInsetsGeometry? padding;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  DateTime _lastTap = DateTime.fromMillisecondsSinceEpoch(0);

  void _handleTap() {
    final now = DateTime.now();
    if (now.difference(_lastTap).inMilliseconds < widget.debounceMs) {
      return; // 防二连点：吞掉。
    }
    _lastTap = now;
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return FilledButton(
      onPressed: enabled ? _handleTap : null,
      style: widget.style ??
          FilledButton.styleFrom(
            padding: widget.padding ??
                const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
      child: widget.child,
    );
  }
}

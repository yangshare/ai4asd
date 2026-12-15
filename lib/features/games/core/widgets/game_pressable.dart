import 'package:material_ui/material_ui.dart';

/// 统一按下反馈：onTapDown 立即缩放（≤100ms），松手复原并回调 onTap。
class GamePressable extends StatefulWidget {
  const GamePressable({
    super.key,
    required this.onTap,
    required this.child,
    this.pressedScale = 0.96,
    this.duration = const Duration(milliseconds: 80),
  });

  final VoidCallback? onTap;
  final Widget child;
  final double pressedScale;
  final Duration duration;

  @override
  State<GamePressable> createState() => _GamePressableState();
}

class _GamePressableState extends State<GamePressable> {
  bool _down = false;

  void _setDown(bool value) {
    if (_down == value || !mounted) return;
    setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _setDown(true) : null,
      onTapUp: enabled ? (_) => _setDown(false) : null,
      onTapCancel: enabled ? () => _setDown(false) : null,
      onTap: enabled
          ? () {
              _setDown(false);
              widget.onTap!.call();
            }
          : null,
      child: AnimatedScale(
        scale: _down ? widget.pressedScale : 1.0,
        duration: widget.duration,
        child: widget.child,
      ),
    );
  }
}

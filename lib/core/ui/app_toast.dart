import 'package:material_ui/material_ui.dart';

/// 轻提示（对应原版队列式 Toast）。
///
/// 用法：AppToast.show(context, '不要点太快哦，请稍等2秒！')
class AppToast {
  AppToast._();

  static OverlayEntry? _current;

  static void show(BuildContext context, String message,
      {Duration duration = const Duration(milliseconds: 1800)}) {
    _current?.remove();
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    final entry = OverlayEntry(
      builder: (_) => Positioned(
        bottom: 90,
        left: 0,
        right: 0,
        child: IgnorePointer(
          child: Center(
            child: Material(
              color: Colors.black.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Text(
                  message,
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _current = entry;
    overlay.insert(entry);
    Future.delayed(duration, () {
      if (_current == entry) {
        entry.remove();
        _current = null;
      }
    });
  }
}

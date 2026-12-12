import 'package:material_ui/material_ui.dart';

/// 菊花加载层（对应原版 LoadingTips 预制体，转场/资源加载时遮罩）。
class LoadingTips {
  LoadingTips._();

  static OverlayEntry? _current;

  static void show(BuildContext context, {String text = '加载中...'}) {
    if (_current != null) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final entry = OverlayEntry(
      builder: (_) => Positioned.fill(
        child: ColoredBox(
          color: Colors.black.withValues(alpha: 0.35),
          child: Center(
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  Text(text),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    _current = entry;
    overlay.insert(entry);
  }

  static void hide() {
    _current?.remove();
    _current = null;
  }
}

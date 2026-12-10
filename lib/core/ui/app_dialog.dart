import 'package:material_ui/material_ui.dart';

/// 通用确认对话框（对应原版 UIDialogWindow：
/// pu_labelTitle / pu_labelText / pu_btnOK / pu_btnCancel 四件套）。
Future<void> showAppDialog(
  BuildContext context, {
  required String title,
  required String content,
  String confirmText = '确定',
  String? cancelText,
  VoidCallback? onConfirm,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(content),
      actions: [
        if (cancelText != null)
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(cancelText),
          ),
        FilledButton(
          onPressed: () {
            Navigator.of(ctx).pop();
            onConfirm?.call();
          },
          child: Text(confirmText),
        ),
      ],
    ),
  );
}

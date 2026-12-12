import 'package:material_ui/material_ui.dart';

/// 数字键盘（对应原版 UIParentAuth 的 btnN0~btnN9/btnDel/btnClear）。
class NumberPad extends StatelessWidget {
  const NumberPad({
    super.key,
    required this.onKey,
    required this.onDelete,
    required this.onClear,
    this.keyHeight = 52,
  });

  final ValueChanged<String> onKey;
  final VoidCallback onDelete;
  final VoidCallback onClear;
  final double keyHeight;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final k in row)
                _pad(context, k, () => onKey(k)),
            ],
          ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _pad(context, '清空', onClear),
            _pad(context, '0', () => onKey('0')),
            _pad(context, '⌫', onDelete),
          ],
        ),
      ],
    );
  }

  Widget _pad(BuildContext context, String label, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.all(4),
      child: SizedBox(
        width: 64,
        height: keyHeight,
        child: OutlinedButton(
          onPressed: onTap,
          child: Text(label, style: const TextStyle(fontSize: 18)),
        ),
      ),
    );
  }
}

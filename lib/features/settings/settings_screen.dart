import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'settings_controller.dart';

/// 设置页（对应原版 UIUserSetting，五开关即改即存、无保存按钮）。
/// - 音乐/背景音乐 switchMusic、音效 switchEffect
/// - 自动提示 autoHintSwitch、答题确认 answerConfirmSwitch、自动打卡 autoClockSwitch
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        children: [
          _SwitchRow(
            icon: Icons.music_note,
            title: '背景音乐',
            value: s.music,
            onChanged: notifier.setMusic,
          ),
          _SwitchRow(
            icon: Icons.notifications_active,
            title: '音效',
            value: s.effect,
            onChanged: notifier.setEffect,
          ),
          const Divider(),
          _SwitchRow(
            icon: Icons.lightbulb,
            title: '自动提示',
            subtitle: '回答超时或答错时自动高亮提示',
            value: s.autoHint,
            onChanged: notifier.setAutoHint,
          ),
          _SwitchRow(
            icon: Icons.touch_app,
            title: '答题确认',
            subtitle: '答题前确认，防止误触',
            value: s.answerConfirm,
            onChanged: notifier.setAnswerConfirm,
          ),
          _SwitchRow(
            icon: Icons.timer,
            title: '语音倒计时',
            subtitle: '倒计时结束自动开始语音识别（预留）',
            value: s.autoClock,
            onChanged: notifier.setAutoClock,
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.spellcheck, color: Color(0xFF8D6E63)),
            title: const Text('词库管理'),
            subtitle: const Text(
              '停用不相关的词 / 标记已会',
              style: TextStyle(fontSize: 12),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/settings/words'),
          ),
          const Divider(),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              '图卡素材：ARASAAC（arasaac.org），CC BY-NC-SA 4.0；'
              '作者 Sergio Palao；版权归阿拉贡政府（西班牙）。',
              style: TextStyle(fontSize: 12, color: Color(0xFF8D6E63)),
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: const Color(0xFF8D6E63)),
      title: Text(title),
      subtitle: subtitle != null
          ? Text(subtitle!, style: const TextStyle(fontSize: 12))
          : null,
      trailing: Switch(value: value, onChanged: onChanged),
    );
  }
}

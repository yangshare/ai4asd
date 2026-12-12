import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';

/// 孩子档案控制器（替代账号体系：小名 + 年龄段，本地存储）。
class ProfileController extends Notifier<ProfileState> {
  @override
  ProfileState build() {
    final prefs = ref.read(sharedPrefsProvider);
    ref.keepAlive();
    return ProfileState(
      nickname: prefs.getString(StorageKeys.profileNickname),
      ageBand: prefs.getString(StorageKeys.profileAgeBand),
    );
  }

  Future<void> setNickname(String nickname) async {
    state = ProfileState(nickname: nickname, ageBand: state.ageBand);
    await ref
        .read(sharedPrefsProvider)
        .setString(StorageKeys.profileNickname, nickname);
  }

  Future<void> setAgeBand(String band) async {
    state = ProfileState(nickname: state.nickname, ageBand: band);
    await ref
        .read(sharedPrefsProvider)
        .setString(StorageKeys.profileAgeBand, band);
  }
}

class ProfileState {
  const ProfileState({this.nickname, this.ageBand});

  final String? nickname;
  final String? ageBand;
}

final profileProvider =
    NotifierProvider<ProfileController, ProfileState>(ProfileController.new);

/// 孩子档案页（对应原版 UIUserService 的本地化裁剪：砍会员/客服/账号，
/// 保留小名/年龄段 + 家长门禁入口）。
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  static const List<String> _ageBands = [
    '1岁（0~12月）',
    '2岁（13~24月）',
    '3岁（25~36月）',
    '4岁（37~48月）',
    '5岁（49~60月）',
    '6岁（61~72月）',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('家长中心')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.child_care,
                  color: Color(0xFF81C784), size: 34),
              title: Text(profile.nickname?.isEmpty != false
                  ? '设置孩子小名'
                  : '小名：${profile.nickname}'),
              subtitle: Text(profile.ageBand ?? '设置年龄段'),
              onTap: () => _editNickname(context, ref),
            ),
          ),
          const SizedBox(height: 8),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text('年龄段',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ),
          RadioGroup<String>(
            groupValue: profile.ageBand,
            onChanged: (v) =>
                ref.read(profileProvider.notifier).setAgeBand(v!),
            child: Column(
              children: [
                ..._ageBands.map((band) => RadioListTile<String>(
                      value: band,
                      title: Text(band),
                    )),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _editNickname(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController(
        text: ref.read(profileProvider).nickname ?? '');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('孩子小名'),
        content: TextField(
          controller: controller,
          decoration:
              const InputDecoration(hintText: '语音对话与识别中会用到'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              ref
                  .read(profileProvider.notifier)
                  .setNickname(controller.text.trim());
              Navigator.of(ctx).pop();
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }
}


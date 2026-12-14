import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../content/models/training_mode.dart';
import '../../../core/storage/prefs_service.dart';
import '../../../core/storage/storage_keys.dart';
import '../../../core/ui/app_button.dart';
import 'engine/round_engine.dart';
import 'engine/session_assembler.dart';
import 'training_screen.dart';

/// 训练设置面板（对应原版 G101Setting/GSceneSetting）。
///
/// 三档 toggle（toggleTeachEasy/toggleTeachHard/toggleGeneral）+ 内容多选
/// + 卡数档位（2/3/4 张）；「开始」写入 progress.* 键族（即时持久化，
/// 中断恢复 = 重进读键跳过本面板）。
class SettingPanel extends ConsumerStatefulWidget {
  const SettingPanel({
    super.key,
    required this.courseId,
    required this.courseName,
  });

  final String courseId;
  final String courseName;

  @override
  ConsumerState<SettingPanel> createState() => _SettingPanelState();
}

class _SettingPanelState extends ConsumerState<SettingPanel> {
  TrainingMode _mode = TrainingMode.teachEasy;
  final Set<String> _selected = {};
  int _cardCount = 3;

  @override
  void initState() {
    super.initState();
    // 恢复上次选择（sceneModeKey/cardCountKey/selectedContents）。
    WidgetsBinding.instance.addPostFrameCallback((_) => _restore());
  }

  void _restore() {
    final prefs = ref.read(sharedPrefsProvider);
    final savedMode =
        prefs.getString(StorageKeys.progressSceneMode(widget.courseId));
    setState(() {
      _mode = TrainingModeX.tryParse(savedMode);
      _cardCount = prefs.getInt(StorageKeys.progressCardCount(widget.courseId),
          fallback: 3);
      _selected
        ..clear()
        ..addAll(
            prefs.getStringList(StorageKeys.progressSelectedContents(widget.courseId)));
    });
  }

  @override
  Widget build(BuildContext context) {
    // 可选内容 = 回合池的 contentKey 去重（mock：词表单词；服务端：内容 id）。
    final poolAsync =
        ref.watch(coursePoolProviderFamily(widget.courseId));
    final contents = poolAsync.value?.roundPool
            .map((r) => r.contentKey)
            .where((k) => k.isNotEmpty)
            .toSet()
            .toList() ??
        const <String>[];

    // 矮窗口（桌面端窗口拉矮/小屏）下整页可滚动：能放下时仍按原布局把
    // 「开始」撑到底部（IntrinsicHeight+Expanded），放不下时滚动而不是溢出。
    return LayoutBuilder(
      builder: (context, constraints) {
        final minContentHeight =
            constraints.maxHeight > 48 ? constraints.maxHeight - 48 : 0.0;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minContentHeight),
            child: IntrinsicHeight(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('「${widget.courseName}」训练设置',
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  const Text(
                    '教学模式：选择某1个内容强化训练。  泛化模式：所选内容中随机训练。',
                    style: TextStyle(fontSize: 14, color: Color(0xFF757575)),
                  ),
                  const SizedBox(height: 12),
                  // 三档模式。
                  SegmentedButton<TrainingMode>(
                    segments: const [
                      ButtonSegment(
                          value: TrainingMode.teachEasy, label: Text('教学初')),
                      ButtonSegment(
                          value: TrainingMode.teachHard, label: Text('教学高')),
                      ButtonSegment(
                          value: TrainingMode.general, label: Text('泛化')),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (s) => setState(() => _mode = s.first),
                  ),
                  const SizedBox(height: 16),
                  // 内容选择（wrap 多选 chips）。
                  Expanded(
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final content in contents)
                          FilterChip(
                            label: Text(content),
                            selected: _selected.contains(content),
                            onSelected: (v) => setState(() {
                              // 教学模式强制单选：「教学模式，只能选择一个学习内容哦！」
                              if (_mode != TrainingMode.general && v) {
                                _selected
                                  ..clear()
                                  ..add(content);
                              } else {
                                v
                                    ? _selected.add(content)
                                    : _selected.remove(content);
                              }
                            }),
                          ),
                      ],
                    ),
                  ),
                  // 卡数档位（2/3/4 张）。
                  Row(
                    children: [
                      const Text('候选卡数：', style: TextStyle(fontSize: 16)),
                      for (final n in const [2, 3, 4])
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: ChoiceChip(
                            label: Text('$n张'),
                            selected: _cardCount == n,
                            onSelected: (_) => setState(() => _cardCount = n),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: AppButton(
                      onPressed: () => _start(),
                      child: const Text('开始', style: TextStyle(fontSize: 20)),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _start() async {
    final engine = ref.read(roundEngineProvider.notifier);
    final poolAsync =
        ref.read(coursePoolProviderFamily(widget.courseId));
    final pool = poolAsync.value;
    if (pool == null) return;

    // 持久化 progress.* 键族（原版写入时机表：设置页点「开始」）。
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setString(
        StorageKeys.progressSceneMode(widget.courseId), _mode.serializedName);
    await prefs.setInt(
        StorageKeys.progressCardCount(widget.courseId), _cardCount);
    await prefs.setStringList(
        StorageKeys.progressSelectedContents(widget.courseId),
        _selected.toList());
    await prefs.setBool(
        StorageKeys.progressSettingSaved(widget.courseId), true);

    engine.confirmSetup(TrainingConfig(
      courseId: widget.courseId,
      categoryId: pool.categoryId,
      mode: _mode,
      selectedContents: _selected.toList(),
      cardCount: _cardCount,
    ));
  }
}

import 'dart:math';

import '../core/config/g2_config.dart';

class G2Prompt {
  const G2Prompt({
    required this.key,
    required this.voiceRef,
    required this.text,
    required this.action,
    required this.optionIds,
    required this.targetIds,
    required this.zone,
    required this.drag,
  });

  final String key;
  final String voiceRef;
  final String text;
  /// tap / putin / give / color / seq / category
  final String action;
  final List<String> optionIds;
  final List<String> targetIds;
  /// 'basket' | 'huihui' | null（点选）
  final String? zone;
  final bool drag;
}

/// 由 g2 配置推导 L1–L5 指令题；不可用指令键（askVoices/askTexts 缺一）跳过。
class G2PromptBuilder {
  G2PromptBuilder({required this.config, Random? random})
      : random = random ?? Random();

  final G2Config config;
  final Random random;

  bool _usable(String key) =>
      config.askVoices.containsKey(key) && config.askTexts.containsKey(key);

  G2Prompt? build(G2LevelConfig level, {void Function(String)? onIssue}) {
    switch (level.template) {
      case 'tap':
        return _buildTap(level, onIssue);
      case 'putin_or_give':
        return _buildPutinOrGive(level, onIssue);
      case 'color':
        return _buildColor(level, onIssue);
      case 'seq':
        return _buildSeq(level, onIssue);
      case 'category':
        return _buildCategory(level, onIssue);
      default:
        onIssue?.call('g2 未知模板: ${level.template}');
        return null;
    }
  }

  G2Prompt? _make({
    required String key,
    required String action,
    required List<String> optionIds,
    required List<String> targetIds,
    required String? zone,
    required bool drag,
    void Function(String)? onIssue,
  }) {
    if (!_usable(key)) {
      onIssue?.call('g2 指令键不可用（askVoices/askTexts 缺一）: $key');
      return null;
    }
    final options = List<String>.from(optionIds)..shuffle(random);
    return G2Prompt(
      key: key,
      voiceRef: config.askVoices[key]!,
      text: config.askTexts[key]!,
      action: action,
      optionIds: options,
      targetIds: List<String>.from(targetIds),
      zone: zone,
      drag: drag,
    );
  }

  List<String> _pickDistractors({
    required List<G2Item> excludedLabels,
    required List<String> excludedIds,
    required int count,
  }) {
    if (count <= 0) return const [];
    final excludedLabelSet = excludedLabels.map((e) => e.label).toSet();
    final pool = config.items
        .where((item) =>
            !excludedIds.contains(item.id) &&
            !excludedLabelSet.contains(item.label))
        .toList()
      ..shuffle(random);
    return pool.take(count).map((e) => e.id).toList();
  }

  G2Item? _firstByVoiceKey(String voiceKey) {
    for (final item in config.items) {
      if (item.voiceKey == voiceKey) return item;
    }
    return null;
  }

  G2Prompt? _buildTap(G2LevelConfig level, void Function(String)? onIssue) {
    final candidates = <G2Item>[];
    for (final item in config.items) {
      if (item.voiceKey.isEmpty) continue;
      final key = 'tap_${item.voiceKey}';
      if (_usable(key)) {
        candidates.add(item);
      } else {
        onIssue?.call('g2 跳过不可用候选: $key');
      }
    }
    if (candidates.isEmpty) {
      onIssue?.call('g2 tap 无可用候选');
      return null;
    }
    final target = candidates[random.nextInt(candidates.length)];
    final distractors = _pickDistractors(
      excludedLabels: [target],
      excludedIds: [target.id],
      count: level.choices - 1,
    );
    if (distractors.length < level.choices - 1) {
      onIssue?.call('g2 tap 干扰项不足');
    }
    return _make(
      key: 'tap_${target.voiceKey}',
      action: 'tap',
      optionIds: [target.id, ...distractors],
      targetIds: [target.id],
      zone: null,
      drag: level.drag,
      onIssue: onIssue,
    );
  }

  G2Prompt? _buildPutinOrGive(
    G2LevelConfig level,
    void Function(String)? onIssue,
  ) {
    final candidates = <({G2Item item, String action, String key, String zone})>[];
    for (final item in config.items) {
      if (item.voiceKey.isEmpty) continue;
      final putinKey = 'putin_${item.voiceKey}';
      if (_usable(putinKey)) {
        candidates.add((
          item: item,
          action: 'putin',
          key: putinKey,
          zone: 'basket',
        ));
      }
      final giveKey = 'give_${item.voiceKey}';
      if (_usable(giveKey)) {
        candidates.add((
          item: item,
          action: 'give',
          key: giveKey,
          zone: 'huihui',
        ));
      }
    }
    if (candidates.isEmpty) {
      onIssue?.call('g2 putin_or_give 无可用候选');
      return null;
    }
    final chosen = candidates[random.nextInt(candidates.length)];
    final distractors = _pickDistractors(
      excludedLabels: [chosen.item],
      excludedIds: [chosen.item.id],
      count: level.choices - 1,
    );
    return _make(
      key: chosen.key,
      action: chosen.action,
      optionIds: [chosen.item.id, ...distractors],
      targetIds: [chosen.item.id],
      zone: chosen.zone,
      drag: level.drag,
      onIssue: onIssue,
    );
  }

  G2Prompt? _buildColor(G2LevelConfig level, void Function(String)? onIssue) {
    final candidates = <G2Item>[];
    for (final item in config.items) {
      final colorKey = item.colorKey;
      if (item.voiceKey.isEmpty || colorKey == null || colorKey.isEmpty) {
        continue;
      }
      final key = 'color_${colorKey}_${item.voiceKey}';
      if (_usable(key)) {
        candidates.add(item);
      } else {
        onIssue?.call('g2 跳过不可用候选: $key');
      }
    }
    if (candidates.isEmpty) {
      onIssue?.call('g2 color 无可用候选');
      return null;
    }
    final target = candidates[random.nextInt(candidates.length)];
    final distractors = _pickDistractors(
      excludedLabels: [target],
      excludedIds: [target.id],
      count: level.choices - 1,
    );
    return _make(
      key: 'color_${target.colorKey}_${target.voiceKey}',
      action: 'color',
      optionIds: [target.id, ...distractors],
      targetIds: [target.id],
      zone: null,
      drag: level.drag,
      onIssue: onIssue,
    );
  }

  G2Prompt? _buildSeq(G2LevelConfig level, void Function(String)? onIssue) {
    final seqKeys = config.askVoices.keys
        .where((key) => key.startsWith('seq_'))
        .toList()
      ..sort();
    final candidates = <({String key, G2Item a, G2Item b})>[];
    for (final key in seqKeys) {
      if (!_usable(key)) {
        onIssue?.call('g2 跳过不可用候选: $key');
        continue;
      }
      final parts = key.substring(4).split('_');
      if (parts.length != 2) {
        onIssue?.call('g2 seq 键格式非法: $key');
        continue;
      }
      final a = _firstByVoiceKey(parts[0]);
      final b = _firstByVoiceKey(parts[1]);
      if (a == null || b == null || a.id == b.id) {
        onIssue?.call('g2 seq 键找不到物品: $key');
        continue;
      }
      candidates.add((key: key, a: a, b: b));
    }
    if (candidates.isEmpty) {
      onIssue?.call('g2 seq 无可用候选');
      return null;
    }
    final chosen = candidates[random.nextInt(candidates.length)];
    final distractors = _pickDistractors(
      excludedLabels: [chosen.a, chosen.b],
      excludedIds: [chosen.a.id, chosen.b.id],
      count: max(0, level.choices - 2),
    );
    return _make(
      key: chosen.key,
      action: 'seq',
      optionIds: [chosen.a.id, chosen.b.id, ...distractors],
      targetIds: [chosen.a.id, chosen.b.id],
      zone: 'basket',
      drag: level.drag,
      onIssue: onIssue,
    );
  }

  G2Prompt? _buildCategory(
    G2LevelConfig level,
    void Function(String)? onIssue,
  ) {
    final categories = <String>[];
    for (final key in config.askVoices.keys) {
      if (!key.startsWith('cat_')) continue;
      if (!_usable(key)) {
        onIssue?.call('g2 跳过不可用候选: $key');
        continue;
      }
      final category = key.substring(4);
      if (!categories.contains(category)) categories.add(category);
    }
    if (categories.isEmpty) {
      onIssue?.call('g2 category 无可用候选');
      return null;
    }
    final category = categories[random.nextInt(categories.length)];
    final targetPool =
        config.items.where((item) => item.category == category).toList();
    final otherPool =
        config.items.where((item) => item.category != category).toList();
    if (targetPool.isEmpty || otherPool.isEmpty) {
      onIssue?.call('g2 category 物品池不足: $category');
      return null;
    }
    final chosen = <G2Item>[
      targetPool[random.nextInt(targetPool.length)],
      otherPool[random.nextInt(otherPool.length)],
    ];
    final rest = config.items.where((item) => !chosen.contains(item)).toList()
      ..shuffle(random);
    for (final item in rest) {
      if (chosen.length >= level.choices) break;
      chosen.add(item);
    }
    final targetIds = chosen
        .where((item) => item.category == category)
        .map((item) => item.id)
        .toList();
    return _make(
      key: 'cat_$category',
      action: 'category',
      optionIds: chosen.map((e) => e.id).toList(),
      targetIds: targetIds,
      zone: 'huihui',
      drag: level.drag,
      onIssue: onIssue,
    );
  }
}

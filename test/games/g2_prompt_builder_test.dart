import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/games/core/config/g2_config.dart';
import 'package:ai4asd/features/games/g2/g2_prompt_builder.dart';

void main() {
  late G2Config config;
  late G2PromptBuilder builder;

  setUp(() async {
    final raw =
        jsonDecode(File('assets/games/config/g2.json').readAsStringSync())
            as Map<String, dynamic>;
    final issues = <String>[];
    config = G2Config.fromJson(raw, issues: issues);
    expect(issues, isEmpty);
    builder = G2PromptBuilder(config: config, random: Random(3));
  });

  test('tap 只选可用键、干扰项排除同 label、选项不重复', () {
    final level = config.levelById('L1');
    for (var i = 0; i < 60; i++) {
      final prompt = builder.build(level)!;
      expect(prompt.key, startsWith('tap_'));
      expect(config.askVoices.containsKey(prompt.key), isTrue);
      expect(config.askTexts.containsKey(prompt.key), isTrue);
      expect(prompt.action, 'tap');
      expect(prompt.optionIds.length, 2);
      expect(prompt.optionIds.toSet().length, 2);
      final target = config.itemById(prompt.targetIds.single)!;
      expect(prompt.optionIds, contains(target.id));
      for (final id in prompt.optionIds) {
        final item = config.itemById(id)!;
        if (id != target.id) expect(item.label, isNot(target.label));
      }
      expect(prompt.zone, isNull);
    }
  });

  test('putin_or_give 键与区域匹配', () {
    final level = config.levelById('L2');
    for (var i = 0; i < 60; i++) {
      final prompt = builder.build(level)!;
      expect(prompt.key, anyOf(startsWith('putin_'), startsWith('give_')));
      expect(prompt.drag, isTrue);
      expect(prompt.optionIds.length, 3);
      expect(prompt.optionIds.toSet().length, 3);
      expect(prompt.zone, prompt.key.startsWith('putin_') ? 'basket' : 'huihui');
      final target = config.itemById(prompt.targetIds.single)!;
      expect(prompt.optionIds, contains(target.id));
      for (final id in prompt.optionIds) {
        final item = config.itemById(id)!;
        if (id != target.id) expect(item.label, isNot(target.label));
      }
    }
  });

  test('color 题干扰项排除同 label 颜色变体', () {
    final level = config.levelById('L3');
    for (var i = 0; i < 60; i++) {
      final prompt = builder.build(level)!;
      expect(prompt.key, startsWith('color_'));
      expect(prompt.action, 'color');
      expect(prompt.optionIds.length, 3);
      final target = config.itemById(prompt.targetIds.single)!;
      expect(prompt.optionIds, contains(target.id));
      for (final id in prompt.optionIds) {
        final item = config.itemById(id)!;
        if (id != target.id) expect(item.label, isNot(target.label));
      }
      expect(prompt.zone, isNull);
    }
  });

  test('seq 题 2 目标 + 干扰项且顺序正确', () {
    final level = config.levelById('L4');
    for (var i = 0; i < 60; i++) {
      final prompt = builder.build(level)!;
      expect(prompt.key, startsWith('seq_'));
      expect(prompt.action, 'seq');
      expect(prompt.optionIds.length, 3);
      expect(prompt.optionIds.toSet().length, 3);
      expect(prompt.targetIds.length, 2);
      expect(prompt.targetIds[0], isNot(prompt.targetIds[1]));
      final first = config.itemById(prompt.targetIds[0])!;
      final second = config.itemById(prompt.targetIds[1])!;
      expect(prompt.optionIds, containsAll([first.id, second.id]));
      for (final id in prompt.optionIds) {
        final item = config.itemById(id)!;
        if (id != first.id && id != second.id) {
          expect(item.label, isNot(first.label));
          expect(item.label, isNot(second.label));
        }
      }
      expect(prompt.zone, 'basket');
      expect(prompt.drag, isTrue);
    }
  });

  test('category 题含目标与非目标、任一目标物品为正确', () {
    final level = config.levelById('L5');
    for (var i = 0; i < 60; i++) {
      final prompt = builder.build(level)!;
      expect(prompt.key, anyOf('cat_eat', 'cat_toy'));
      expect(prompt.action, 'category');
      expect(prompt.optionIds.length, 4);
      expect(prompt.optionIds.toSet().length, 4);
      final category = prompt.key.substring(4);
      final targetOptions = prompt.optionIds
          .map(config.itemById)
          .whereType<G2Item>()
          .where((e) => e.category == category)
          .map((e) => e.id)
          .toList();
      expect(targetOptions.length, greaterThanOrEqualTo(1));
      expect(prompt.targetIds.toSet(), targetOptions.toSet());
      expect(
        prompt.optionIds.any(
          (id) => config.itemById(id)!.category != category,
        ),
        isTrue,
      );
      expect(prompt.zone, 'huihui');
    }
  });

  test('不可用指令键被跳过并记日志', () {
    final raw =
        jsonDecode(File('assets/games/config/g2.json').readAsStringSync())
            as Map<String, dynamic>;
    (raw['askTexts'] as Map).remove('tap_car');
    final issues = <String>[];
    final patched = G2Config.fromJson(raw, issues: issues);
    final patchedBuilder =
        G2PromptBuilder(config: patched, random: Random(5));
    final level = patched.levelById('L1');
    for (var i = 0; i < 80; i++) {
      final prompt = patchedBuilder.build(level, onIssue: issues.add)!;
      expect(prompt.key, isNot('tap_car'));
    }
    expect(issues.any((e) => e.contains('tap_car')), isTrue);
  });
}

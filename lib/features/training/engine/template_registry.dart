import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../templates/drag_drop/drag_drop_template.dart';
import '../templates/listen_tap/listen_tap_template.dart';
import '../templates/logic_classify/logic_classify_template.dart';
import '../templates/logic_choice/logic_choice_template.dart';
import '../templates/logic_match/logic_match_template.dart';
import '../templates/logic_memory/logic_memory_template.dart';
import '../templates/logic_order/logic_order_template.dart';
import '../templates/logic_place/logic_place_template.dart';
import '../templates/say_word/say_word_template.dart';
import '../templates/sequence_tap/sequence_tap_template.dart';
import '../templates/tap_select/tap_select_template.dart';
import 'round_callbacks.dart';

/// 题型模板注册表（engine 与模板层的唯一耦合点）。
///
/// 第一批 3 个模板覆盖 2xx~7xx 绝大多数课程（拖拽配对 16 场景最主流、
/// 点选次之、听音点图为点选+音频触发变体）；后续 11 类题型在
/// [register] 注册新实现即可。
class RoundTemplateRegistry {
  final Map<String, RoundTemplate> _byId = {};

  void register(RoundTemplate template) => _byId[template.id] = template;

  RoundTemplate? byKey(String templateKey) {
    final t = _byId[templateKey];
    if (t != null) return t;
    // 未知模板兜底为点选模板（不中断训练）。
    return _byId['tapSelect'];
  }

  static RoundTemplateRegistry withDefaults() {
    final r = RoundTemplateRegistry();
    r.register(const TapSelectTemplate());
    r.register(const DragDropTemplate());
    r.register(const ListenTapTemplate());
    r.register(const SayWordTemplate());
    r.register(const SequenceTapTemplate());
    r.register(const LogicMatchTemplate());
    r.register(const LogicChoiceTemplate());
    r.register(const LogicClassifyTemplate());
    r.register(const LogicOrderTemplate());
    r.register(const LogicMemoryTemplate());
    r.register(const LogicPlaceTemplate());
    return r;
  }
}

/// 全局注册表 Provider（main.dart 可 override 以便测试替换）。
final roundTemplateRegistryProvider = Provider<RoundTemplateRegistry>(
  (ref) => RoundTemplateRegistry.withDefaults(),
);

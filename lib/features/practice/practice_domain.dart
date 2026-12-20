import 'package:material_ui/material_ui.dart';

import 'practice_template.dart';

/// 练习领域（规格 §4.1）：编号、名称、默认练法与图标。
///
/// [template] 为 null 表示该领域暂无可用内容（选择页置灰提示）。
enum PracticeDomain {
  cognitive(1, '认知训练', PracticeTemplate.tapSelect, Icons.school),
  logic(2, '逻辑思维', null, Icons.extension),
  expressive(3, '表达性语言', PracticeTemplate.sayWord, Icons.record_voice_over),
  social(4, '社交语言', null, Icons.groups),
  math(5, '数学思维', null, Icons.calculate),
  auditory(6, '听觉训练', PracticeTemplate.listenTap, Icons.hearing),
  fineMotor(7, '精细动作', null, Icons.pan_tool);

  const PracticeDomain(this.id, this.title, this.template, this.icon);

  final int id;
  final String title;
  final PracticeTemplate? template;
  final IconData icon;

  /// 领域 2 逻辑思维：课程卡直达逻辑会话，无选内容页。
  bool get usesLogic => this == logic;

  /// 该领域是否有可练内容。
  bool get hasContent => template != null || usesLogic;

  /// 练习首页是否走课程目录网格（领域 1/2/3）；其余可用领域走 8 类词库类别卡。
  bool get usesCourses =>
      this == cognitive || this == logic || this == expressive;

  /// 按编号查找；非法编号返回 null。
  static PracticeDomain? byId(int id) {
    for (final domain in values) {
      if (domain.id == id) return domain;
    }
    return null;
  }

  /// 按编号解析；缺省或非法值回退认知训练。
  static PracticeDomain fromId(int? id) => byId(id ?? -1) ?? cognitive;
}

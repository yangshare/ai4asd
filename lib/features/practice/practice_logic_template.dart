import 'package:material_ui/material_ui.dart';

/// 领域 2 逻辑思维题型（规格 2026-12-19-practice-logic-courses-design §5.0）。
enum LogicTemplate {
  match('logicMatch', '配一配', '把上面的卡片拖到对应的卡片上', Icons.open_with),
  choice('logicChoice', '选一选', '听问题，点一张卡片', Icons.touch_app),
  classify('logicClassify', '分一分', '把卡片拖到对应的筐里', Icons.category),
  order('logicOrder', '排一排', '把卡片按顺序排好', Icons.format_list_numbered),
  memory('logicMemory', '记一记', '记住卡片，找出不见的那一张', Icons.visibility),
  place('logicPlace', '放一放', '把物品拖到指定的位置', Icons.pan_tool_alt);

  const LogicTemplate(this.id, this.title, this.description, this.icon);

  final String id;
  final String title;
  final String description;
  final IconData icon;

  bool get supportsCardCount => this == LogicTemplate.match;

  static LogicTemplate? byId(String id) {
    for (final t in values) {
      if (t.id == id) return t;
    }
    return null;
  }
}

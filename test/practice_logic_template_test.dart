import 'package:flutter_test/flutter_test.dart';
import 'package:ai4asd/features/practice/practice_logic_template.dart';

void main() {
  test('6 个逻辑题型：id / 练法名', () {
    expect(LogicTemplate.values.map((t) => t.id).toList(), [
      'logicMatch', 'logicChoice', 'logicClassify', 'logicOrder', 'logicMemory',
      'logicPlace',
    ]);
    expect(LogicTemplate.values.map((t) => t.title).toList(), [
      '配一配', '选一选', '分一分', '排一排', '记一记', '放一放',
    ]);
    expect(LogicTemplate.byId('logicClassify'), LogicTemplate.classify);
    expect(LogicTemplate.byId('logicPlace'), LogicTemplate.place);
    expect(LogicTemplate.byId('dragDrop'), isNull);
  });

  test('supportsCardCount：仅配一配', () {
    expect(LogicTemplate.match.supportsCardCount, isTrue);
    for (final t in [LogicTemplate.choice, LogicTemplate.classify,
      LogicTemplate.order, LogicTemplate.memory, LogicTemplate.place]) {
      expect(t.supportsCardCount, isFalse, reason: t.id);
    }
  });
}

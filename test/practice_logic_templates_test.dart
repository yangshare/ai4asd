import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ai4asd/content/course_catalog_repository.dart';
import 'package:ai4asd/content/models/card_info.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/core/ui/placeholder_image.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/judging.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/engine/template_registry.dart';
import 'package:ai4asd/features/training/templates/logic_classify/logic_classify_template.dart';
import 'package:ai4asd/features/training/templates/logic_choice/logic_choice_template.dart';
import 'package:ai4asd/features/training/templates/logic_match/logic_match_template.dart';
import 'package:ai4asd/features/training/templates/logic_memory/logic_memory_template.dart';
import 'package:ai4asd/features/training/templates/logic_order/logic_order_template.dart';
import 'package:ai4asd/features/training/templates/logic_place/logic_place_template.dart';
import 'package:ai4asd/features/training/widgets/verdict_badge.dart';

class _FakeEngine implements RoundEngineApi {
  final List<AnswerPayload> answers = [];
  @override
  void submitAnswer(AnswerPayload payload) => answers.add(payload);
  @override
  void requestHint() {}
}

/// 模拟第 1 次提交被引擎 2 秒防抖拒绝（仅 toast，不产生 verdict）。
class _RejectOnceEngine implements RoundEngineApi {
  final List<AnswerPayload> answers = [];
  int calls = 0;

  @override
  void submitAnswer(AnswerPayload payload) {
    calls++;
    if (calls == 1) return;
    answers.add(payload);
  }

  @override
  void requestHint() {}
}

Future<void> _pumpTemplate(
  WidgetTester tester,
  RoundTemplate template,
  RoundTemplateArgs args,
) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (ctx) => Scaffold(body: template.build(ctx, args)),
    ),
  ));
  await tester.pump();
}

TrainingRound _matchRound() => TrainingRound.fromJson({
      'templateKey': 'logicMatch',
      'contentKey': '20101-01',
      'questionString': '哪一张和它一样？',
      'promptCards': [
        {'label': '手套', 'url': 'assets/content/cards/cloth_shoutao.png'},
      ],
      'questionCards': [
        {
          'label': '手套',
          'url': 'assets/content/cards/cloth_shoutao.png',
          'isCorrect': true,
        },
        {'label': '帽子', 'url': 'assets/content/cards/cloth_maozi.png'},
        {'label': '袜子', 'url': 'assets/content/cards/cloth_wazi.png'},
      ],
      'answerType': 'stringEqual',
    });

TrainingRound _fourOptionRound() => TrainingRound.fromJson({
      'templateKey': 'logicMatch',
      'contentKey': '20101-01',
      'questionString': '哪一张和它一样？',
      'promptCards': [
        {'label': '手套', 'url': 'assets/content/cards/cloth_shoutao.png'},
      ],
      'questionCards': [
        {
          'label': '手套',
          'url': 'assets/content/cards/cloth_shoutao.png',
          'isCorrect': true,
        },
        {'label': '帽子', 'url': 'assets/content/cards/cloth_maozi.png'},
        {'label': '袜子', 'url': 'assets/content/cards/cloth_wazi.png'},
        {'label': '鞋子', 'url': 'assets/content/cards/cloth_xiezi.png'},
      ],
      'answerType': 'stringEqual',
    });

TrainingRound _choiceRound({
  String? promptStyle,
  List<Map<String, dynamic>>? promptCards,
  int optionCount = 2,
}) => TrainingRound.fromJson({
      'templateKey': 'logicChoice',
      'contentKey': '20117-01',
      'questionString': '哪个不是水果？',
      'promptStyle': ?promptStyle,
      'promptCards': promptCards ??
          [
            {'label': '苹果', 'url': 'assets/content/cards/fruit_pingguo.png'},
          ],
      'questionCards': [
        {
          'label': '香蕉',
          'url': 'assets/content/cards/fruit_xiangjiao.png',
          'isCorrect': true,
        },
        {'label': '汽车', 'url': 'assets/content/cards/vehicle_qiche.png'},
        if (optionCount >= 3)
          {'label': '帽子', 'url': 'assets/content/cards/cloth_maozi.png'},
        if (optionCount >= 4)
          {'label': '袜子', 'url': 'assets/content/cards/cloth_wazi.png'},
      ],
    });

TrainingRound _classifyRound() => TrainingRound.fromJson({
      'templateKey': 'logicClassify',
      'contentKey': '20104-01',
      'questionString': '把卡片分一分',
      'destCards': [
        {'label': '水果', 'url': 'assets/content/cards/fruit_pingguo.png'},
        {'label': '蔬菜', 'url': 'assets/content/cards/veg_baicai.png'},
      ],
      'questionCards': [
        {'label': '苹果', 'url': 'assets/content/cards/fruit_pingguo.png', 'bin': '水果'},
        {'label': '香蕉', 'url': 'assets/content/cards/fruit_xiangjiao.png', 'bin': '水果'},
        {'label': '白菜', 'url': 'assets/content/cards/veg_baicai.png', 'bin': '蔬菜'},
        {'label': '黄瓜', 'url': 'assets/content/cards/veg_huanggua.png', 'bin': '蔬菜'},
      ],
    });

TrainingRound _classifyLargeRound() => TrainingRound.fromJson({
      'templateKey': 'logicClassify',
      'contentKey': '20124-01',
      'questionString': '把卡片分一分',
      'destCards': [
        {'label': '水果', 'url': 'assets/content/cards/fruit_pingguo.png'},
        {'label': '蔬菜', 'url': 'assets/content/cards/veg_baicai.png'},
        {'label': '动物', 'url': 'assets/content/cards/animal_gou.png'},
      ],
      'questionCards': [
        {'label': '苹果', 'url': 'assets/content/cards/fruit_pingguo.png', 'bin': '水果'},
        {'label': '香蕉', 'url': 'assets/content/cards/fruit_xiangjiao.png', 'bin': '水果'},
        {'label': '橘子', 'url': 'assets/content/cards/fruit_juzi.png', 'bin': '水果'},
        {'label': '白菜', 'url': 'assets/content/cards/veg_baicai.png', 'bin': '蔬菜'},
        {'label': '黄瓜', 'url': 'assets/content/cards/veg_huanggua.png', 'bin': '蔬菜'},
        {'label': '番茄', 'url': 'assets/content/cards/veg_xihongshi.png', 'bin': '蔬菜'},
        {'label': '猫', 'url': 'assets/content/cards/animal_mao.png', 'bin': '动物'},
        {'label': '狗', 'url': 'assets/content/cards/animal_gou.png', 'bin': '动物'},
      ],
    });

TrainingRound _orderRound() => TrainingRound.fromJson({
      'templateKey': 'logicOrder',
      'contentKey': '20106-01',
      'questionString': '按顺序排一排',
      'answerSequence': ['一', '二', '三'],
      'questionCards': [
        {'label': '三', 'url': 'assets/content/cards/number_3.png'},
        {'label': '一', 'url': 'assets/content/cards/number_1.png'},
        {'label': '二', 'url': 'assets/content/cards/number_2.png'},
      ],
      'answerType': 'sequence',
    });

TrainingRound _orderFiveRound() => TrainingRound.fromJson({
      'templateKey': 'logicOrder',
      'contentKey': '20106-02',
      'questionString': '按顺序排一排',
      'answerSequence': ['一', '二', '三', '四', '五'],
      'questionCards': [
        {'label': '五', 'url': 'assets/content/cards/number_5.png'},
        {'label': '三', 'url': 'assets/content/cards/number_3.png'},
        {'label': '一', 'url': 'assets/content/cards/number_1.png'},
        {'label': '四', 'url': 'assets/content/cards/number_4.png'},
        {'label': '二', 'url': 'assets/content/cards/number_2.png'},
      ],
      'answerType': 'sequence',
    });

TrainingRound _memoryRound({int showMs = 2000}) => TrainingRound.fromJson({
      'templateKey': 'logicMemory',
      'contentKey': '20118-01',
      'questionString': '什么不见了？',
      'showMs': showMs,
      'promptCards': [
        {'label': '苹果', 'url': 'assets/content/cards/fruit_pingguo.png'},
        {'label': '香蕉', 'url': 'assets/content/cards/fruit_xiangjiao.png'},
        {'label': '橘子', 'url': 'assets/content/cards/fruit_juzi.png'},
      ],
      'questionCards': [
        {
          'label': '苹果',
          'url': 'assets/content/cards/fruit_pingguo.png',
          'isCorrect': true,
        },
        {'label': '香蕉', 'url': 'assets/content/cards/fruit_xiangjiao.png'},
        {'label': '橘子', 'url': 'assets/content/cards/fruit_juzi.png'},
      ],
    });

TrainingRound _memoryFourOptionRound() => TrainingRound.fromJson({
      'templateKey': 'logicMemory',
      'contentKey': '20118-02',
      'questionString': '什么不见了？',
      'showMs': 2000,
      'promptCards': [
        {'label': '苹果', 'url': 'assets/content/cards/fruit_pingguo.png'},
        {'label': '香蕉', 'url': 'assets/content/cards/fruit_xiangjiao.png'},
        {'label': '橘子', 'url': 'assets/content/cards/fruit_juzi.png'},
      ],
      'questionCards': [
        {
          'label': '苹果',
          'url': 'assets/content/cards/fruit_pingguo.png',
          'isCorrect': true,
        },
        {'label': '香蕉', 'url': 'assets/content/cards/fruit_xiangjiao.png'},
        {'label': '橘子', 'url': 'assets/content/cards/fruit_juzi.png'},
        {'label': '帽子', 'url': 'assets/content/cards/cloth_maozi.png'},
      ],
    });

Future<void> _dragOrderItemToSlot(
  WidgetTester tester,
  String itemLabel,
  int slotIndex,
) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byKey(ValueKey('logic-item-$itemLabel'))),
  );
  await tester.pump(const Duration(milliseconds: 100));
  await gesture.moveTo(
    tester.getCenter(find.byKey(ValueKey('logic-slot-$slotIndex'))),
  );
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}

Future<void> _dragItemToBin(
  WidgetTester tester,
  String itemLabel,
  String binLabel,
) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byKey(ValueKey('logic-item-$itemLabel'))),
  );
  await tester.pump(const Duration(milliseconds: 100));
  await gesture.moveTo(
    tester.getCenter(find.byKey(ValueKey('logic-bin-$binLabel'))),
  );
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}

void _useViewSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpTemplateWithTopBar(
  WidgetTester tester,
  RoundTemplate template,
  RoundTemplateArgs args,
) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Column(
        children: [
          const SizedBox(height: 58),
          Expanded(child: Builder(builder: (ctx) => template.build(ctx, args))),
        ],
      ),
    ),
  ));
  await tester.pump();
}

/// 模拟练习会话页的真实纵向占用：AppBar（56）+ 练习顶栏（58）。
Future<void> _pumpTemplateInSessionChrome(
  WidgetTester tester,
  RoundTemplate template,
  RoundTemplateArgs args,
) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      appBar: AppBar(),
      body: Column(
        children: [
          const SizedBox(height: 58),
          Expanded(child: Builder(builder: (ctx) => template.build(ctx, args))),
        ],
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  group('logicMatch 配一配', () {
    testWidgets('渲染提示卡与选项，点正确选项提交 TapAnswer(correct)', (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicMatchTemplate(),
        RoundTemplateArgs(round: _matchRound(), engine: engine, toast: (_) {}),
      );
      expect(find.byKey(const ValueKey('logic-option-手套')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-option-帽子')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('logic-option-手套')));
      expect(engine.answers, hasLength(1));
      final tap = engine.answers.single as TapAnswer;
      expect(tap.card.label, '手套');
      expect(tap.card.isCorrect, isTrue);
    });

    testWidgets('点错选项提交 TapAnswer(incorrect)；hintVisible 高亮正确项', (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicMatchTemplate(),
        RoundTemplateArgs(
          round: _matchRound(),
          engine: engine,
          toast: (_) {},
          hintVisible: true,
        ),
      );
      expect(find.byKey(const ValueKey('logic-option-hint-手套')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('logic-option-帽子')));
      expect((engine.answers.single as TapAnswer).card.label, '帽子');
      expect((engine.answers.single as TapAnswer).card.isCorrect, isFalse);
    });

    testWidgets('4 张选项在 845×480 与 800×600 视口下不溢出且可点选', (tester) async {
      for (final size in const [Size(845, 480), Size(800, 600)]) {
        _useViewSize(tester, size);
        final engine = _FakeEngine();
        await _pumpTemplate(
          tester,
          const LogicMatchTemplate(),
          RoundTemplateArgs(
            round: _fourOptionRound(),
            engine: engine,
            toast: (_) {},
          ),
        );
        expect(tester.takeException(), isNull, reason: 'viewport $size 无溢出');
        expect(find.byKey(const ValueKey('logic-option-鞋子')), findsOneWidget);
        // 几何断言：提示卡与全部选项都在视口内，且提示卡不与选项纵向重叠。
        final promptRect =
            tester.getRect(find.byKey(const ValueKey('logic-prompt-card')));
        final optionRects = [
          for (final label in ['手套', '帽子', '袜子', '鞋子'])
            tester.getRect(find.byKey(ValueKey('logic-option-$label'))),
        ];
        final viewport = Offset.zero & size;
        expect(viewport.contains(promptRect.topLeft), isTrue);
        expect(viewport.contains(promptRect.bottomRight - const Offset(0.01, 0.01)),
            isTrue);
        for (final r in optionRects) {
          expect(viewport.contains(r.topLeft), isTrue, reason: '$r 在视口内');
          expect(
              viewport.contains(r.bottomRight - const Offset(0.01, 0.01)),
              isTrue,
              reason: '$r 在视口内');
          expect(r.top, greaterThanOrEqualTo(promptRect.bottom),
              reason: '选项不与提示卡重叠');
        }
        await tester.tap(find.byKey(const ValueKey('logic-option-手套')));
        expect((engine.answers.single as TapAnswer).card.label, '手套');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('模拟 58 高顶栏后 3/4 张选项在 845×480 下不溢出', (tester) async {
      _useViewSize(tester, const Size(845, 480));
      for (final round in [_matchRound(), _fourOptionRound()]) {
        final engine = _FakeEngine();
        await _pumpTemplateWithTopBar(
          tester,
          const LogicMatchTemplate(),
          RoundTemplateArgs(
            round: round,
            engine: engine,
            toast: (_) {},
            hintVisible: true,
          ),
        );
        expect(tester.takeException(), isNull, reason: '${round.questionCards.length} 张选项无溢出');
        expect(find.byKey(const ValueKey('logic-option-hint-手套')), findsOneWidget);
        final promptRect =
            tester.getRect(find.byKey(const ValueKey('logic-prompt-card')));
        for (final card in round.questionCards) {
          final r = tester
              .getRect(find.byKey(ValueKey('logic-option-${card.label}')));
          expect(r.bottom, lessThanOrEqualTo(480), reason: '选项在视口内');
          expect(r.right, lessThanOrEqualTo(845), reason: '选项在视口内');
          expect(r.top, greaterThanOrEqualTo(promptRect.bottom),
              reason: '选项不与提示卡重叠');
        }
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
    testWidgets('矮视口下提示卡与选项卡之间仍留固定间隙（不贴边）', (tester) async {
      // 复现 1282×761 窗口（逻辑约 970×576，扣掉顶栏后模板区约 970×408）：
      // 两区各占满 180 高时提示卡底边与选项卡顶边零距离贴在一起。
      _useViewSize(tester, const Size(970, 408));
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicMatchTemplate(),
        RoundTemplateArgs(round: _matchRound(), engine: engine, toast: (_) {}),
      );
      expect(tester.takeException(), isNull);
      final promptRect =
          tester.getRect(find.byKey(const ValueKey('logic-prompt-card')));
      for (final label in ['手套', '帽子', '袜子']) {
        final r = tester.getRect(find.byKey(ValueKey('logic-option-$label')));
        expect(
          r.top - promptRect.bottom,
          greaterThanOrEqualTo(24 - 0.01),
          reason: '提示卡与选项卡之间应至少留 24 逻辑像素间隙',
        );
      }
    });

    testWidgets('拖拽提示卡 feedback 包 Material：文字不落入默认红色双下划线样式', (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicMatchTemplate(),
        RoundTemplateArgs(round: _matchRound(), engine: engine, toast: (_) {}),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('logic-prompt-card'))),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.moveBy(const Offset(40, 40));
      await tester.pump();

      final feedbackTextWithoutMaterial = find.byElementPredicate((element) {
        final widget = element.widget;
        if (widget is! Text || widget.data != '手套') return false;
        return element.findAncestorWidgetOfExactType<Material>() == null;
      });
      expect(
        feedbackTextWithoutMaterial,
        findsNothing,
        reason: 'Draggable feedback 的文案需有 Material 祖先，避免默认红色双下划线',
      );

      await gesture.up();
      await tester.pump();
    });

    testWidgets('拖拽时提示卡不放大：受限视口下 feedback 与静态卡同尺寸', (tester) async {
      _useViewSize(tester, const Size(845, 480));
      final engine = _FakeEngine();
      await _pumpTemplateInSessionChrome(
        tester,
        const LogicMatchTemplate(),
        RoundTemplateArgs(round: _matchRound(), engine: engine, toast: (_) {}),
      );
      final promptFinder = find.byKey(const ValueKey('logic-prompt-card'));
      final promptSize = tester.getRect(promptFinder).size;
      expect(promptSize.width, lessThan(200),
          reason: '845×480 含 AppBar + 顶栏时应触发提示卡缩小');

      final gesture = await tester.startGesture(tester.getCenter(promptFinder));
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.moveBy(const Offset(40, 40));
      await tester.pump();

      final feedback = find.byWidgetPredicate(
        (widget) => widget is Material && widget.color == Colors.transparent,
      );
      expect(feedback, findsOneWidget, reason: '拖拽 feedback 需用透明 Material 包裹');
      final feedbackSize = tester.getRect(feedback).size;
      expect(feedbackSize.width, closeTo(promptSize.width, 0.01),
          reason: '拖动时卡片不应变大');
      expect(feedbackSize.height, closeTo(promptSize.height, 0.01),
          reason: '拖动时卡片不应变大');

      await gesture.up();
      await tester.pump();
    });

    testWidgets('选项间距至少一张卡宽，落在间隙不提交，拖到正确卡才提交',
        (tester) async {
      _useViewSize(tester, const Size(845, 480));
      for (final round in [_matchRound(), _fourOptionRound()]) {
        final engine = _FakeEngine();
        await _pumpTemplate(
          tester,
          const LogicMatchTemplate(),
          RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
        );
        final rects = [
          for (final card in round.questionCards)
            tester.getRect(
                find.byKey(ValueKey('logic-option-${card.label}'))),
        ];
        for (var i = 1; i < rects.length; i++) {
          final gap = rects[i].left - rects[i - 1].right;
          expect(
            gap,
            greaterThanOrEqualTo(rects[i - 1].width - 0.01),
            reason:
                '${round.questionCards.length} 张选项时第 $i 张与前一张的间隙应至少一张卡宽',
          );
        }

        final gapCenter = Offset(
          (rects[0].right + rects[1].left) / 2,
          rects[0].center.dy,
        );
        final promptCenter =
            tester.getCenter(find.byKey(const ValueKey('logic-prompt-card')));
        final gapDrag = await tester.startGesture(promptCenter);
        await tester.pump(const Duration(milliseconds: 100));
        await gapDrag.moveTo(gapCenter);
        await tester.pump();
        await gapDrag.up();
        await tester.pumpAndSettle();
        expect(engine.answers, isEmpty,
            reason: '${round.questionCards.length} 张选项时落在卡片间隙不应提交');

        final targetDrag = await tester.startGesture(promptCenter);
        await tester.pump(const Duration(milliseconds: 100));
        await targetDrag.moveTo(rects.first.center);
        await tester.pump();
        await targetDrag.up();
        await tester.pumpAndSettle();
        expect(engine.answers, hasLength(1));
        expect((engine.answers.single as TapAnswer).card.label, '手套');

        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });

  group('logicChoice 选一选', () {
    testWidgets('渲染 promptCards 与选项，点选项提交 TapAnswer', (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicChoiceTemplate(),
        RoundTemplateArgs(round: _choiceRound(), engine: engine, toast: (_) {}),
      );
      expect(find.byKey(const ValueKey('logic-prompt-苹果')), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const ValueKey('logic-prompt-苹果'))),
        const Size(200, 200),
      );
      expect(find.byKey(const ValueKey('logic-option-香蕉')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-option-汽车')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('logic-option-香蕉')));
      expect(engine.answers, hasLength(1));
      final tap = engine.answers.single as TapAnswer;
      expect(tap.card.label, '香蕉');
      expect(tap.card.isCorrect, isTrue);
    });

    testWidgets('promptStyle=pattern 末尾显示「?」占位', (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicChoiceTemplate(),
        RoundTemplateArgs(
          round: _choiceRound(
            promptStyle: 'pattern',
            promptCards: [
              {'label': '苹果', 'url': 'assets/content/cards/fruit_pingguo.png'},
              {'label': '香蕉', 'url': 'assets/content/cards/fruit_xiangjiao.png'},
            ],
          ),
          engine: engine,
          toast: (_) {},
        ),
      );
      expect(find.byKey(const ValueKey('logic-prompt-苹果')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-prompt-香蕉')), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const ValueKey('logic-prompt-苹果'))),
        const Size(120, 120),
      );
      expect(
        find.byKey(const ValueKey('logic-pattern-placeholder')),
        findsOneWidget,
      );
      expect(
        tester.getSize(
            find.byKey(const ValueKey('logic-pattern-placeholder'))),
        const Size(120, 120),
      );
      expect(find.text('?'), findsOneWidget);
    });

    testWidgets('hintVisible 高亮正确选项 + verdict 锚定', (tester) async {
      final round = _choiceRound();
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicChoiceTemplate(),
        RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (_) {},
          hintVisible: true,
        ),
      );
      expect(find.byKey(const ValueKey('logic-option-hint-香蕉')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-option-香蕉')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('logic-option-香蕉')));
      expect((engine.answers.single as TapAnswer).card.label, '香蕉');

      await _pumpTemplate(
        tester,
        const LogicChoiceTemplate(),
        RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (_) {},
          verdict: VerdictKind.correct,
        ),
      );
      expect(find.byType(VerdictBadge), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('logic-option-香蕉')),
          matching: find.byType(VerdictBadge),
        ),
        findsOneWidget,
      );
    });

    testWidgets('4 张选项在 845×480（含顶栏）与 800×600 视口下不溢出且不重叠', (tester) async {
      final twoPrompts = [
        {'label': '苹果', 'url': 'assets/content/cards/fruit_pingguo.png'},
        {'label': '香蕉', 'url': 'assets/content/cards/fruit_xiangjiao.png'},
      ];
      final scenarios = <({Size size, bool topBar, String style})>[
        (size: const Size(845, 480), topBar: true, style: 'single'),
        (size: const Size(845, 480), topBar: true, style: 'pattern'),
        (size: const Size(800, 600), topBar: false, style: 'single'),
        (size: const Size(800, 600), topBar: false, style: 'pattern'),
      ];
      for (final s in scenarios) {
        _useViewSize(tester, s.size);
        final engine = _FakeEngine();
        final round = s.style == 'single'
            ? _choiceRound(optionCount: 4)
            : _choiceRound(
                promptStyle: s.style,
                promptCards: twoPrompts,
                optionCount: 4,
              );
        final args = RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (_) {},
        );
        if (s.topBar) {
          await _pumpTemplateWithTopBar(
              tester, const LogicChoiceTemplate(), args);
        } else {
          await _pumpTemplate(tester, const LogicChoiceTemplate(), args);
        }
        expect(tester.takeException(), isNull,
            reason: '${s.size} ${s.style} 无溢出');
        final promptRects = s.style == 'single'
            ? [tester.getRect(find.byKey(const ValueKey('logic-prompt-苹果')))]
            : [
                tester.getRect(find.byKey(const ValueKey('logic-prompt-苹果'))),
                tester.getRect(find.byKey(const ValueKey('logic-prompt-香蕉'))),
                tester
                    .getRect(find.byKey(const ValueKey('logic-pattern-placeholder'))),
              ];
        final promoBottom = promptRects
            .map((r) => r.bottom)
            .reduce((a, b) => a > b ? a : b);
        final viewport = Offset.zero & s.size;
        for (final r in promptRects) {
          expect(viewport.contains(r.topLeft), isTrue,
              reason: '${s.size} ${s.style} 提示区在视口内');
          expect(
              viewport.contains(r.bottomRight - const Offset(0.01, 0.01)),
              isTrue,
              reason: '${s.size} ${s.style} 提示区在视口内');
        }
        for (final label in ['香蕉', '汽车', '帽子', '袜子']) {
          final r = tester.getRect(find.byKey(ValueKey('logic-option-$label')));
          expect(viewport.contains(r.topLeft), isTrue,
              reason: '${s.size} ${s.style} $label 在视口内');
          expect(
              viewport.contains(r.bottomRight - const Offset(0.01, 0.01)),
              isTrue,
              reason: '${s.size} ${s.style} $label 在视口内');
          expect(r.top, greaterThanOrEqualTo(promoBottom),
              reason: '${s.size} ${s.style} $label 不与提示区重叠');
        }
        await tester.tap(find.byKey(const ValueKey('logic-option-香蕉')));
        expect((engine.answers.single as TapAnswer).card.label, '香蕉');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });

  group('logicClassify 分一分', () {
    testWidgets('拖物品到正确筐，全部放完提交 VerdictAnswer(correct: true)', (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicClassifyTemplate(),
        RoundTemplateArgs(round: _classifyRound(), engine: engine, toast: (_) {}),
      );
      expect(find.byKey(const ValueKey('logic-bin-水果')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-bin-蔬菜')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-item-苹果')), findsOneWidget);

      await _dragItemToBin(tester, '苹果', '水果');
      expect(find.byKey(const ValueKey('logic-item-苹果')), findsNothing,
          reason: '已放置物品从卡池移除');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('logic-bin-水果')),
          matching: find.text('苹果'),
        ),
        findsOneWidget,
        reason: '放入筐内应可见',
      );
      expect(engine.answers, isEmpty);

      await _dragItemToBin(tester, '香蕉', '水果');
      await _dragItemToBin(tester, '白菜', '蔬菜');
      expect(engine.answers, isEmpty);
      await _dragItemToBin(tester, '黄瓜', '蔬菜');

      expect(engine.answers, hasLength(1));
      final answer = engine.answers.single;
      expect(answer, isA<VerdictAnswer>());
      expect((answer as VerdictAnswer).correct, isTrue);
      expect(find.byType(Draggable<CardInfo>), findsNothing, reason: '卡池已空');
    });

    testWidgets('放错筐 → 提交 VerdictAnswer(correct: false)；verdict 清空后清空摆放',
        (tester) async {
      final round = _classifyRound();
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicClassifyTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );

      await _dragItemToBin(tester, '苹果', '蔬菜');
      await _dragItemToBin(tester, '香蕉', '水果');
      await _dragItemToBin(tester, '白菜', '蔬菜');
      await _dragItemToBin(tester, '黄瓜', '蔬菜');

      expect(engine.answers, hasLength(1));
      final answer = engine.answers.single as VerdictAnswer;
      expect(answer.correct, isFalse);
      for (final label in ['苹果', '香蕉', '白菜', '黄瓜']) {
        expect(find.byKey(ValueKey('logic-item-$label')), findsNothing,
            reason: '$label 已放入筐中');
      }

      // 判定反馈窗口：放错的筐叠加 ✗，正确筐不显示。
      await _pumpTemplate(
        tester,
        const LogicClassifyTemplate(),
        RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (_) {},
          verdict: VerdictKind.incorrect,
        ),
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('logic-bin-蔬菜')),
          matching: find.byType(VerdictBadge),
        ),
        findsOneWidget,
        reason: '放错的筐显示 ✗',
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('logic-bin-水果')),
          matching: find.byType(VerdictBadge),
        ),
        findsNothing,
      );

      // 解锁（verdict → null）：清空摆放，物品全部回到卡池。
      await _pumpTemplate(
        tester,
        const LogicClassifyTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );
      expect(find.byType(VerdictBadge), findsNothing);
      for (final label in ['苹果', '香蕉', '白菜', '黄瓜']) {
        expect(find.byKey(ValueKey('logic-item-$label')), findsOneWidget,
            reason: '$label 回到卡池');
      }
      expect(find.byType(Draggable<CardInfo>), findsNWidgets(4));
    });

    testWidgets('放满提交被 2 秒防抖拒绝（verdict 仍为空）时可取回重试，不卡死',
        (tester) async {
      final round = _classifyRound();
      final engine = _RejectOnceEngine();
      await _pumpTemplate(
        tester,
        const LogicClassifyTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );

      await _dragItemToBin(tester, '苹果', '水果');
      await _dragItemToBin(tester, '香蕉', '水果');
      await _dragItemToBin(tester, '白菜', '蔬菜');
      await _dragItemToBin(tester, '黄瓜', '蔬菜');

      expect(engine.calls, 1);
      expect(engine.answers, isEmpty, reason: '第一次提交被防抖拒绝');
      expect(find.byType(Draggable<CardInfo>), findsNothing,
          reason: '放满后卡池为空');
      expect(find.byType(VerdictBadge), findsNothing);

      // 点击筐内已放物品取回卡池。
      await tester.tap(find.byKey(const ValueKey('logic-bin-placed-苹果')));
      await tester.pump();
      expect(find.byKey(const ValueKey('logic-item-苹果')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-bin-placed-苹果')), findsNothing);
      expect(find.byType(Draggable<CardInfo>), findsNWidgets(1));

      // 重新拖回筐内 → 再次提交并成功。
      await _dragItemToBin(tester, '苹果', '水果');
      expect(engine.calls, 2);
      expect(engine.answers, hasLength(1));
      expect((engine.answers.single as VerdictAnswer).correct, isTrue);
      expect(find.byKey(const ValueKey('logic-bin-placed-苹果')), findsOneWidget);
    });

    testWidgets('hintVisible 高亮未放物品的正确筐', (tester) async {
      final round = _classifyRound();
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicClassifyTemplate(),
        RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (_) {},
          hintVisible: true,
        ),
      );
      expect(find.byKey(const ValueKey('logic-bin-hint-水果')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-bin-hint-蔬菜')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-bin-水果')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-bin-蔬菜')), findsOneWidget);

      // 水果全部放完后，水果筐不再提示；蔬菜仍提示。
      await _dragItemToBin(tester, '苹果', '水果');
      await _dragItemToBin(tester, '香蕉', '水果');
      expect(find.byKey(const ValueKey('logic-bin-hint-水果')), findsNothing);
      expect(find.byKey(const ValueKey('logic-bin-hint-蔬菜')), findsOneWidget);
    });

    testWidgets('3 筐 8 物品在 845×480（含顶栏）、800×600 与 640×360 缩放下不溢出且不重叠',
        (tester) async {
      final scenarios = <({Size size, bool topBar})>[
        (size: const Size(845, 480), topBar: true),
        (size: const Size(800, 600), topBar: false),
        // 640×360 含 58 顶栏时筐与卡池均超出可用高度，触发 FittedBox 缩放。
        (size: const Size(640, 360), topBar: true),
      ];
      const binLabels = ['水果', '蔬菜', '动物'];
      const itemLabels = ['苹果', '香蕉', '橘子', '白菜', '黄瓜', '番茄', '猫', '狗'];
      for (final s in scenarios) {
        _useViewSize(tester, s.size);
        final engine = _FakeEngine();
        final args = RoundTemplateArgs(
          round: _classifyLargeRound(),
          engine: engine,
          toast: (_) {},
        );
        if (s.topBar) {
          await _pumpTemplateWithTopBar(
              tester, const LogicClassifyTemplate(), args);
        } else {
          await _pumpTemplate(tester, const LogicClassifyTemplate(), args);
        }
        expect(tester.takeException(), isNull, reason: '${s.size} 无溢出');

        if (s.size == const Size(640, 360)) {
          expect(
            tester
                .getRect(
                    find.byKey(ValueKey('logic-bin-${binLabels.first}')))
                .height,
            lessThan(180),
            reason: '640×360 含顶栏触发筐区 FittedBox 缩放',
          );
          expect(
            tester
                .getRect(
                    find.byKey(ValueKey('logic-item-${itemLabels.first}')))
                .height,
            lessThan(100),
            reason: '640×360 触发卡池 FittedBox 缩放',
          );
        }

        final viewport = Offset.zero & s.size;
        final topBarHeight = s.topBar ? 58.0 : 0.0;
        var maxBinBottom = 0.0;
        var prevRight = 0.0;
        for (final label in binLabels) {
          final r = tester.getRect(find.byKey(ValueKey('logic-bin-$label')));
          expect(viewport.contains(r.topLeft), isTrue,
              reason: '${s.size} 筐 $label 在视口内');
          expect(
            viewport.contains(r.bottomRight - const Offset(0.01, 0.01)),
            isTrue,
            reason: '${s.size} 筐 $label 在视口内',
          );
          expect(r.top, greaterThanOrEqualTo(topBarHeight));
          expect(r.left, greaterThanOrEqualTo(prevRight),
              reason: '${s.size} 筐 $label 不与前一筐重叠');
          prevRight = r.right;
          if (r.bottom > maxBinBottom) maxBinBottom = r.bottom;
        }
        for (final label in itemLabels) {
          final r = tester.getRect(find.byKey(ValueKey('logic-item-$label')));
          expect(viewport.contains(r.topLeft), isTrue,
              reason: '${s.size} 物品 $label 在视口内');
          expect(
            viewport.contains(r.bottomRight - const Offset(0.01, 0.01)),
            isTrue,
            reason: '${s.size} 物品 $label 在视口内',
          );
          expect(r.top, greaterThanOrEqualTo(maxBinBottom),
              reason: '${s.size} 物品 $label 不与筐区重叠');
        }

        // 缩放布局下仍能正常拖放到筐。
        await _dragItemToBin(tester, '苹果', '水果');
        expect(find.byKey(const ValueKey('logic-item-苹果')), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });

  group('logicOrder 排一排', () {
    testWidgets('点卡依次入槽，填满提交 SequenceAnswer（正确顺序）', (tester) async {
      final round = _orderRound();
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicOrderTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );
      expect(find.byKey(const ValueKey('logic-item-一')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-item-二')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-item-三')), findsOneWidget);
      expect(engine.answers, isEmpty);

      await tester.tap(find.byKey(const ValueKey('logic-item-一')));
      await tester.pump();
      expect(engine.answers, isEmpty);
      await tester.tap(find.byKey(const ValueKey('logic-item-二')));
      await tester.pump();
      expect(engine.answers, isEmpty);
      await tester.tap(find.byKey(const ValueKey('logic-item-三')));
      await tester.pump();

      expect(engine.answers, hasLength(1));
      final answer = engine.answers.single;
      expect(answer, isA<SequenceAnswer>());
      final seq = answer as SequenceAnswer;
      expect(seq.orderedLabels, ['一', '二', '三']);
      expect(seq.orderedIndexes, [1, 2, 0]);
      expect(judgeRound(round, answer).kind, VerdictKind.correct);
    });

    testWidgets('点错顺序提交错误序列', (tester) async {
      final round = _orderRound();
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicOrderTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );
      await tester.tap(find.byKey(const ValueKey('logic-item-一')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('logic-item-三')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('logic-item-二')));
      await tester.pump();

      expect(engine.answers, hasLength(1));
      final answer = engine.answers.single;
      expect(answer, isA<SequenceAnswer>());
      expect((answer as SequenceAnswer).orderedLabels, ['一', '三', '二']);
      expect(judgeRound(round, answer).kind, VerdictKind.incorrect);
    });

    testWidgets('hintVisible 显示每槽正确答案缩略图', (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicOrderTemplate(),
        RoundTemplateArgs(
          round: _orderRound(),
          engine: engine,
          toast: (_) {},
          hintVisible: true,
        ),
      );
      expect(find.byKey(const ValueKey('logic-slot-hint-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-slot-hint-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-slot-hint-2')), findsOneWidget);
    });

    testWidgets('拖放卡到指定空槽；已填槽不接受拖放', (tester) async {
      final round = _orderRound();
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicOrderTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );

      await _dragOrderItemToSlot(tester, '二', 0);
      expect(find.byKey(const ValueKey('logic-item-二')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('logic-slot-0')),
          matching: find.text('二'),
        ),
        findsWidgets,
      );

      // 已填满的槽 0 拒绝拖放：卡「一」仍在卡池。
      await _dragOrderItemToSlot(tester, '一', 0);
      expect(find.byKey(const ValueKey('logic-item-一')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('logic-slot-0')),
          matching: find.text('一'),
        ),
        findsNothing,
      );
      expect(engine.answers, isEmpty);

      await _dragOrderItemToSlot(tester, '一', 1);
      await _dragOrderItemToSlot(tester, '三', 2);
      expect(engine.answers, hasLength(1));
      final answer = engine.answers.single as SequenceAnswer;
      expect(answer.orderedLabels, ['二', '一', '三']);
      expect(judgeRound(round, answer).kind, VerdictKind.incorrect);
    });

    testWidgets('槽满提交被 2 秒防抖拒绝（verdict 仍为空）时可点击已填槽取回重试，不卡死',
        (tester) async {
      final round = _orderRound();
      final engine = _RejectOnceEngine();
      await _pumpTemplate(
        tester,
        const LogicOrderTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );
      for (final label in ['一', '二', '三']) {
        await tester.tap(find.byKey(ValueKey('logic-item-$label')));
        await tester.pump();
      }
      expect(engine.calls, 1);
      expect(engine.answers, isEmpty, reason: '第一次提交被防抖拒绝');
      expect(find.byType(Draggable<CardInfo>), findsNothing,
          reason: '槽满后卡池为空');
      expect(find.byType(VerdictBadge), findsNothing);

      // 点击槽 2 取回「三」回池。
      await tester.tap(find.byKey(const ValueKey('logic-slot-2')));
      await tester.pump();
      expect(find.byKey(const ValueKey('logic-item-三')), findsOneWidget);
      expect(find.byType(Draggable<CardInfo>), findsNWidgets(1));
      expect(engine.calls, 1);

      // 重新入槽 → 再次提交并成功。
      await tester.tap(find.byKey(const ValueKey('logic-item-三')));
      await tester.pump();
      expect(engine.calls, 2);
      expect(engine.answers, hasLength(1));
      final answer = engine.answers.single as SequenceAnswer;
      expect(answer.orderedLabels, ['一', '二', '三']);
      expect(judgeRound(round, answer).kind, VerdictKind.correct);
    });

    testWidgets('verdict 锚定槽位；解锁与回合切换清空槽位回池', (tester) async {
      final round = _orderRound();
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicOrderTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );
      for (final label in ['一', '二', '三']) {
        await tester.tap(find.byKey(ValueKey('logic-item-$label')));
        await tester.pump();
      }
      expect((engine.answers.single as SequenceAnswer).orderedLabels,
          ['一', '二', '三']);

      // 判定结论：三个已填槽叠加 ✓。
      await _pumpTemplate(
        tester,
        const LogicOrderTemplate(),
        RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (_) {},
          verdict: VerdictKind.correct,
        ),
      );
      expect(find.byType(VerdictBadge), findsNWidgets(3));
      for (var i = 0; i < 3; i++) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('logic-slot-$i')),
            matching: find.byType(VerdictBadge),
          ),
          findsOneWidget,
          reason: '槽 $i 叠加 ✓',
        );
      }
      // 反馈窗口内点击槽不取回。
      await tester.tap(find.byKey(const ValueKey('logic-slot-0')));
      await tester.pump();
      expect(find.byKey(const ValueKey('logic-item-一')), findsNothing);

      // 解锁（verdict → null）：清空槽位，三张卡全部回池。
      await _pumpTemplate(
        tester,
        const LogicOrderTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );
      expect(find.byType(VerdictBadge), findsNothing);
      for (final label in ['一', '二', '三']) {
        expect(find.byKey(ValueKey('logic-item-$label')), findsOneWidget,
            reason: '$label 回到卡池');
      }
      expect(find.byType(Draggable<CardInfo>), findsNWidgets(3));

      // 判错结论：槽位叠加 ✗。
      await tester.tap(find.byKey(const ValueKey('logic-item-一')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('logic-item-三')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('logic-item-二')));
      await tester.pump();
      await _pumpTemplate(
        tester,
        const LogicOrderTemplate(),
        RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (_) {},
          verdict: VerdictKind.incorrect,
        ),
      );
      expect(find.byType(VerdictBadge), findsNWidgets(3));

      // 回合切换清空：换新 round 后槽位为空、卡全部回池。
      await _pumpTemplate(
        tester,
        const LogicOrderTemplate(),
        RoundTemplateArgs(round: _orderRound(), engine: engine, toast: (_) {}),
      );
      expect(find.byType(VerdictBadge), findsNothing);
      for (final label in ['一', '二', '三']) {
        expect(find.byKey(ValueKey('logic-item-$label')), findsOneWidget,
            reason: '新回合 $label 在卡池');
      }
      for (var i = 0; i < 3; i++) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('logic-slot-$i')),
            matching: find.byType(CardImage),
          ),
          findsNothing,
          reason: '新回合槽 $i 为空',
        );
      }
    });

    testWidgets('5 项在 845×480（含顶栏）、800×600 与 640×360 下不溢出且不重叠',
        (tester) async {
      const labels = ['一', '二', '三', '四', '五'];
      final scenarios = <({Size size, bool topBar})>[
        (size: const Size(845, 480), topBar: true),
        (size: const Size(800, 600), topBar: false),
        (size: const Size(640, 360), topBar: true),
      ];
      for (final s in scenarios) {
        _useViewSize(tester, s.size);
        final engine = _FakeEngine();
        final args = RoundTemplateArgs(
          round: _orderFiveRound(),
          engine: engine,
          toast: (_) {},
        );
        if (s.topBar) {
          await _pumpTemplateWithTopBar(
              tester, const LogicOrderTemplate(), args);
        } else {
          await _pumpTemplate(tester, const LogicOrderTemplate(), args);
        }
        expect(tester.takeException(), isNull, reason: '${s.size} 无溢出');

        final viewport = Offset.zero & s.size;
        final topBarHeight = s.topBar ? 58.0 : 0.0;
        var maxSlotBottom = 0.0;
        var prevSlotRight = 0.0;
        for (var i = 0; i < labels.length; i++) {
          final r = tester.getRect(find.byKey(ValueKey('logic-slot-$i')));
          expect(viewport.contains(r.topLeft), isTrue,
              reason: '${s.size} 槽 $i 在视口内');
          expect(
              viewport.contains(r.bottomRight - const Offset(0.01, 0.01)),
              isTrue,
              reason: '${s.size} 槽 $i 在视口内');
          expect(r.top, greaterThanOrEqualTo(topBarHeight));
          expect(r.left, greaterThanOrEqualTo(prevSlotRight),
              reason: '${s.size} 槽 $i 不与前一槽重叠');
          prevSlotRight = r.right;
          if (r.bottom > maxSlotBottom) maxSlotBottom = r.bottom;
        }
        for (final label in labels) {
          final r = tester.getRect(find.byKey(ValueKey('logic-item-$label')));
          expect(viewport.contains(r.topLeft), isTrue,
              reason: '${s.size} 卡 $label 在视口内');
          expect(
              viewport.contains(r.bottomRight - const Offset(0.01, 0.01)),
              isTrue,
              reason: '${s.size} 卡 $label 在视口内');
          expect(r.top, greaterThanOrEqualTo(maxSlotBottom),
              reason: '${s.size} 卡 $label 不与槽区重叠');
        }

        // 缩放布局下交互仍可用：点「一」自动填入最左空槽。
        await tester.tap(find.byKey(const ValueKey('logic-item-一')));
        await tester.pump();
        expect(find.byKey(const ValueKey('logic-item-一')), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });

  group('logicMemory 记一记', () {
    testWidgets('记住阶段显示全部 promptCards 与提示文案，未到时间不显示选项',
        (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicMemoryTemplate(),
        RoundTemplateArgs(round: _memoryRound(), engine: engine, toast: (_) {}),
      );
      expect(find.text('记住它们哦'), findsOneWidget);
      expect(find.byType(CardImage), findsNWidgets(3));
      for (final label in ['苹果', '香蕉', '橘子']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('logic-option-苹果')), findsNothing);
      expect(engine.answers, isEmpty);

      await tester.pump(const Duration(milliseconds: 2000));
      expect(find.text('记住它们哦'), findsNothing);
      expect(find.byKey(const ValueKey('logic-option-苹果')), findsOneWidget);
    });

    testWidgets('提问阶段显示其余卡 + ? 空位，点选项提交 TapAnswer',
        (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicMemoryTemplate(),
        RoundTemplateArgs(round: _memoryRound(), engine: engine, toast: (_) {}),
      );
      await tester.pump(const Duration(milliseconds: 2000));

      expect(find.byKey(const ValueKey('logic-memory-remaining-香蕉')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('logic-memory-remaining-橘子')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('logic-memory-remaining-苹果')),
          findsNothing,
          reason: '被藏卡不出现在剩余区');
      expect(find.byKey(const ValueKey('logic-memory-missing')),
          findsOneWidget);
      expect(find.text('?'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('logic-option-苹果')));
      expect(engine.answers, hasLength(1));
      final tap = engine.answers.single as TapAnswer;
      expect(tap.card.label, '苹果');
      expect(tap.card.isCorrect, isTrue);
    });

    testWidgets('hintVisible 闪烁正确选项', (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicMemoryTemplate(),
        RoundTemplateArgs(
          round: _memoryRound(),
          engine: engine,
          toast: (_) {},
          hintVisible: true,
        ),
      );
      await tester.pump(const Duration(milliseconds: 2000));
      expect(find.byKey(const ValueKey('logic-option-hint-苹果')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('logic-option-hint-香蕉')),
          findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('showMs 可配置：未到时保持记住阶段，到时显示选项', (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicMemoryTemplate(),
        RoundTemplateArgs(
          round: _memoryRound(showMs: 500),
          engine: engine,
          toast: (_) {},
        ),
      );
      await tester.pump(const Duration(milliseconds: 499));
      expect(find.text('记住它们哦'), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-option-苹果')), findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('记住它们哦'), findsNothing);
      expect(find.byKey(const ValueKey('logic-option-苹果')), findsOneWidget);
    });

    testWidgets('点错选项提交错误卡；verdict 锚定被点选项，解锁后清除',
        (tester) async {
      final round = _memoryRound();
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicMemoryTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );
      await tester.pump(const Duration(milliseconds: 2000));
      await tester.tap(find.byKey(const ValueKey('logic-option-香蕉')));
      expect(engine.answers, hasLength(1));
      final tap = engine.answers.single as TapAnswer;
      expect(tap.card.label, '香蕉');
      expect(tap.card.isCorrect, isFalse);

      await _pumpTemplate(
        tester,
        const LogicMemoryTemplate(),
        RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (_) {},
          verdict: VerdictKind.incorrect,
        ),
      );
      expect(find.byType(VerdictBadge), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('logic-option-香蕉')),
          matching: find.byType(VerdictBadge),
        ),
        findsOneWidget,
      );

      await _pumpTemplate(
        tester,
        const LogicMemoryTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );
      expect(find.byType(VerdictBadge), findsNothing);
    });

    testWidgets('回合切换回到记住阶段并重启计时，清空上次选择', (tester) async {
      final engine = _FakeEngine();
      final firstRound = _memoryRound();
      await _pumpTemplate(
        tester,
        const LogicMemoryTemplate(),
        RoundTemplateArgs(round: firstRound, engine: engine, toast: (_) {}),
      );
      await tester.pump(const Duration(milliseconds: 2000));
      await tester.tap(find.byKey(const ValueKey('logic-option-香蕉')));
      await _pumpTemplate(
        tester,
        const LogicMemoryTemplate(),
        RoundTemplateArgs(
          round: firstRound,
          engine: engine,
          toast: (_) {},
          verdict: VerdictKind.incorrect,
        ),
      );
      expect(find.byType(VerdictBadge), findsOneWidget);

      // 新回合（新 round 对象）：立即回到记住阶段，重新计时，清空 _picked。
      await _pumpTemplate(
        tester,
        const LogicMemoryTemplate(),
        RoundTemplateArgs(
          round: _memoryRound(),
          engine: engine,
          toast: (_) {},
          verdict: VerdictKind.incorrect,
        ),
      );
      expect(find.text('记住它们哦'), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-option-苹果')), findsNothing);

      await tester.pump(const Duration(milliseconds: 2000));
      expect(find.text('记住它们哦'), findsNothing);
      expect(find.byKey(const ValueKey('logic-option-苹果')), findsOneWidget);
      expect(find.byType(VerdictBadge), findsNothing,
          reason: '新回合不沿用上一回合的 _picked');
    });

    testWidgets('questionCards 为空时不崩溃，剩余区显示全部 promptCards + ?',
        (tester) async {
      final round = TrainingRound.fromJson({
        'templateKey': 'logicMemory',
        'contentKey': '20118-99',
        'questionString': '什么不见了？',
        'showMs': 100,
        'promptCards': [
          {'label': '苹果', 'url': 'assets/content/cards/fruit_pingguo.png'},
          {'label': '香蕉', 'url': 'assets/content/cards/fruit_xiangjiao.png'},
        ],
        'questionCards': [],
      });
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicMemoryTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('logic-memory-remaining-苹果')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('logic-memory-remaining-香蕉')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('logic-memory-missing')),
          findsOneWidget);
      expect(engine.answers, isEmpty);
    });

    testWidgets('4 张选项在 845×480（含顶栏）、800×600 与 640×360 下不溢出且不重叠',
        (tester) async {
      const scenarios = <({Size size, bool topBar})>[
        (size: Size(845, 480), topBar: true),
        (size: Size(800, 600), topBar: false),
        (size: Size(640, 360), topBar: true),
      ];
      for (final s in scenarios) {
        _useViewSize(tester, s.size);
        final engine = _FakeEngine();
        final args = RoundTemplateArgs(
          round: _memoryFourOptionRound(),
          engine: engine,
          toast: (_) {},
        );
        if (s.topBar) {
          await _pumpTemplateWithTopBar(
              tester, const LogicMemoryTemplate(), args);
        } else {
          await _pumpTemplate(tester, const LogicMemoryTemplate(), args);
        }
        // 等记住阶段计时结束进入提问阶段（同时消费 pending Timer）。
        await tester.pump(const Duration(milliseconds: 2000));
        expect(tester.takeException(), isNull, reason: '${s.size} 无溢出');

        final viewport = Offset.zero & s.size;
        final topBarHeight = s.topBar ? 58.0 : 0.0;
        final remainingRects = [
          tester.getRect(
              find.byKey(const ValueKey('logic-memory-remaining-香蕉'))),
          tester.getRect(
              find.byKey(const ValueKey('logic-memory-remaining-橘子'))),
          tester.getRect(find.byKey(const ValueKey('logic-memory-missing'))),
        ];
        var maxRemainingBottom = 0.0;
        for (final r in remainingRects) {
          expect(viewport.contains(r.topLeft), isTrue,
              reason: '${s.size} 剩余区在视口内');
          expect(
              viewport.contains(r.bottomRight - const Offset(0.01, 0.01)),
              isTrue,
              reason: '${s.size} 剩余区在视口内');
          expect(r.top, greaterThanOrEqualTo(topBarHeight));
          if (r.bottom > maxRemainingBottom) maxRemainingBottom = r.bottom;
        }
        for (final label in ['苹果', '香蕉', '橘子', '帽子']) {
          final r =
              tester.getRect(find.byKey(ValueKey('logic-option-$label')));
          expect(viewport.contains(r.topLeft), isTrue,
              reason: '${s.size} $label 在视口内');
          expect(
              viewport.contains(r.bottomRight - const Offset(0.01, 0.01)),
              isTrue,
              reason: '${s.size} $label 在视口内');
          expect(r.top, greaterThanOrEqualTo(maxRemainingBottom - 0.01),
              reason: '${s.size} $label 不与剩余区重叠');
        }
        expect(find.byKey(const ValueKey('logic-memory-remaining-苹果')),
            findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });

  group('真实逻辑数据回归', () {
    testWidgets('20108 找规律：全部 10 回合可渲染（重复 label 不抛 Duplicate keys）', (tester) async {
      final catalog = (await tester.runAsync(
        () => const AssetCourseCatalogRepository().load(),
      ))!;
      final rounds = catalog.logicRoundsOf('20108');
      expect(rounds, hasLength(10));
      for (final round in rounds) {
        final engine = _FakeEngine();
        await _pumpTemplate(
          tester,
          const LogicChoiceTemplate(),
          RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
        );
        expect(tester.takeException(), isNull,
            reason: '${round.contentKey} 不应有重复 key 或渲染异常');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('20116 找不同：全部 10 回合可渲染，重复 label 选项 key 唯一且 ✗ 只锚定被点卡',
        (tester) async {
      final catalog = (await tester.runAsync(
        () => const AssetCourseCatalogRepository().load(),
      ))!;
      final rounds = catalog.logicRoundsOf('20116');
      expect(rounds, hasLength(10));
      for (final round in rounds) {
        await _pumpTemplate(
          tester,
          const LogicChoiceTemplate(),
          RoundTemplateArgs(round: round, engine: _FakeEngine(), toast: (_) {}),
        );
        expect(tester.takeException(), isNull,
            reason: '${round.contentKey} 不应有重复 key 或渲染异常');
        await tester.pumpWidget(const SizedBox.shrink());
      }

      final round = rounds.firstWhere((r) => r.contentKey == '20116-01');
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicChoiceTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );
      // 20116-01 questionCards：0 大象(正确，唯一 label) / 1,2,3 红色（重复 label）。
      expect(find.byKey(const ValueKey('logic-option-大象')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-option-1-红色')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-option-2-红色')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-option-3-红色')), findsOneWidget);
      expect(find.byType(VerdictBadge), findsNothing);

      await tester.tap(find.byKey(const ValueKey('logic-option-2-红色')));
      expect(engine.answers, hasLength(1));
      final tap = engine.answers.single as TapAnswer;
      expect(tap.card.label, '红色');
      expect(tap.card.isCorrect, isFalse);

      await _pumpTemplate(
        tester,
        const LogicChoiceTemplate(),
        RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (_) {},
          verdict: VerdictKind.incorrect,
        ),
      );
      expect(find.byType(VerdictBadge), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('logic-option-2-红色')),
          matching: find.byType(VerdictBadge),
        ),
        findsOneWidget,
      );
      for (final key in [
        'logic-option-大象',
        'logic-option-1-红色',
        'logic-option-3-红色',
      ]) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(VerdictBadge),
          ),
          findsNothing,
          reason: '$key 不叠加 ✗',
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('20119 方位：全部 40 回合用 LogicPlaceTemplate 可渲染且注册表命中', (tester) async {
      final catalog = (await tester.runAsync(
        () => const AssetCourseCatalogRepository().load(),
      ))!;
      final rounds = catalog.logicRoundsOf('20119');
      expect(rounds, hasLength(40));
      expect(
        RoundTemplateRegistry.withDefaults().byKey('logicPlace'),
        isA<LogicPlaceTemplate>(),
      );
      for (final round in rounds) {
        final engine = _FakeEngine();
        await _pumpTemplate(
          tester,
          const LogicPlaceTemplate(),
          RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
        );
        expect(tester.takeException(), isNull,
            reason: '${round.contentKey} 不应有渲染异常');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('其余 28 门逻辑课首题均可渲染且无异常', (tester) async {
      final catalog = (await tester.runAsync(
        () => const AssetCourseCatalogRepository().load(),
      ))!;
      final registry = RoundTemplateRegistry.withDefaults();
      final courses = catalog
          .ofDomain(2)
          .where((c) => c.courseId != '20108' && c.courseId != '20116')
          .toList();
      expect(courses, hasLength(28));
      for (final course in courses) {
        final rounds = catalog.logicRoundsOf(course.courseId);
        expect(rounds, isNotEmpty, reason: course.courseId);
        final round = rounds.first;
        final template = registry.byKey(round.templateKey)!;
        await _pumpTemplate(
          tester,
          template,
          RoundTemplateArgs(round: round, engine: _FakeEngine(), toast: (_) {}),
        );
        expect(tester.takeException(), isNull,
            reason: '${course.courseId} ${round.contentKey} 不应有渲染异常');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });
}

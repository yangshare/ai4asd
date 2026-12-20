import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ai4asd/content/models/card_info.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/judging.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/templates/logic_classify/logic_classify_template.dart';
import 'package:ai4asd/features/training/templates/logic_choice/logic_choice_template.dart';
import 'package:ai4asd/features/training/templates/logic_match/logic_match_template.dart';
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
}

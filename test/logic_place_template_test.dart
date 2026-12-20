import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/judging.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/engine/template_registry.dart';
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

TrainingRound _placeRound({
  String contentKey = '20119-11',
  String layout = 'table_lr',
  String refLabel = '桌子',
  String refUrl = 'assets/content/cards/furniture_zhuozi.png',
  String itemLabel = '球',
  String itemUrl = 'assets/content/cards/daily_qiu.png',
  String answer = '左边',
  List<Map<String, dynamic>> zones = const [
    {'label': '左边', 'zone': 'left'},
    {'label': '右边', 'zone': 'right'},
  ],
}) => TrainingRound.fromJson({
      'templateKey': 'logicPlace',
      'contentKey': contentKey,
      'questionString': '把$itemLabel放到$refLabel$answer',
      'layout': layout,
      'answerString': answer,
      'answerType': 'stringEqual',
      'promptCards': [{'label': refLabel, 'url': refUrl}],
      'questionCards': [{'label': itemLabel, 'url': itemUrl}],
      'destCards': zones,
    });

Future<void> _dragItemToZone(WidgetTester tester, String item, String zone) async {
  final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(ValueKey('logic-place-item-$item'))));
  await tester.pump(const Duration(milliseconds: 100));
  await gesture.moveTo(
      tester.getCenter(find.byKey(ValueKey('logic-place-zone-$zone'))));
  await tester.pump();
  await gesture.up();
  await tester.pump();
}

TrainingRound _tableUdRound() => _placeRound(
      layout: 'table_ud',
      itemLabel: '小猫',
      itemUrl: 'assets/content/cards/animal_mao.png',
      answer: '上面',
      zones: const [
        {'label': '上面', 'zone': 'above'},
        {'label': '下面', 'zone': 'below'},
      ],
    );

TrainingRound _bowlIoRound() => _placeRound(
      layout: 'bowl_io',
      refLabel: '碗',
      refUrl: 'assets/content/cards/daily_wan.png',
      itemLabel: '苹果',
      itemUrl: 'assets/content/cards/fruit_pingguo.png',
      answer: '里面',
      zones: const [
        {'label': '里面', 'zone': 'inside'},
        {'label': '外面', 'zone': 'outside'},
      ],
    );

TrainingRound _houseFbRound() => _placeRound(
      layout: 'house_fb',
      refLabel: '房子',
      refUrl: 'assets/content/cards/build_fangzi.png',
      itemLabel: '小狗',
      itemUrl: 'assets/content/cards/animal_gou.png',
      answer: '前面',
      zones: const [
        {'label': '前面', 'zone': 'front'},
        {'label': '后面', 'zone': 'back'},
      ],
    );

void main() {
  group('logicPlace 放一放', () {
    testWidgets('table_lr 渲染参照物/物品/两个落点区', (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicPlaceTemplate(),
        RoundTemplateArgs(round: _placeRound(), engine: engine, toast: (_) {}),
      );
      expect(find.byKey(const ValueKey('logic-place-ref-桌子')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-place-item-球')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-place-zone-左边')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-place-zone-右边')), findsOneWidget);
      expect(find.text('左边'), findsOneWidget);
      expect(find.text('右边'), findsOneWidget);
      expect(engine.answers, isEmpty);
    });

    testWidgets('四种 layout 关键元素齐全且无异常', (tester) async {
      final cases = <({String name, TrainingRound round, String ref, String item, List<String> zones})>[
        (
          name: 'table_ud',
          round: _tableUdRound(),
          ref: '桌子',
          item: '小猫',
          zones: const ['上面', '下面'],
        ),
        (
          name: 'bowl_io',
          round: _bowlIoRound(),
          ref: '碗',
          item: '苹果',
          zones: const ['里面', '外面'],
        ),
        (
          name: 'house_fb',
          round: _houseFbRound(),
          ref: '房子',
          item: '小狗',
          zones: const ['前面', '后面'],
        ),
      ];
      for (final c in cases) {
        final engine = _FakeEngine();
        await _pumpTemplate(
          tester,
          const LogicPlaceTemplate(),
          RoundTemplateArgs(round: c.round, engine: engine, toast: (_) {}),
        );
        expect(tester.takeException(), isNull, reason: '${c.name} 无异常');
        expect(find.byKey(ValueKey('logic-place-ref-${c.ref}')), findsOneWidget,
            reason: c.name);
        expect(find.byKey(ValueKey('logic-place-item-${c.item}')), findsOneWidget,
            reason: c.name);
        for (final z in c.zones) {
          expect(find.byKey(ValueKey('logic-place-zone-$z')), findsOneWidget,
              reason: '${c.name} $z');
        }
        if (c.name == 'bowl_io') {
          expect(find.byKey(const ValueKey('logic-place-bowl-front')),
              findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('拖到正确落点提交 TapAnswer(落点卡)，verdict=correct 吸附落点并锚定 ✓',
        (tester) async {
      final round = _placeRound();
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicPlaceTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );
      await _dragItemToZone(tester, '球', '左边');
      expect(engine.answers, hasLength(1));
      final answer = engine.answers.single;
      expect(answer, isA<TapAnswer>());
      expect((answer as TapAnswer).card.label, '左边');
      expect(judgeRound(round, answer).kind, VerdictKind.correct);

      await _pumpTemplate(
        tester,
        const LogicPlaceTemplate(),
        RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (_) {},
          verdict: VerdictKind.correct,
        ),
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('logic-place-zone-左边')),
          matching: find.byType(VerdictBadge),
        ),
        findsOneWidget,
        reason: '正确落点叠加 ✓',
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('logic-place-zone-右边')),
          matching: find.byType(VerdictBadge),
        ),
        findsNothing,
        reason: '另一落点不叠加徽标',
      );
      final itemCenter =
          tester.getCenter(find.byKey(const ValueKey('logic-place-item-球')));
      final leftZone =
          tester.getRect(find.byKey(const ValueKey('logic-place-zone-左边')));
      expect(leftZone.contains(itemCenter), isTrue,
          reason: '放对后物品中心应吸附到正确落点区内');
    });

    testWidgets('拖到错误落点提交错误卡，✗ 锚定错误落点；解锁后可重试', (tester) async {
      final round = _placeRound();
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicPlaceTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );
      await _dragItemToZone(tester, '球', '右边');
      expect(engine.answers, hasLength(1));
      final answer = engine.answers.single;
      expect(answer, isA<TapAnswer>());
      expect((answer as TapAnswer).card.label, '右边');
      expect(judgeRound(round, answer).kind, VerdictKind.incorrect);

      await _pumpTemplate(
        tester,
        const LogicPlaceTemplate(),
        RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (_) {},
          verdict: VerdictKind.incorrect,
        ),
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('logic-place-zone-右边')),
          matching: find.byType(VerdictBadge),
        ),
        findsOneWidget,
        reason: '错误落点叠加 ✗',
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('logic-place-zone-左边')),
          matching: find.byType(VerdictBadge),
        ),
        findsNothing,
        reason: '正确落点不叠加 ✗',
      );
      final itemCenter =
          tester.getCenter(find.byKey(const ValueKey('logic-place-item-球')));
      final rightZone =
          tester.getRect(find.byKey(const ValueKey('logic-place-zone-右边')));
      expect(rightZone.contains(itemCenter), isFalse,
          reason: '答错时物品留在起点');
      expect(itemCenter.dx, greaterThan(rightZone.right),
          reason: '起点在落点区右侧');

      // 解锁（verdict → null）：清空徽标与 _pickedZone，可再次拖动。
      await _pumpTemplate(
        tester,
        const LogicPlaceTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );
      expect(find.byType(VerdictBadge), findsNothing);

      await _dragItemToZone(tester, '球', '左边');
      expect(engine.answers, hasLength(2));
      expect((engine.answers.last as TapAnswer).card.label, '左边');
    });

    testWidgets('hintVisible 高亮正确落点并闪烁，错误落点不提示', (tester) async {
      final round = _placeRound();
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicPlaceTemplate(),
        RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (_) {},
          hintVisible: true,
        ),
      );
      expect(find.byKey(const ValueKey('logic-place-zone-hint-左边')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('logic-place-zone-hint-右边')),
          findsNothing);

      await _pumpTemplate(
        tester,
        const LogicPlaceTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );
      expect(find.byKey(const ValueKey('logic-place-zone-hint-左边')),
          findsNothing);
      expect(find.byKey(const ValueKey('logic-place-zone-hint-右边')),
          findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('2 秒防抖拒绝后可再次拖动重试，不卡死', (tester) async {
      final round = _placeRound();
      final engine = _RejectOnceEngine();
      await _pumpTemplate(
        tester,
        const LogicPlaceTemplate(),
        RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
      );
      await _dragItemToZone(tester, '球', '左边');
      expect(engine.calls, 1);
      expect(engine.answers, isEmpty, reason: '第一次提交被防抖拒绝');

      await _dragItemToZone(tester, '球', '左边');
      expect(engine.calls, 2);
      expect(engine.answers, hasLength(1));
      expect((engine.answers.single as TapAnswer).card.label, '左边');
    });

    testWidgets('回合切换清空徽标与落点，物品回起点', (tester) async {
      final engine = _FakeEngine();
      final round1 = _placeRound();
      await _pumpTemplate(
        tester,
        const LogicPlaceTemplate(),
        RoundTemplateArgs(round: round1, engine: engine, toast: (_) {}),
      );
      await _dragItemToZone(tester, '球', '左边');
      await _pumpTemplate(
        tester,
        const LogicPlaceTemplate(),
        RoundTemplateArgs(
          round: round1,
          engine: engine,
          toast: (_) {},
          verdict: VerdictKind.correct,
        ),
      );
      expect(find.byType(VerdictBadge), findsOneWidget);

      final round2 = _placeRound(contentKey: '20119-12', answer: '右边');
      await _pumpTemplate(
        tester,
        const LogicPlaceTemplate(),
        RoundTemplateArgs(round: round2, engine: engine, toast: (_) {}),
      );
      expect(find.byType(VerdictBadge), findsNothing,
          reason: '新回合不沿用上一回合徽标');
      final itemCenter =
          tester.getCenter(find.byKey(const ValueKey('logic-place-item-球')));
      expect(
        tester
            .getRect(find.byKey(const ValueKey('logic-place-zone-左边')))
            .contains(itemCenter),
        isFalse,
        reason: '新回合物品回到起点',
      );
      expect(
        tester
            .getRect(find.byKey(const ValueKey('logic-place-zone-右边')))
            .contains(itemCenter),
        isFalse,
        reason: '新回合物品回到起点',
      );

      await _dragItemToZone(tester, '球', '右边');
      expect((engine.answers.last as TapAnswer).card.label, '右边');
    });

    testWidgets('四种 layout 在 845×480（含顶栏）、800×600、640×360 下不溢出且关键元素在视口内',
        (tester) async {
      final layouts = <({String layout, TrainingRound round, String ref, String item, List<String> zones})>[
        (
          layout: 'table_lr',
          round: _placeRound(),
          ref: '桌子',
          item: '球',
          zones: const ['左边', '右边'],
        ),
        (
          layout: 'table_ud',
          round: _tableUdRound(),
          ref: '桌子',
          item: '小猫',
          zones: const ['上面', '下面'],
        ),
        (
          layout: 'bowl_io',
          round: _bowlIoRound(),
          ref: '碗',
          item: '苹果',
          zones: const ['里面', '外面'],
        ),
        (
          layout: 'house_fb',
          round: _houseFbRound(),
          ref: '房子',
          item: '小狗',
          zones: const ['前面', '后面'],
        ),
      ];
      final viewports = <({Size size, bool topBar})>[
        (size: const Size(845, 480), topBar: true),
        (size: const Size(800, 600), topBar: false),
        (size: const Size(640, 360), topBar: false),
      ];
      for (final v in viewports) {
        _useViewSize(tester, v.size);
        for (final l in layouts) {
          final engine = _FakeEngine();
          final args = RoundTemplateArgs(
            round: l.round,
            engine: engine,
            toast: (_) {},
          );
          if (v.topBar) {
            await _pumpTemplateWithTopBar(
                tester, const LogicPlaceTemplate(), args);
          } else {
            await _pumpTemplate(tester, const LogicPlaceTemplate(), args);
          }
          expect(tester.takeException(), isNull,
              reason: '${l.layout} ${v.size} 无溢出');
          final viewport = Offset.zero & v.size;
          final topBarHeight = v.topBar ? 58.0 : 0.0;
          final rects = <Rect>[
            tester.getRect(
                find.byKey(ValueKey('logic-place-ref-${l.ref}'))),
            tester.getRect(
                find.byKey(ValueKey('logic-place-item-${l.item}'))),
            for (final z in l.zones)
              tester.getRect(find.byKey(ValueKey('logic-place-zone-$z'))),
          ];
          for (final r in rects) {
            expect(viewport.contains(r.topLeft), isTrue,
                reason: '${l.layout} ${v.size} $r 在视口内');
            expect(
                viewport.contains(r.bottomRight - const Offset(0.01, 0.01)),
                isTrue,
                reason: '${l.layout} ${v.size} $r 在视口内');
            expect(r.top, greaterThanOrEqualTo(topBarHeight),
                reason: '${l.layout} ${v.size} $r 不被顶栏遮挡');
          }
          await tester.pumpWidget(const SizedBox.shrink());
        }
      }

      // 640×360 下真实拖 house_fb 小狗 → 后面（被房子遮挡的落点区仍可命中）。
      _useViewSize(tester, const Size(640, 360));
      final houseRound = _houseFbRound();
      final houseEngine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicPlaceTemplate(),
        RoundTemplateArgs(round: houseRound, engine: houseEngine, toast: (_) {}),
      );
      await _dragItemToZone(tester, '小狗', '后面');
      expect(houseEngine.answers, hasLength(1));
      expect((houseEngine.answers.single as TapAnswer).card.label, '后面');
      await tester.pumpWidget(const SizedBox.shrink());

      // 845×480（含顶栏）下真实拖 bowl_io 苹果 → 里面（碗口上的落点区仍可命中）。
      _useViewSize(tester, const Size(845, 480));
      final bowlRound = _bowlIoRound();
      final bowlEngine = _FakeEngine();
      await _pumpTemplateWithTopBar(
        tester,
        const LogicPlaceTemplate(),
        RoundTemplateArgs(round: bowlRound, engine: bowlEngine, toast: (_) {}),
      );
      await _dragItemToZone(tester, '苹果', '里面');
      expect(bowlEngine.answers, hasLength(1));
      expect((bowlEngine.answers.single as TapAnswer).card.label, '里面');
      expect(judgeRound(bowlRound, bowlEngine.answers.single).kind,
          VerdictKind.correct);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('拖拽 feedback 与静态物品同屏尺寸（不放大）', (tester) async {
      _useViewSize(tester, const Size(845, 480));
      final engine = _FakeEngine();
      await _pumpTemplateWithTopBar(
        tester,
        const LogicPlaceTemplate(),
        RoundTemplateArgs(round: _placeRound(), engine: engine, toast: (_) {}),
      );
      final itemFinder = find.byKey(const ValueKey('logic-place-item-球'));
      // getRect 走 localToGlobal，得到 FittedBox 缩放后的屏幕尺寸（getSize 只是设计坐标）。
      final itemSize = tester.getRect(itemFinder).size;
      expect(itemSize.width, lessThan(110), reason: '845×480 含顶栏触发缩放');

      final gesture = await tester.startGesture(tester.getCenter(itemFinder));
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.moveBy(const Offset(40, 40));
      await tester.pump();

      final feedback = find.byWidgetPredicate(
        (widget) => widget is Material && widget.color == Colors.transparent,
      );
      expect(feedback, findsOneWidget, reason: '拖拽 feedback 需用透明 Material 包裹');
      final feedbackSize = tester.getRect(feedback).size;
      expect(feedbackSize.width, closeTo(itemSize.width, 0.01),
          reason: '拖动时物品不应变大');
      expect(feedbackSize.height, closeTo(itemSize.height, 0.01),
          reason: '拖动时物品不应变大');
      // 缩放后 feedback 中心应跟随手指位移，而不是被默认锚点偏移。
      expect(
        tester.getCenter(feedback),
        offsetMoreOrLessEquals(
          tester.getCenter(itemFinder) + const Offset(40, 40),
          epsilon: 0.01,
        ),
        reason: 'feedback 中心应贴住手指（不因缩放漂移）',
      );

      await gesture.up();
      await tester.pump();
      expect(engine.answers, isEmpty, reason: '落在落点区外不提交');
    });

    test('注册表按 logicPlace 取到 LogicPlaceTemplate', () {
      expect(
        RoundTemplateRegistry.withDefaults().byKey('logicPlace'),
        isA<LogicPlaceTemplate>(),
      );
    });
  });
}

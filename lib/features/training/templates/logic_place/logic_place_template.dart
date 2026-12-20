import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../../../content/models/card_info.dart';
import '../../../../content/models/training_round.dart';
import '../../../../core/ui/placeholder_image.dart';
import '../../engine/answer_payload.dart';
import '../../engine/judging.dart';
import '../../engine/round_callbacks.dart';
import '../../widgets/mixins/hint_animation_mixin.dart';
import '../../widgets/verdict_badge.dart';

/// 逻辑思维新题型：放一放（logicPlace）。
///
/// 交互：场景里渲染参照物（`promptCards` 1 张）与两个方位落点区
/// （`destCards` 各带 `extra['zone']`），把可拖物品（`questionCards` 1 张）
/// 拖到落点区 → 提交 [TapAnswer]（落点卡）由引擎按 `answerString` 判定。
/// 布局由 `round.extra['layout']` 决定（table_lr / table_ud / bowl_io / house_fb）。
class LogicPlaceTemplate extends RoundTemplate {
  const LogicPlaceTemplate();

  @override
  String get id => 'logicPlace';

  @override
  Widget build(BuildContext context, RoundTemplateArgs args) =>
      _LogicPlaceView(args: args);
}

/// 设计坐标系（逻辑 px）：模板按 920×440 摆放参照物、物品与落点区，
/// 受限视口下整体等比缩放（拖拽 feedback 用 设计尺寸 × scale 的屏幕尺寸）。
const double _stageW = 920.0;
const double _stageH = 440.0;

/// 物品起点托盘（右侧悬停），所有 layout 一致。
const _PlacePose _startPose = _PlacePose(
  cx: 852,
  cy: 235,
  size: 110,
  layer: _PlaceLayer.front,
);

enum _PlaceLayer { behind, between, front }

class _PlacePose {
  const _PlacePose({
    required this.cx,
    required this.cy,
    required this.size,
    required this.layer,
  });

  final double cx;
  final double cy;
  final double size;
  final _PlaceLayer layer;
}

class _PlaceRect {
  const _PlaceRect(this.x, this.y, this.w, this.h);

  final double x;
  final double y;
  final double w;
  final double h;
}

class _ZoneSpec {
  const _ZoneSpec({
    required this.rect,
    required this.landing,
    this.pill = false,
  });

  final _PlaceRect rect;
  final _PlacePose landing;

  /// true = 胶囊形落点区（bowl_io/inside 碗口），false = 圆角矩形。
  final bool pill;
}

class _PlaceLayout {
  const _PlaceLayout({
    required this.refBox,
    required this.zones,
    this.overlayUrl,
  });

  final _PlaceRect refBox;

  /// 参照物之上的遮挡层（bowl_io 碗前沿），与 refBox 同 box。
  final String? overlayUrl;
  final Map<String, _ZoneSpec> zones;
}

/// 布局常量（规格 2026-12-20-practice-logic-fangwei-place-design §6.2）。
const Map<String, _PlaceLayout> _layouts = {
  'table_lr': _PlaceLayout(
    refBox: _PlaceRect(240, 55, 360, 360),
    zones: {
      'left': _ZoneSpec(
        rect: _PlaceRect(20, 105, 210, 275),
        landing: _PlacePose(
            cx: 125, cy: 300, size: 110, layer: _PlaceLayer.front),
      ),
      'right': _ZoneSpec(
        rect: _PlaceRect(610, 105, 175, 275),
        landing: _PlacePose(
            cx: 697, cy: 300, size: 110, layer: _PlaceLayer.front),
      ),
    },
  ),
  'table_ud': _PlaceLayout(
    refBox: _PlaceRect(240, 55, 360, 360),
    zones: {
      'above': _ZoneSpec(
        rect: _PlaceRect(245, 15, 350, 165),
        landing: _PlacePose(
            cx: 420, cy: 67, size: 100, layer: _PlaceLayer.front),
      ),
      'below': _ZoneSpec(
        rect: _PlaceRect(265, 200, 310, 185),
        landing: _PlacePose(
            cx: 420, cy: 206, size: 100, layer: _PlaceLayer.front),
      ),
    },
  ),
  'bowl_io': _PlaceLayout(
    refBox: _PlaceRect(250, 54, 340, 340),
    overlayUrl: 'assets/content/cards/fangwei_bowl_front.png',
    zones: {
      'inside': _ZoneSpec(
        rect: _PlaceRect(275, 128, 290, 110),
        landing: _PlacePose(
            cx: 420, cy: 220, size: 100, layer: _PlaceLayer.between),
        pill: true,
      ),
      'outside': _ZoneSpec(
        rect: _PlaceRect(615, 175, 170, 195),
        landing: _PlacePose(
            cx: 700, cy: 295, size: 100, layer: _PlaceLayer.front),
      ),
    },
  ),
  'house_fb': _PlaceLayout(
    refBox: _PlaceRect(260, 50, 300, 300),
    zones: {
      'front': _ZoneSpec(
        rect: _PlaceRect(240, 250, 350, 175),
        landing: _PlacePose(
            cx: 415, cy: 350, size: 170, layer: _PlaceLayer.front),
      ),
      'back': _ZoneSpec(
        rect: _PlaceRect(240, 15, 370, 195),
        landing: _PlacePose(
            cx: 545, cy: 250, size: 170, layer: _PlaceLayer.behind),
      ),
    },
  ),
};

class _LogicPlaceView extends StatefulWidget {
  const _LogicPlaceView({required this.args});

  final RoundTemplateArgs args;

  @override
  State<_LogicPlaceView> createState() => _LogicPlaceViewState();
}

// 与 LogicChoiceTemplate 一致：同一 State 跨回合复用，给提示会新建 blink
// controller（旧的已 dispose），必须用可多 ticker 的 TickerProviderStateMixin。
class _LogicPlaceViewState extends State<_LogicPlaceView>
    with TickerProviderStateMixin, HintAnimationMixin {
  Animation<double>? _blink;
  bool _blinking = false;

  /// 本次落入的落点卡实例：用于把 ✓/✗ 锚定在该落点区上。
  CardInfo? _pickedZone;

  @override
  void initState() {
    super.initState();
    _syncHint(widget.args.hintVisible);
  }

  @override
  void didUpdateWidget(covariant _LogicPlaceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.args.round, widget.args.round)) {
      _pickedZone = null; // 回合切换清空，防止旧落点串到新回合。
    } else if (oldWidget.args.verdict != null && widget.args.verdict == null) {
      _pickedZone = null; // 解锁（反馈窗口结束）清空，可重试。
    }
    _syncHint(widget.args.hintVisible);
  }

  @override
  void dispose() {
    stopBlink();
    super.dispose();
  }

  /// hintVisible=true → 高亮并闪烁正确落点区；false → 停止。
  void _syncHint(bool hintVisible) {
    if (hintVisible && !_blinking) {
      setState(() {
        _blinking = true;
        _blink = startBlink();
      });
    } else if (!hintVisible && _blinking) {
      setState(() {
        _blinking = false;
        stopBlink();
        _blink = null;
      });
    }
  }

  void _onDrop(CardInfo zoneCard) {
    if (widget.args.verdict == null) {
      setState(() => _pickedZone = zoneCard);
    }
    widget.args.engine.submitAnswer(TapAnswer(zoneCard));
  }

  @override
  Widget build(BuildContext context) {
    final round = widget.args.round;
    final verdict = widget.args.verdict;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = math.min(
            constraints.maxWidth / _stageW,
            constraints.maxHeight / _stageH,
          );
          return Center(
            child: SizedBox(
              width: _stageW * scale,
              height: _stageH * scale,
              child: FittedBox(
                fit: BoxFit.fill,
                child: SizedBox(
                  width: _stageW,
                  height: _stageH,
                  child: _buildStage(round, verdict, scale),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// 层序（从底到顶）：物品（behind）→ 参照物 → 物品（between）→ 碗前沿
  /// → 物品（front / 起点）→ 落点区层（最上层，保证与参照物重叠的落点区
  /// 清晰可见、可命中）。
  Widget _buildStage(
    TrainingRound round,
    VerdictKind? verdict,
    double scale,
  ) {
    final layout = _layouts[round.extra['layout']?.toString() ?? ''];
    final ref = round.promptCards.isEmpty ? null : round.promptCards.first;
    final item = round.questionCards.isEmpty ? null : round.questionCards.first;
    if (layout == null || ref == null || item == null) {
      return const SizedBox.shrink();
    }
    final picked = _pickedZone;
    final placedSpec = verdict == VerdictKind.correct &&
            picked != null &&
            picked.label == round.answerString
        ? layout.zones[picked.extra['zone']?.toString()]
        : null;
    final itemPose = placedSpec?.landing ?? _startPose;

    final layers = <Widget>[];
    if (itemPose.layer == _PlaceLayer.behind) {
      layers.add(_buildItem(item, itemPose, scale, verdict));
    }
    layers.add(Positioned(
      left: layout.refBox.x,
      top: layout.refBox.y,
      width: layout.refBox.w,
      height: layout.refBox.h,
      child: IgnorePointer(
        key: ValueKey('logic-place-ref-${ref.label}'),
        child: _placeImage(ref.url, ref.label),
      ),
    ));
    if (itemPose.layer == _PlaceLayer.between) {
      layers.add(_buildItem(item, itemPose, scale, verdict));
    }
    final overlayUrl = layout.overlayUrl;
    if (overlayUrl != null) {
      layers.add(Positioned(
        left: layout.refBox.x,
        top: layout.refBox.y,
        width: layout.refBox.w,
        height: layout.refBox.h,
        child: IgnorePointer(
          key: const ValueKey('logic-place-bowl-front'),
          child: _placeImage(overlayUrl, ref.label),
        ),
      ));
    }
    if (itemPose.layer == _PlaceLayer.front) {
      layers.add(_buildItem(item, itemPose, scale, verdict));
    }
    for (final card in round.destCards) {
      final spec = layout.zones[card.extra['zone']?.toString()];
      if (spec == null) continue;
      layers.add(_buildZone(card, spec, round, verdict));
    }
    return Stack(children: layers);
  }

  Widget _buildItem(
    CardInfo item,
    _PlacePose pose,
    double scale,
    VerdictKind? verdict,
  ) {
    final child = SizedBox(
      width: pose.size,
      height: pose.size,
      child: _ItemImage(
        url: item.url,
        label: item.label,
        shadowBlur: 4,
        shadowOffset: const Offset(0, 4),
        shadowOpacity: 0.22,
      ),
    );
    return Positioned(
      left: pose.cx - pose.size / 2,
      top: pose.cy - pose.size / 2,
      width: pose.size,
      height: pose.size,
      child: Draggable<CardInfo>(
        key: ValueKey('logic-place-item-${item.label}'),
        data: item,
        maxSimultaneousDrags: verdict == null ? 1 : 0,
        // 默认 childDragAnchorStrategy 返回设计坐标 px，与 feedback 的屏幕
        // 尺寸（设计尺寸 × scale）不一致，缩放下会让 feedback 相对手指偏移；
        // 改按 feedback 自身的屏幕坐标计算抓取锚点。
        dragAnchorStrategy: (draggable, context, position) {
          final box = context.findRenderObject()! as RenderBox;
          return box.globalToLocal(position) * scale;
        },
        feedback: Material(
          color: Colors.transparent,
          // feedback 在 Overlay 里脱离 FittedBox，显式按 设计尺寸 × scale
          // 给屏幕尺寸，避免拖起后变大（沿用 LogicMatchTemplate 的做法）。
          child: SizedBox(
            width: pose.size * scale,
            height: pose.size * scale,
            child: _ItemImage(
              url: item.url,
              label: item.label,
              shadowBlur: 7 * scale,
              shadowOffset: Offset(0, 7 * scale),
              shadowOpacity: 0.3,
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.35, child: child),
        child: child,
      ),
    );
  }

  Widget _buildZone(
    CardInfo card,
    _ZoneSpec spec,
    TrainingRound round,
    VerdictKind? verdict,
  ) {
    final args = widget.args;
    final radius = spec.pill ? math.min(spec.rect.w, spec.rect.h) / 2 : 26.0;
    return Positioned(
      left: spec.rect.x,
      top: spec.rect.y,
      width: spec.rect.w,
      height: spec.rect.h,
      child: DragTarget<CardInfo>(
        key: ValueKey('logic-place-zone-${card.label}'),
        // 反馈窗口内不再接收落点（与引擎防抖一致）。
        onWillAcceptWithDetails: (_) => verdict == null,
        onAcceptWithDetails: (_) => _onDrop(card),
        builder: (context, candidate, rejected) {
          final highlighted = args.hintVisible &&
              verdict == null &&
              card.label == round.answerString;
          final done =
              verdict == VerdictKind.correct && identical(card, _pickedZone);
          final wrong =
              verdict == VerdictKind.incorrect && identical(card, _pickedZone);
          final badge =
              verdict != null && identical(card, _pickedZone) ? verdict : null;
          return Stack(
            fit: StackFit.expand,
            children: [
              _ZoneBox(
                key: highlighted
                    ? ValueKey('logic-place-zone-hint-${card.label}')
                    : null,
                label: card.label,
                radius: radius,
                hovering: candidate.isNotEmpty,
                highlighted: highlighted,
                done: done,
                wrong: wrong,
                blink: highlighted && _blinking ? _blink : null,
              ),
              if (badge != null)
                Positioned.fill(child: VerdictBadge(kind: badge)),
            ],
          );
        },
      ),
    );
  }
}

/// 卡面图：有 asset 走 `Image.asset`（contain），缺图/加载失败回落占位。
Widget _placeImage(String? url, String label) {
  final asset = CardImage.resolveCardAsset(url);
  if (asset == null) {
    return PlaceholderImage(label: label);
  }
  return Image.asset(
    asset,
    fit: BoxFit.contain,
    errorBuilder: (_, _, _) => PlaceholderImage(label: label),
  );
}

/// 物品图 + 投影（按 alpha 形状，非矩形）：起点态轻微投影，拖拽反馈更强投影。
/// 尺寸由外层 [SizedBox] 约束，投影不改变布局尺寸。
class _ItemImage extends StatelessWidget {
  const _ItemImage({
    required this.url,
    required this.label,
    required this.shadowBlur,
    required this.shadowOffset,
    required this.shadowOpacity,
  });

  final String? url;
  final String label;
  final double shadowBlur;
  final Offset shadowOffset;
  final double shadowOpacity;

  @override
  Widget build(BuildContext context) {
    final image = _placeImage(url, label);
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        Transform.translate(
          offset: shadowOffset,
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: shadowBlur, sigmaY: shadowBlur),
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(
                Colors.black.withValues(alpha: shadowOpacity),
                BlendMode.srcIn,
              ),
              child: image,
            ),
          ),
        ),
        image,
      ],
    );
  }
}

/// 落点区外观：虚线圆角 / 胶囊边框 + 淡底 + 底部 13px 灰棕 label。
/// 状态：hover 橙边橙底、highlight 橙粗边（外叠 FadeTransition 闪烁）、
/// done 绿边淡绿底、wrong 红边淡红底。
class _ZoneBox extends StatelessWidget {
  const _ZoneBox({
    super.key,
    required this.label,
    required this.radius,
    required this.hovering,
    required this.highlighted,
    required this.done,
    required this.wrong,
    this.blink,
  });

  final String label;
  final double radius;
  final bool hovering;
  final bool highlighted;
  final bool done;
  final bool wrong;
  final Animation<double>? blink;

  static const Color _dashedBorder = Color(0x618D6E63); // #8D6E63 38%
  static const Color _idleFill = Color(0x47FFFFFF); // 白 28%
  static const Color _orange = Color(0xFFFF9800);
  static const Color _orangeFill = Color(0x42FFB74D); // #FFB74D 26%
  static const Color _green = Color(0xFF43A047);
  static const Color _greenFill = Color(0x2643A047); // #43A047 15%
  static const Color _red = Color(0xFFE53935);
  static const Color _redFill = Color(0x26E53935); // #E53935 15%

  @override
  Widget build(BuildContext context) {
    final Color borderColor;
    final Color fillColor;
    final double borderWidth;
    if (done) {
      borderColor = _green;
      fillColor = _greenFill;
      borderWidth = 3;
    } else if (wrong) {
      borderColor = _red;
      fillColor = _redFill;
      borderWidth = 3;
    } else if (highlighted) {
      borderColor = _orange;
      fillColor = _orangeFill;
      borderWidth = 4;
    } else if (hovering) {
      borderColor = _orange;
      fillColor = _orangeFill;
      borderWidth = 3;
    } else {
      borderColor = _dashedBorder;
      fillColor = _idleFill;
      borderWidth = 3;
    }
    final box = Container(
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: CustomPaint(
        foregroundPainter: _DashedRoundedBorderPainter(
          color: borderColor,
          radius: radius,
          strokeWidth: borderWidth,
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: Color(0x9E8D6E63)),
            ),
          ),
        ),
      ),
    );
    final blink = this.blink;
    if (highlighted && blink != null) {
      return FadeTransition(opacity: blink, child: box);
    }
    return box;
  }
}

/// 沿圆角矩形（或胶囊）路径绘制虚线描边。
class _DashedRoundedBorderPainter extends CustomPainter {
  const _DashedRoundedBorderPainter({
    required this.color,
    required this.radius,
    required this.strokeWidth,
  });

  final Color color;
  final double radius;
  final double strokeWidth;

  static const double _dashLength = 10;
  static const double _gapLength = 6;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(radius, math.min(size.width, size.height) / 2);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(r),
      ));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final inset = strokeWidth / 2;
    final dashed = Path();
    for (final metric in path.computeMetrics()) {
      var distance = inset;
      while (distance < metric.length) {
        final end = (distance + _dashLength).clamp(0.0, metric.length);
        dashed.addPath(metric.extractPath(distance, end), Offset.zero);
        distance += _dashLength + _gapLength;
      }
    }
    canvas.drawPath(dashed, paint);
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedBorderPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.radius != radius ||
      oldDelegate.strokeWidth != strokeWidth;
}

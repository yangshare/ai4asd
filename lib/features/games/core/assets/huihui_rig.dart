import 'dart:math' as math;

/// 灰灰绑定的零件；left/right 均为画面方向。
enum HuihuiPart { tail, body, footLeft, footRight, armLeft, armRight, head, spoon }

/// 头部表情图层。
enum HuihuiFace { normal, happy, sleepy }

/// 程序特效种类（由 HuihuiRigEffectPainter 绘制）。
enum HuihuiEffectKind { stars, sparkles, flash, hearts, zzz, notes }

/// 960×960 画布归一化坐标（0..1）。
class HuihuiPoint {
  const HuihuiPoint(this.x, this.y);

  final double x;
  final double y;
}

/// 单个零件绕枢轴的姿态；dx/dy 为相对画布 size 的归一化偏移。
class HuihuiPartPose {
  const HuihuiPartPose({
    this.dx = 0,
    this.dy = 0,
    this.rotation = 0,
    this.scaleX = 1,
    this.scaleY = 1,
    this.opacity = 1,
  });

  final double dx;
  final double dy;
  final double rotation;
  final double scaleX;
  final double scaleY;
  final double opacity;

  static const HuihuiPartPose identity = HuihuiPartPose();
  static const HuihuiPartPose hidden = HuihuiPartPose(opacity: 0);
}

/// 某一时刻的整体绑定姿态。
class HuihuiRigPose {
  const HuihuiRigPose({
    this.root = HuihuiPartPose.identity,
    required this.parts,
    required this.face,
  });

  final HuihuiPartPose root;
  final Map<HuihuiPart, HuihuiPartPose> parts;
  final HuihuiFace face;

  HuihuiPartPose part(HuihuiPart part) =>
      parts[part] ?? HuihuiPartPose.identity;
}

/// rig 图层路径与按零件/表情取路径。
abstract final class HuihuiRigAssets {
  static const String dir = 'assets/games/common/huihui/rig';
  static const String tail = '$dir/huihui_tail.png';
  static const String body = '$dir/huihui_body.png';
  static const String footLeft = '$dir/huihui_foot_left.png';
  static const String footRight = '$dir/huihui_foot_right.png';
  static const String armLeft = '$dir/huihui_arm_left.png';
  static const String armRight = '$dir/huihui_arm_right.png';
  static const String headNormal = '$dir/huihui_head_normal.png';
  static const String headHappy = '$dir/huihui_head_happy.png';
  static const String headSleepy = '$dir/huihui_head_sleepy.png';
  static const String spoon = '$dir/huihui_spoon.png';

  static const List<String> allRefs = [
    tail,
    body,
    footLeft,
    footRight,
    armLeft,
    armRight,
    headNormal,
    headHappy,
    headSleepy,
    spoon,
  ];

  static String refFor(HuihuiPart part, HuihuiFace face) => switch (part) {
        HuihuiPart.tail => tail,
        HuihuiPart.body => body,
        HuihuiPart.footLeft => footLeft,
        HuihuiPart.footRight => footRight,
        HuihuiPart.armLeft => armLeft,
        HuihuiPart.armRight => armRight,
        HuihuiPart.head => switch (face) {
            HuihuiFace.normal => headNormal,
            HuihuiFace.happy => headHappy,
            HuihuiFace.sleepy => headSleepy,
          },
        HuihuiPart.spoon => spoon,
      };
}

/// 各零件/整体的旋转枢轴（960 画布归一化坐标，按灰蓝英短坐姿定稿）。
abstract final class HuihuiRigPivots {
  static const HuihuiPoint root = HuihuiPoint(0.49, 0.94);
  static const HuihuiPoint tail = HuihuiPoint(0.72, 0.73);
  static const HuihuiPoint body = HuihuiPoint(0.49, 0.94);
  static const HuihuiPoint footLeft = HuihuiPoint(0.27, 0.80);
  static const HuihuiPoint footRight = HuihuiPoint(0.705, 0.80);
  static const HuihuiPoint armLeft = HuihuiPoint(0.37, 0.68);
  static const HuihuiPoint armRight = HuihuiPoint(0.60, 0.68);
  static const HuihuiPoint head = HuihuiPoint(0.49, 0.43);
  static const HuihuiPoint spoon = HuihuiPoint(0.595, 0.89);

  static HuihuiPoint of(HuihuiPart part) => switch (part) {
        HuihuiPart.tail => tail,
        HuihuiPart.body => body,
        HuihuiPart.footLeft => footLeft,
        HuihuiPart.footRight => footRight,
        HuihuiPart.armLeft => armLeft,
        HuihuiPart.armRight => armRight,
        HuihuiPart.head => head,
        HuihuiPart.spoon => spoon,
      };

  /// 只有小勺挂在右手臂上，其余零件直接挂在 root 下。
  static HuihuiPart? parentOf(HuihuiPart part) =>
      part == HuihuiPart.spoon ? HuihuiPart.armRight : null;
}

/// 一套灰灰动画片段：元数据 + 按时间求姿态的纯函数。
class HuihuiClip {
  const HuihuiClip({
    required this.id,
    required this.duration,
    required this.loop,
    required this.face,
    required this.effects,
    required this.poseAtSeconds,
  });

  final String id;
  final Duration duration;
  final bool loop;
  final HuihuiFace face;
  final List<HuihuiEffectKind> effects;
  final HuihuiRigPose Function(double seconds) poseAtSeconds;

  HuihuiRigPose poseAt(Duration elapsed) =>
      poseAtSeconds(elapsed.inMicroseconds / Duration.microsecondsPerSecond);
}

String normalizeHuihuiAnimId(String animId) {
  final id = animId.trim();
  return id.startsWith('huihui_') ? id.substring(7) : id;
}

HuihuiClip? huihuiClipFor(String animId) =>
    _huihuiClips[normalizeHuihuiAnimId(animId)];

const double _deg = math.pi / 180;
const double _twoPi = math.pi * 2;

double _clamp01(double v) => v.clamp(0.0, 1.0).toDouble();

double _easeInOut(double t) {
  final x = _clamp01(t);
  return x * x * (3 - 2 * x);
}

HuihuiRigPose _rigPose({
  HuihuiPartPose root = HuihuiPartPose.identity,
  HuihuiPartPose tail = HuihuiPartPose.identity,
  HuihuiPartPose body = HuihuiPartPose.identity,
  HuihuiPartPose footLeft = HuihuiPartPose.identity,
  HuihuiPartPose footRight = HuihuiPartPose.identity,
  HuihuiPartPose armLeft = HuihuiPartPose.identity,
  HuihuiPartPose armRight = HuihuiPartPose.identity,
  HuihuiPartPose head = HuihuiPartPose.identity,
  HuihuiPartPose spoon = HuihuiPartPose.hidden,
  required HuihuiFace face,
}) =>
    HuihuiRigPose(
      root: root,
      face: face,
      parts: {
        HuihuiPart.tail: tail,
        HuihuiPart.body: body,
        HuihuiPart.footLeft: footLeft,
        HuihuiPart.footRight: footRight,
        HuihuiPart.armLeft: armLeft,
        HuihuiPart.armRight: armRight,
        HuihuiPart.head: head,
        HuihuiPart.spoon: spoon,
      },
    );

HuihuiRigPose _idlePose(double seconds) {
  const d = 3.2;
  final u = _clamp01(seconds / d);
  final ph = _twoPi * u;
  final breath = (1 - math.cos(ph)) / 2;
  final sway = math.sin(ph);
  return _rigPose(
    face: HuihuiFace.normal,
    body: HuihuiPartPose(scaleX: 1 + 0.012 * breath, scaleY: 1 - 0.025 * breath),
    head: HuihuiPartPose(dy: 0.008 * breath, rotation: 1.5 * _deg * sway),
    tail: HuihuiPartPose(rotation: 7 * _deg * sway),
    armLeft: HuihuiPartPose(rotation: 2 * _deg * math.sin(ph + 0.5)),
    armRight: HuihuiPartPose(rotation: -2 * _deg * math.sin(ph + 0.5)),
  );
}

HuihuiRigPose _walkPose(double seconds) {
  const d = 1.2;
  final u = _clamp01(seconds / d);
  final ph = _twoPi * u;
  final s = math.sin(ph);
  final liftLeft = math.max(0.0, s);
  final liftRight = math.max(0.0, -s);
  return _rigPose(
    face: HuihuiFace.normal,
    root: HuihuiPartPose(dy: -0.02 * s * s),
    body: HuihuiPartPose(rotation: 3 * _deg * s),
    footLeft: HuihuiPartPose(dy: -0.03 * liftLeft, rotation: 10 * _deg * liftLeft),
    footRight: HuihuiPartPose(dy: -0.03 * liftRight, rotation: -10 * _deg * liftRight),
    armLeft: HuihuiPartPose(rotation: 12 * _deg * s),
    armRight: HuihuiPartPose(rotation: -12 * _deg * s),
    tail: HuihuiPartPose(rotation: 10 * _deg * s),
    head: HuihuiPartPose(rotation: 2 * _deg * s),
  );
}

HuihuiRigPose _happyPose(double seconds) {
  const d = 1.0;
  final t = seconds.clamp(0.0, d).toDouble();
  final anticip = math.sin(math.pi * _clamp01(t / 0.3));
  final j = _clamp01((t - 0.25) / 0.4);
  final jump = math.sin(math.pi * j);
  final raise = _easeInOut(_clamp01((t - 0.25) / 0.4));
  final armRot = 120 * _deg * raise;
  return _rigPose(
    face: HuihuiFace.happy,
    root: HuihuiPartPose(dy: -0.05 * jump),
    body: HuihuiPartPose(
      scaleX: 1 + 0.025 * anticip,
      scaleY: 1 - 0.05 * anticip,
    ),
    armLeft: HuihuiPartPose(rotation: armRot),
    armRight: HuihuiPartPose(rotation: -armRot),
    head: HuihuiPartPose(rotation: 4 * _deg * math.sin(_twoPi * j)),
    tail: HuihuiPartPose(rotation: 10 * _deg * jump),
  );
}

HuihuiRigPose _encouragePose(double seconds) {
  const d = 1.2;
  final t = seconds.clamp(0.0, d).toDouble();
  final u = t / d;
  final env = _easeInOut(_clamp01(t / 0.25)) *
      (1 - _easeInOut(_clamp01((t - 0.95) / 0.25)));
  final wave = math.sin(_twoPi * 2 * u);
  return _rigPose(
    face: HuihuiFace.normal,
    body: HuihuiPartPose(rotation: 2 * _deg * wave * env),
    armLeft: HuihuiPartPose(rotation: 3 * _deg * wave * env),
    armRight: HuihuiPartPose(rotation: -(110 + 20 * wave) * _deg * env),
    head: HuihuiPartPose(rotation: 7 * _deg * env),
    tail: HuihuiPartPose(rotation: 8 * _deg * wave * env),
  );
}

HuihuiRigPose _clapPose(double seconds) {
  const d = 1.1;
  final t = seconds.clamp(0.0, d).toDouble();
  final u = t / d;
  final meet = (1 - math.cos(_twoPi * 3 * u)) / 2;
  // 坐姿前爪本就靠近中线，约 18° 即可在身前合拢；角度再大会使两爪交叉穿模。
  final armRot = 18 * _deg * meet;
  return _rigPose(
    face: HuihuiFace.happy,
    root: HuihuiPartPose(dy: 0.008 * meet),
    body: HuihuiPartPose(scaleY: 1 - 0.012 * meet),
    armLeft: HuihuiPartPose(rotation: -armRot),
    armRight: HuihuiPartPose(rotation: armRot),
    head: HuihuiPartPose(rotation: -2 * _deg * meet),
    tail: HuihuiPartPose(rotation: 4 * _deg * meet),
  );
}

HuihuiRigPose _eatPose(double seconds) {
  const d = 2.0;
  final t = seconds.clamp(0.0, d).toDouble();
  final raise = _easeInOut(_clamp01(t / 0.6)) *
      (1 - _easeInOut(_clamp01((t - 1.7) / 0.3)));
  final chewU = _clamp01((t - 0.6) / 1.1);
  final chew = (t >= 0.6 && t <= 1.7)
      ? math.sin(_twoPi * 2 * chewU) * math.sin(math.pi * chewU)
      : 0.0;
  final spoonFade = 1 - _easeInOut(_clamp01((t - 1.7) / 0.3));
  return _rigPose(
    face: HuihuiFace.happy,
    body: HuihuiPartPose(scaleY: 1 - 0.01 * raise),
    armLeft: HuihuiPartPose(rotation: -8 * _deg * raise),
    armRight: HuihuiPartPose(rotation: (125 * raise + 4 * chew) * _deg),
    head: HuihuiPartPose(
      dy: 0.010 * raise + 0.008 * chew,
      rotation: 4 * _deg * raise + 2 * _deg * chew,
    ),
    tail: HuihuiPartPose(rotation: 5 * _deg * raise),
    spoon: HuihuiPartPose(opacity: spoonFade),
  );
}

HuihuiRigPose _sleepyPose(double seconds) {
  const d = 2.4;
  final t = seconds.clamp(0.0, d).toDouble();
  final settle = _easeInOut(_clamp01(t / 1.2));
  final breathU = _clamp01((t - 1.2) / 1.2);
  final breath = t > 1.2 ? (1 - math.cos(_twoPi * breathU)) / 2 : 0.0;
  return _rigPose(
    face: HuihuiFace.sleepy,
    root: HuihuiPartPose(dy: 0.010 * settle),
    body: HuihuiPartPose(scaleY: 1 - 0.05 * settle + 0.006 * breath * settle),
    head: HuihuiPartPose(
      dy: 0.028 * settle + 0.003 * breath * settle,
      rotation: 7 * _deg * settle,
    ),
    armLeft: HuihuiPartPose(rotation: 3 * _deg * settle),
    armRight: HuihuiPartPose(rotation: -3 * _deg * settle),
    tail: HuihuiPartPose(rotation: 12 * _deg * settle),
  );
}

HuihuiRigPose _dancePose(double seconds) {
  const d = 1.2;
  final t = seconds.clamp(0.0, d).toDouble();
  final ph = _twoPi * (t / d);
  final s = math.sin(ph);
  final bounce = (1 - math.cos(2 * ph)) / 2;
  // 左右臂交替抬到约 100°、落下约 18°，同时向下时收在身侧，避免同帧水平张开。
  final liftLeft = _easeInOut(math.max(0.0, s));
  final liftRight = _easeInOut(math.max(0.0, -s));
  return _rigPose(
    face: HuihuiFace.happy,
    root: HuihuiPartPose(
      dx: 0.045 * s,
      dy: -0.025 * bounce,
      rotation: 5 * _deg * s,
    ),
    body: HuihuiPartPose(scaleY: 1 - 0.012 * bounce),
    armLeft: HuihuiPartPose(rotation: (18 + 82 * liftLeft) * _deg),
    armRight: HuihuiPartPose(rotation: -(18 + 82 * liftRight) * _deg),
    footLeft: HuihuiPartPose(
      dy: -0.02 * liftLeft,
      rotation: 6 * _deg * liftLeft,
    ),
    footRight: HuihuiPartPose(
      dy: -0.02 * liftRight,
      rotation: -6 * _deg * liftRight,
    ),
    head: HuihuiPartPose(rotation: -5 * _deg * s),
    tail: HuihuiPartPose(rotation: 12 * _deg * s),
  );
}

final Map<String, HuihuiClip> _huihuiClips = {
  'idle': HuihuiClip(
    id: 'idle',
    duration: const Duration(milliseconds: 3200),
    loop: true,
    face: HuihuiFace.normal,
    effects: const [],
    poseAtSeconds: _idlePose,
  ),
  'walk': HuihuiClip(
    id: 'walk',
    duration: const Duration(milliseconds: 1200),
    loop: false,
    face: HuihuiFace.normal,
    effects: const [],
    poseAtSeconds: _walkPose,
  ),
  'happy': HuihuiClip(
    id: 'happy',
    duration: const Duration(milliseconds: 1000),
    loop: false,
    face: HuihuiFace.happy,
    effects: const [HuihuiEffectKind.stars],
    poseAtSeconds: _happyPose,
  ),
  'encourage': HuihuiClip(
    id: 'encourage',
    duration: const Duration(milliseconds: 1200),
    loop: false,
    face: HuihuiFace.normal,
    effects: const [HuihuiEffectKind.sparkles],
    poseAtSeconds: _encouragePose,
  ),
  'clap': HuihuiClip(
    id: 'clap',
    duration: const Duration(milliseconds: 1100),
    loop: false,
    face: HuihuiFace.happy,
    effects: const [HuihuiEffectKind.flash],
    poseAtSeconds: _clapPose,
  ),
  'eat': HuihuiClip(
    id: 'eat',
    duration: const Duration(milliseconds: 2000),
    loop: false,
    face: HuihuiFace.happy,
    effects: const [HuihuiEffectKind.hearts],
    poseAtSeconds: _eatPose,
  ),
  'sleepy': HuihuiClip(
    id: 'sleepy',
    duration: const Duration(milliseconds: 2400),
    loop: false,
    face: HuihuiFace.sleepy,
    effects: const [HuihuiEffectKind.zzz],
    poseAtSeconds: _sleepyPose,
  ),
  'dance': HuihuiClip(
    id: 'dance',
    duration: const Duration(milliseconds: 1200),
    loop: true,
    face: HuihuiFace.happy,
    effects: const [HuihuiEffectKind.notes],
    poseAtSeconds: _dancePose,
  ),
};

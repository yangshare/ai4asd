import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../games_providers.dart';
import '../widgets/game_placeholder.dart';
import 'huihui_rig.dart';
import 'huihui_rig_view.dart';

/// 年糕分层绑定播放器：8 套动作由 HuihuiRigView 以 60fps 连续插值驱动。
/// 循环动画循环播放；一次性动画播完定格（可接 [afterAnimId]）；
/// 未知动画显示占位并记录缺失素材。
class HuihuiPlayer extends ConsumerStatefulWidget {
  const HuihuiPlayer({
    super.key,
    required this.animId,
    required this.size,
    this.afterAnimId,
  });

  final String animId;
  final double size;
  final String? afterAnimId;

  @override
  ConsumerState<HuihuiPlayer> createState() => _HuihuiPlayerState();
}

class _HuihuiPlayerState extends ConsumerState<HuihuiPlayer>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<Duration> _elapsed = ValueNotifier(Duration.zero);
  String _rawAnim = '';
  HuihuiClip? _clip;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _loadAnim(widget.animId, notify: false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _precacheLayers();
  }

  @override
  void didUpdateWidget(covariant HuihuiPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animId != widget.animId) {
      _loadAnim(widget.animId);
    } else if (oldWidget.afterAnimId != widget.afterAnimId &&
        _completed &&
        widget.afterAnimId != null &&
        widget.afterAnimId!.isNotEmpty) {
      _loadAnim(widget.afterAnimId!);
    } else if (oldWidget.size != widget.size) {
      _precacheLayers();
    }
  }

  void _loadAnim(String animId, {bool notify = true}) {
    final raw = animId.trim();
    final id = normalizeHuihuiAnimId(raw);
    final clip = huihuiClipFor(id);
    _rawAnim = raw;
    _clip = clip;
    _elapsed.value = Duration.zero;
    _completed = false;
    _ticker.stop();
    if (clip == null) {
      ref.read(gameAssetResolverProvider).reportMissing('huihui_$id');
    } else {
      _ticker.start();
    }
    if (notify) {
      _precacheLayers();
      if (mounted) setState(() {});
    }
  }

  void _precacheLayers() {
    if (!mounted) return;
    final decodePx = HuihuiRigView.decodeWidth(widget.size);
    for (final refPath in HuihuiRigAssets.allRefs) {
      unawaited(
        precacheImage(
          ResizeImage(AssetImage(refPath), width: decodePx),
          context,
          onError: (_, _) {},
        ),
      );
    }
  }

  void _onTick(Duration elapsed) {
    final clip = _clip;
    if (clip == null) {
      _ticker.stop();
      return;
    }
    if (clip.loop) {
      final micros = clip.duration.inMicroseconds;
      _elapsed.value = micros <= 0
          ? Duration.zero
          : Duration(microseconds: elapsed.inMicroseconds % micros);
      return;
    }
    if (elapsed >= clip.duration) {
      if (_completed) return;
      _completed = true;
      _elapsed.value = clip.duration;
      final after = widget.afterAnimId;
      if (after != null && after.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _loadAnim(after);
        });
      } else {
        _ticker.stop();
      }
      return;
    }
    _elapsed.value = elapsed;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _elapsed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clip = _clip;
    if (clip == null) {
      return GamePlaceholder(
        ref: 'huihui_$_rawAnim',
        width: widget.size,
        height: widget.size,
      );
    }
    return AnimatedBuilder(
      animation: _elapsed,
      builder: (context, _) {
        final elapsed = _elapsed.value;
        return HuihuiRigView(
          key: ValueKey('huihui-rig-${clip.id}'),
          clip: clip,
          elapsed: elapsed,
          size: widget.size,
          effectsVisible: clip.loop || elapsed < clip.duration,
        );
      },
    );
  }
}

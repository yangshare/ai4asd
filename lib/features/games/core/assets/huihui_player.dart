import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/painting.dart' show ResizeImage;
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../games_providers.dart';
import '../widgets/game_placeholder.dart';
import 'game_asset_image.dart';
import 'game_asset_resolver.dart';

/// 灰灰序列帧播放器：默认 12fps（idle 1 秒/帧）；循环动画（idle/dance）循环，
/// 其余播完停末帧。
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
  late String _anim;
  late List<String> _frames;
  int _frameIndex = 0;
  bool _finished = false;

  int get _decodePx =>
      ((widget.size * 1.5).round().clamp(256, 960)).toInt();

  @override
  void initState() {
    super.initState();
    _anim = widget.animId;
    _frames = ref.read(gameAssetResolverProvider).huihuiFrames(_anim);
    _ticker = createTicker(_onTick);
    if (_frames.isNotEmpty) _ticker.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _precacheFrames();
  }

  @override
  void didUpdateWidget(covariant HuihuiPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animId != widget.animId) {
      _switchAnim(widget.animId);
    } else if (oldWidget.afterAnimId != widget.afterAnimId &&
        _finished &&
        widget.afterAnimId != null &&
        widget.afterAnimId!.isNotEmpty) {
      _switchAnim(widget.afterAnimId!);
    }
  }

  void _precacheFrames() {
    if (!mounted || _frames.isEmpty) return;
    final decodePx = _decodePx;
    for (final frame in _frames) {
      unawaited(
        precacheImage(
          ResizeImage(AssetImage(frame), width: decodePx),
          context,
          onError: (_, _) {},
        ),
      );
    }
  }

  void _switchAnim(String animId) {
    _anim = animId;
    _frames = ref.read(gameAssetResolverProvider).huihuiFrames(animId);
    _frameIndex = 0;
    _finished = false;
    _ticker.stop();
    if (_frames.isNotEmpty) _ticker.start();
    _precacheFrames();
    if (mounted) setState(() {});
  }

  void _onTick(Duration elapsed) {
    if (_frames.isEmpty) {
      _ticker.stop();
      return;
    }
    final frameMicros =
        GameAssetResolver.huihuiFrameDuration(_anim).inMicroseconds;
    final rawIndex = (elapsed.inMicroseconds / frameMicros).floor();
    final loop = GameAssetResolver.isHuihuiLoop(_anim);
    if (!loop && rawIndex >= _frames.length) {
      if (_finished) return;
      _finished = true;
      final after = widget.afterAnimId;
      if (after != null && after.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _switchAnim(after);
        });
      } else {
        _ticker.stop();
        if (_frameIndex != _frames.length - 1) {
          setState(() => _frameIndex = _frames.length - 1);
        }
      }
      return;
    }
    final next = loop ? rawIndex % _frames.length : rawIndex;
    if (next != _frameIndex) {
      setState(() => _frameIndex = next);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_frames.isEmpty) {
      return GamePlaceholder(
        ref: 'huihui_$_anim',
        width: widget.size,
        height: widget.size,
      );
    }
    final index = _frameIndex.clamp(0, _frames.length - 1).toInt();
    return GameAssetImage(
      ref: _frames[index],
      width: widget.size,
      height: widget.size,
      gaplessPlayback: true,
      cacheWidth: _decodePx,
    );
  }
}

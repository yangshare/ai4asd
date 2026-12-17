import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/assets/game_asset_image.dart';
import '../core/audio/game_audio.dart';
import '../core/config/game_settings.dart';
import '../core/games_providers.dart';
import '../core/lifecycle/game_scheduler.dart';
import '../core/stage/game_stage.dart';
import '../core/widgets/game_back_button.dart';
import '../core/widgets/game_pressable.dart';

/// 游戏模式选择页：大图卡展示配置里的全部模式，点卡片播模式名语音，
/// 语音播完（或 1.5 秒兜底）后进入对应模式。
class GameModeSelectScreen extends ConsumerStatefulWidget {
  const GameModeSelectScreen({super.key, required this.gameId});

  final String gameId;

  @override
  ConsumerState<GameModeSelectScreen> createState() =>
      _GameModeSelectScreenState();
}

class _GameModeSelectScreenState extends ConsumerState<GameModeSelectScreen> {
  static const Set<String> _knownGames = {'g1', 'g2', 'g3', 'g4', 'g5'};

  GameConfig? _config;
  bool _invalid = false;
  String? _selectedModeId;
  bool _navigating = false;
  int _tapGeneration = 0;
  bool _disposed = false;
  GameTimer? _fallbackTimer;
  late final GameAudio _audio;
  late final GameScheduler _scheduler;

  @override
  void initState() {
    super.initState();
    _audio = ref.read(gameAudioProvider);
    _scheduler = ref.read(gameSchedulerProvider);
    if (!_knownGames.contains(widget.gameId)) {
      _invalid = true;
      ref.read(gameDataStoreProvider).logError('未知游戏模式选择(${widget.gameId})');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/games');
      });
      return;
    }
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final config = await ref
          .read(gameConfigRepositoryProvider)
          .load(widget.gameId);
      if (!mounted) return;
      setState(() => _config = config);
    } catch (e) {
      debugPrint('模式选择装配失败(${widget.gameId}): $e');
      try {
        ref
            .read(gameDataStoreProvider)
            .logError('模式选择装配失败(${widget.gameId}): $e');
      } catch (_) {
        // 数据目录不可用等情况下不再二次抛出。
      }
      if (!mounted) return;
      setState(() => _invalid = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/games');
      });
    }
  }

  void _onTapMode(GameModeCard card) {
    if (_navigating) return;
    final generation = ++_tapGeneration;
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    setState(() => _selectedModeId = card.id);
    unawaited(_audio.playSfx('sfx_click.wav'));
    final started = _scheduler.now();
    var fired = false;
    void go() {
      if (fired || _disposed || !mounted || generation != _tapGeneration) {
        return;
      }
      fired = true;
      _fallbackTimer?.cancel();
      _navigating = true;
      context.push('/games/${widget.gameId}/${card.id}');
    }

    if (card.voice.isEmpty) {
      go();
      return;
    }
    _fallbackTimer = _scheduler.schedule(
      const Duration(milliseconds: 1500),
      go,
    );
    unawaited(
      _audio.playVoice(card.voice, queue: false, interrupt: true).then((_) {
        if (fired || _disposed || !mounted || generation != _tapGeneration) {
          return;
        }
        final elapsed = _scheduler.now().difference(started);
        if (elapsed < const Duration(milliseconds: 50)) {
          // 立即完成视为资源缺失：保持兜底计时到固定时长。
          return;
        }
        go();
      }),
    );
  }

  void _onBack() {
    _tapGeneration++;
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    _audio.stopVoice();
    context.go('/games');
  }

  @override
  void dispose() {
    _disposed = true;
    _fallbackTimer?.cancel();
    _audio.stopVoice();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final config = _config;
    if (config == null || _invalid) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, _) {},
        child: const Scaffold(
          backgroundColor: Colors.black,
          body: SizedBox.expand(),
        ),
      );
    }
    final cards = config.modeCards;
    final size = switch (cards.length) {
      2 => 460.0,
      3 => 400.0,
      4 => 350.0,
      _ => 300.0,
    };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, _) {},
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GameStage(
          child: Stack(
            children: [
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFFFF3E0), Color(0xFFFFE0B2)],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 24,
                top: 24,
                child: GameBackButton(
                  key: const ValueKey('game-mode-back'),
                  onTap: _onBack,
                ),
              ),
              Positioned(
                left: 875,
                top: 22,
                child: GameAssetImage(
                  ref: 'ui_home_icon_${widget.gameId}@2x.png',
                  width: 170,
                  height: 170,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 202,
                child: Text(
                  config.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 54,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF5D4037),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 330,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < cards.length; i++) ...[
                      if (i > 0) const SizedBox(width: 44),
                      _ModeCard(
                        gameId: widget.gameId,
                        card: cards[i],
                        size: size,
                        selected: _selectedModeId == cards[i].id,
                        onTap: () => _onTapMode(cards[i]),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.gameId,
    required this.card,
    required this.size,
    required this.selected,
    required this.onTap,
  });

  final String gameId;
  final GameModeCard card;
  final double size;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final inner = size * 0.66;
    return GamePressable(
      key: ValueKey('game-mode-$gameId-${card.id}'),
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedScale(
            scale: selected ? 1.04 : 1.0,
            duration: const Duration(milliseconds: 150),
            child: Stack(
              alignment: Alignment.center,
              children: [
                GameAssetImage(
                  ref: 'ui_card_frame@2x.png',
                  width: size,
                  height: size,
                ),
                SizedBox(
                  width: inner,
                  height: inner,
                  child: GameAssetImage(
                    ref: card.image,
                    width: inner,
                    height: inner,
                  ),
                ),
                if (selected)
                  Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(size * 0.12),
                      border: Border.all(
                        color: const Color(0xFFFFB300),
                        width: 8,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 6),
            decoration: BoxDecoration(
              color: selected
                  ? const Color(0xFFFFB300)
                  : const Color(0xE6FFFFFF),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              card.label,
              style: TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.bold,
                color: selected ? Colors.white : const Color(0xFF5D4037),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

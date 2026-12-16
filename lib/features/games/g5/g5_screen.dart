import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/assets/game_asset_image.dart';
import '../core/assets/huihui_player.dart';
import '../core/audio/game_audio.dart';
import '../core/config/g5_config.dart';
import '../core/config/game_settings.dart';
import '../core/data/game_data_store.dart';
import '../core/data/game_progress.dart';
import '../core/data/game_progress_store.dart';
import '../core/lifecycle/game_lifecycle.dart';
import '../core/lifecycle/game_scheduler.dart';
import '../core/stage/game_scene.dart';
import '../core/stage/game_stage.dart';
import '../core/widgets/game_celebration.dart';
import '../core/widgets/game_praise_button.dart';
import 'g5_controller.dart';

class G5Runtime implements GameRuntime {
  G5Runtime({
    required G5Config config,
    required G5LevelConfig level,
    required GameProgress initialProgress,
    required GameScheduler scheduler,
    required GameAudio audio,
    required GameDataStore dataStore,
    required GameProgressStore progressStore,
    required GameSettings settings,
    required Random random,
    required VoidCallback onRoundFinished,
  }) : controller = G5Controller(
          config: config,
          level: level,
          initialProgress: initialProgress,
          scheduler: scheduler,
          audio: audio,
          dataStore: dataStore,
          progressStore: progressStore,
          settings: settings,
          random: random,
          onRoundFinished: onRoundFinished,
        );

  final G5Controller controller;

  @override
  Widget buildScene(BuildContext context, GamePhase phase) =>
      G5Screen(controller: controller, phase: phase);

  @override
  void startDemo(VoidCallback onDone) => controller.startDemo(onDone);

  @override
  void cancelDemo() => controller.cancelDemo();

  @override
  void startTrial() => controller.startTrial();

  @override
  void dispose() => controller.dispose();
}

class G5Screen extends StatefulWidget {
  const G5Screen({
    super.key,
    required this.controller,
    required this.phase,
  });

  final G5Controller controller;
  final GamePhase phase;

  @override
  State<G5Screen> createState() => _G5ScreenState();
}

class _G5ScreenState extends State<G5Screen> {
  int _lastBurst = 0;
  bool _showBurst = false;
  GameTimer? _burstTimer;

  G5Controller get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.addListener(_onChanged);
  }

  void _onChanged() {
    if (c.notesBurstToken != _lastBurst) {
      _lastBurst = c.notesBurstToken;
      _showBurst = true;
      _burstTimer?.cancel();
      _burstTimer = c.scheduler.schedule(
        const Duration(milliseconds: 800),
        () {
          if (mounted) setState(() => _showBurst = false);
        },
      );
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    c.removeListener(_onChanged);
    _burstTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final demo = widget.phase == GamePhase.demo && c.demoActive;
    final showPraise =
        c.praiseEnabled || (demo && c.isAMode && c.demoPraisePulse);
    return GameScene(
      background: GameAssetImage(
        ref: c.config.bg,
        width: GameStage.designWidth,
        height: GameStage.designHeight,
        fit: BoxFit.cover,
      ),
      child: Stack(
        children: [
          if (c.isAMode) ..._buildA(demo) else ..._buildB(demo),
          if (widget.phase.showsSceneHuihui)
            Positioned(
              left: 40,
              top: 860,
              child: GestureDetector(
                key: const ValueKey('g5-huihui'),
                onTap: c.tapHuihui,
                child: HuihuiPlayer(
                  animId: c.state == G5State.a3Timeout ||
                          c.state == G5State.bReplay
                      ? 'encourage'
                      : (c.state == G5State.a4 ? 'happy' : 'idle'),
                  size: 280,
                ),
              ),
            ),
          if (_showBurst)
            const Positioned.fill(child: GameCelebration()),
          if (showPraise)
            Positioned(
              right: 80,
              bottom: 80,
              child: GamePraiseButton(
                key: const ValueKey('g5-praise-button'),
                pulse: demo ? c.demoPraisePulse : c.showPraiseHint,
                onTap: demo ? () {} : c.confirmYes,
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildA(bool demo) {
    final animals =
        c.activeAnimals.isEmpty ? c.config.animals : c.activeAnimals;
    if (animals.isEmpty) return const [];
    const preferredSize = 400.0;
    const minGap = 30.0;
    final count = animals.length;
    final availableSize = (1920 - (count + 1) * minGap) / count;
    final size = preferredSize < availableSize ? preferredSize : availableSize;
    final gap = ((1920 - count * size) / (count + 1))
        .clamp(minGap, 120.0)
        .toDouble();
    final total = count * size + (count - 1) * gap;
    final left = (1920 - total) / 2;
    final currentId = demo
        ? c.demoAnimalId
        : (c.currentAnimal?.id ?? c.demoAnimalId);
    final useDemoAnimal = demo && c.demoAnimalId != null;
    return [
      for (var i = 0; i < animals.length; i++)
        Positioned(
          left: left + i * (size + gap),
          top: 220,
          width: size,
          height: size,
          child: _AnimalCard(
            key: ValueKey('g5-animal-${animals[i].id}'),
            animal: animals[i],
            size: size,
            completed: !demo && c.completedAnimalIds.contains(animals[i].id),
            active: useDemoAnimal
                ? animals[i].id == c.demoAnimalId
                : currentId == animals[i].id && c.currentAnimal != null,
            useCallFrame: useDemoAnimal
                ? animals[i].id == c.demoAnimalId && c.demoCallFrame
                : !demo && currentId == animals[i].id && c.showCallFrame,
            scale: useDemoAnimal
                ? (animals[i].id == c.demoAnimalId ? 1.15 : 1.0)
                : (currentId == animals[i].id &&
                        (c.state == G5State.a2 || c.state == G5State.a4)
                    ? 1.12
                    : 1.0),
            state: c.state,
            onTap: demo ||
                    c.state != G5State.a1 ||
                    c.completedAnimalIds.contains(animals[i].id)
                ? null
                : () => c.tapAnimal(animals[i].id),
          ),
        ),
    ];
  }

  List<Widget> _buildB(bool demo) {
    final song = c.config.songs.isEmpty ? null : c.config.songs.first;
    final lines = song?.lines ?? const <G5SongLine>[];
    final line = demo
        ? (lines.isEmpty ? null : lines[c.demoLineIndex % lines.length])
        : c.currentLine;
    final text = line?.text ?? '';
    final highlighted = demo ? text.length : c.highlightedChars;
    final paused = demo || c.state == G5State.bPaused;
    final hint = line?.hint ?? '';
    final showHint = hint.isNotEmpty &&
        (paused || c.state == G5State.bReplay);
    return [
      Positioned(
        left: 240,
        top: 110,
        right: 240,
        height: 260,
        child: Center(
          child: _LyricsText(
            key: const ValueKey('g5-lyrics'),
            text: text,
            highlighted: highlighted,
            paused: paused,
          ),
        ),
      ),
      if (showHint)
        Positioned(
          left: 760,
          top: 420,
          child: AnimatedScale(
            scale: demo && c.demoHintPulse ? 1.08 : 1.0,
            duration: const Duration(milliseconds: 300),
            child: GameAssetImage(
              key: const ValueKey('g5-hint'),
              ref: hint,
              width: 400,
              height: 400,
            ),
          ),
        ),
    ];
  }
}

class _AnimalCard extends StatelessWidget {
  const _AnimalCard({
    super.key,
    required this.animal,
    required this.size,
    required this.completed,
    required this.active,
    required this.useCallFrame,
    required this.scale,
    required this.state,
    required this.onTap,
  });

  final G5Animal animal;
  final double size;
  final bool completed;
  final bool active;
  final bool useCallFrame;
  final double scale;
  final G5State state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final rotating = active && state == G5State.a3;
    return Opacity(
      opacity: completed ? 0.35 : 1.0,
      child: GestureDetector(
        onTap: completed ? null : onTap,
        child: AnimatedScale(
          scale: scale,
          duration: const Duration(milliseconds: 200),
          child: Transform.rotate(
            angle: rotating ? 0.05 : 0.0,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(32),
                boxShadow: active
                    ? const [
                        BoxShadow(
                          color: Color(0x88FFC107),
                          blurRadius: 48,
                          spreadRadius: 12,
                        ),
                      ]
                    : const [],
              ),
              child: GameAssetImage(
                ref: useCallFrame ? animal.callFrame : animal.photo,
                width: size,
                height: size,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LyricsText extends StatelessWidget {
  const _LyricsText({
    super.key,
    required this.text,
    required this.highlighted,
    required this.paused,
  });

  final String text;
  final int highlighted;
  final bool paused;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          for (var i = 0; i < text.length; i++)
            TextSpan(
              text: i < highlighted ? text[i] : (paused ? '□' : text[i]),
              style: TextStyle(
                fontSize: 84,
                fontWeight: FontWeight.bold,
                color: i < highlighted
                    ? const Color(0xFFFF6F00)
                    : const Color(0xFF5D4037),
              ),
            ),
        ],
      ),
    );
  }
}

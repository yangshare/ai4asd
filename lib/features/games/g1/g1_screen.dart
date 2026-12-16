import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/assets/game_asset_image.dart';
import '../core/assets/huihui_player.dart';
import '../core/audio/game_audio.dart';
import '../core/config/g1_config.dart';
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
import '../core/widgets/game_pressable.dart';
import 'g1_controller.dart';

class G1Runtime implements GameRuntime {
  G1Runtime({
    required G1Config config,
    required G1Level level,
    required GameProgress initialProgress,
    required GameScheduler scheduler,
    required GameAudio audio,
    required GameDataStore dataStore,
    required GameProgressStore progressStore,
    required GameSettings settings,
    required Random random,
    required VoidCallback onRoundFinished,
  }) : controller = G1Controller(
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

  final G1Controller controller;

  @override
  Widget buildScene(BuildContext context, GamePhase phase) =>
      G1Screen(controller: controller, phase: phase);

  @override
  void startDemo(VoidCallback onDone) => controller.startDemo(onDone);

  @override
  void cancelDemo() => controller.cancelDemo();

  @override
  void startTrial() => controller.startTrial();

  @override
  void dispose() => controller.dispose();
}

class G1Screen extends StatelessWidget {
  const G1Screen({
    super.key,
    required this.controller,
    required this.phase,
  });

  final G1Controller controller;
  final GamePhase phase;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final c = controller;
    final demo = phase == GamePhase.demo && c.demoActive;
    final inReward =
        phase == GamePhase.trial && !demo && c.state == G1State.s6;
    final giverOverlay =
        !demo && c.state == G1State.s5 ? _giverOverlay(c) : null;
    return GameScene(
      background: GameAssetImage(
        ref: c.config.bg,
        width: GameStage.designWidth,
        height: GameStage.designHeight,
        fit: BoxFit.cover,
      ),
      veil: giverOverlay == null
          ? null
          : const ColoredBox(color: Color(0xCCFFFFFF)),
      overlay: giverOverlay,
      child: Stack(
        children: [
          if (phase.showsSceneHuihui)
            Positioned(
              left: 760,
              top: 10,
              width: 400,
              height: 300,
              child: GestureDetector(
                key: const ValueKey('g1-huihui'),
                onTap: c.replayPrompt,
                child: HuihuiPlayer(
                  animId: c.vocal || c.state == G1State.s6 ? 'happy' : 'idle',
                  afterAnimId: inReward ? 'dance' : null,
                  size: 300,
                ),
              ),
            ),
          if (demo) ..._demoSlides(c) else ..._optionCards(c),
          if (!demo && c.state == G1State.s2w) _hourglass(c),
          if (!demo && c.state == G1State.s3) _wantText(c),
          if (!demo && c.state == G1State.s4 && c.config.vocalConfirmButton)
            Positioned(
              right: 80,
              bottom: 80,
              child: GamePraiseButton(
                key: const ValueKey('g1-vocal-confirm'),
                label: '听到啦',
                onTap: c.confirmVocal,
              ),
            ),
          if (inReward) ..._rewardOverlay(),
        ],
      ),
    );
  }

  List<Widget> _optionCards(G1Controller c, {bool demo = false}) {
    final items = demo
        ? c.config.items
            .map((item) => G1Option(item: item, isNo: false))
            .toList()
        : c.options;
    final visible = demo ||
        c.state == G1State.s1 ||
        c.state == G1State.s2 ||
        c.state == G1State.s2w ||
        c.state == G1State.s3;
    if (!visible || items.isEmpty) return const [];
    const cardSize = 560.0;
    final count = items.length;
    final gap = ((1920 - count * cardSize) / (count + 1)).clamp(20.0, 150.0);
    final total = count * cardSize + (count - 1) * gap;
    final left = (1920 - total) / 2;
    return [
      for (var i = 0; i < count; i++)
        Positioned(
          left: left + i * (cardSize + gap),
          top: 360,
          width: cardSize,
          height: cardSize,
          child: _OptionCard(
            key: ValueKey('g1-option-${items[i].item.id}'),
            option: items[i],
            selected: !demo && c.selectedItem?.id == items[i].item.id,
            pulse: demo && c.demoItemId == items[i].item.id,
            onTap: !demo && c.state == G1State.s2
                ? () => c.tapOption(items[i])
                : null,
          ),
        ),
    ];
  }

  List<Widget> _demoSlides(G1Controller c) {
    return [
      ..._optionCards(c, demo: true),
      if (c.demoLabel != null)
        Positioned(
          left: 360,
          top: 940,
          width: 1200,
          height: 140,
          child: Center(
            child: Text(
              c.demoLabel!,
              key: const ValueKey('g1-demo-label'),
              style: const TextStyle(
                fontSize: 72,
                fontWeight: FontWeight.bold,
                color: Color(0xFF5D4037),
              ),
            ),
          ),
        ),
    ];
  }

  Widget _hourglass(G1Controller c) {
    return Positioned(
      left: 810,
      top: 340,
      child: _Hourglass(ref: c.level.hourglass),
    );
  }

  Widget _wantText(G1Controller c) {
    final selected = c.selectedItem;
    if (selected == null) return const SizedBox.shrink();
    final text = '我想要${selected.label}';
    final highlighted = (c.highlightFraction * text.length).ceil();
    return Positioned(
      left: 360,
      top: 960,
      width: 1200,
      height: 140,
      child: Center(
        child: Text.rich(
          TextSpan(
            children: [
              for (var i = 0; i < text.length; i++)
                TextSpan(
                  text: text[i],
                  style: TextStyle(
                    fontSize: 72,
                    fontWeight: FontWeight.bold,
                    color: i < highlighted
                        ? const Color(0xFFFF6F00)
                        : const Color(0xFF5D4037),
                  ),
                ),
            ],
          ),
          key: const ValueKey('g1-want-text'),
        ),
      ),
    );
  }

  Widget? _giverOverlay(G1Controller c) {
    final giver = c.giver;
    final selected = c.selectedItem;
    if (giver == null) return null;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GameAssetImage(ref: giver.photo, width: 420, height: 420),
          const SizedBox(height: 12),
          Text(
            '拿给${giver.name}吧',
            key: const ValueKey('g1-give-text'),
            style: const TextStyle(
              fontSize: 64,
              fontWeight: FontWeight.bold,
              color: Color(0xFF5D4037),
            ),
          ),
          if (selected != null)
            Text(
              '我想要${selected.label}',
              style: const TextStyle(
                fontSize: 36,
                color: Color(0xFF8D6E63),
              ),
            ),
          const SizedBox(height: 24),
          GamePraiseButton(
            key: const ValueKey('g1-continue'),
            label: '继续',
            onTap: c.continueFromS5,
          ),
        ],
      ),
    );
  }

  List<Widget> _rewardOverlay() => const [
        Positioned.fill(child: GameCelebration()),
      ];
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    super.key,
    required this.option,
    required this.selected,
    required this.pulse,
    required this.onTap,
  });

  final G1Option option;
  final bool selected;
  final bool pulse;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: selected || pulse ? 1.2 : 1.0,
      duration: const Duration(milliseconds: 200),
      child: GamePressable(
        onTap: onTap,
        child: Stack(
          alignment: Alignment.center,
          children: [
            GameAssetImage(
              ref: 'ui_card_frame@2x.png',
              width: 560,
              height: 560,
            ),
            GameAssetImage(
              ref: option.item.photo,
              width: 420,
              height: 420,
            ),
          ],
        ),
      ),
    );
  }
}

class _Hourglass extends StatefulWidget {
  const _Hourglass({required this.ref});

  final String ref;

  @override
  State<_Hourglass> createState() => _HourglassState();
}

class _HourglassState extends State<_Hourglass> {
  int _nudges = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const ValueKey('g1-hourglass'),
      onTap: () => setState(() => _nudges++),
      child: TweenAnimationBuilder<double>(
        key: ValueKey('hourglass-nudge-$_nudges'),
        tween: Tween(begin: _nudges.isEven ? 0.0 : -0.08, end: 0.0),
        duration: const Duration(milliseconds: 200),
        builder: (_, value, child) =>
            Transform.rotate(angle: value, child: child),
        child: GameAssetImage(ref: widget.ref, width: 280, height: 420),
      ),
    );
  }
}

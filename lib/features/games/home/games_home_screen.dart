import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/audio/audio_assets.dart';
import '../core/assets/game_asset_image.dart';
import '../core/assets/huihui_player.dart';
import '../core/stage/game_stage.dart';
import '../core/widgets/game_pressable.dart';
import 'parent_lock.dart';

/// 游戏模块 Home：暖色背景 + 灰灰待机 + 五个固定入口 + 家长锁热区。
class GamesHomeScreen extends ConsumerStatefulWidget {
  const GamesHomeScreen({super.key});

  @override
  ConsumerState<GamesHomeScreen> createState() => _GamesHomeScreenState();
}

class _GamesHomeScreenState extends ConsumerState<GamesHomeScreen> {
  @override
  void initState() {
    super.initState();
    final trainingAudio = ref.read(audioServiceProvider);
    unawaited(trainingAudio.stopBgm());
    unawaited(trainingAudio.stopQuestion());
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, _) {},
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GameStage(
          child: ParentLockHost(
            onExitHome: () {
              if (mounted) context.go('/');
            },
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
                const Positioned(
                  left: 750,
                  top: 40,
                  child: HuihuiPlayer(
                    key: ValueKey('home-huihui'),
                    animId: 'idle',
                    size: 420,
                  ),
                ),
                for (var i = 0; i < 5; i++)
                  Positioned(
                    left: 40 + i * 380,
                    top: 560,
                    width: 320,
                    height: 320,
                    child: _GameEntry(
                      key: ValueKey('game-entry-g${i + 1}'),
                      gameId: 'g${i + 1}',
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GameEntry extends StatelessWidget {
  const _GameEntry({super.key, required this.gameId});

  final String gameId;

  @override
  Widget build(BuildContext context) {
    return GamePressable(
      onTap: () => context.push('/games/$gameId'),
      child: GameAssetImage(
        ref: 'ui_home_icon_$gameId@2x.png',
        width: 320,
        height: 320,
      ),
    );
  }
}

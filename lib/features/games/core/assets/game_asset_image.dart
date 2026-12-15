import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../games_providers.dart';
import '../widgets/game_placeholder.dart';

/// 图片加载：正常 `Image.asset`；缺图/解码失败渲染占位并记日志。
class GameAssetImage extends StatelessWidget {
  const GameAssetImage({
    super.key,
    required String ref,
    required this.width,
    required this.height,
    this.fit = BoxFit.contain,
    this.gaplessPlayback = false,
    this.cacheWidth,
  }) : assetRef = ref;

  final String assetRef;
  final double width;
  final double height;
  final BoxFit fit;
  final bool gaplessPlayback;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        final resolver = ref.watch(gameAssetResolverProvider);
        final path = resolver.resolve(assetRef);
        return Image.asset(
          path,
          width: width,
          height: height,
          fit: fit,
          gaplessPlayback: gaplessPlayback,
          cacheWidth: cacheWidth,
          errorBuilder: (_, _, _) {
            resolver.reportMissing(assetRef);
            return GamePlaceholder(
              ref: assetRef,
              width: width,
              height: height,
            );
          },
        );
      },
    );
  }
}

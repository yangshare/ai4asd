import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'router.dart';
import 'theme.dart';

/// 应用根：MaterialApp.router + 主题 + 路由。
/// 前后台音频挂起/恢复在 main.dart 的 _AppLifecycleObserver 统一处理。
class Ai4asdApp extends ConsumerStatefulWidget {
  const Ai4asdApp({super.key});

  @override
  ConsumerState<Ai4asdApp> createState() => _Ai4asdAppState();
}

class _Ai4asdAppState extends ConsumerState<Ai4asdApp> {
  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'ai4asd 训练',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      routerConfig: appRouter,
    );
  }
}

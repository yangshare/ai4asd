import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/content_repository.dart';
import '../../content/models/course_round_set.dart';
import '../../content/models/course_models.dart' show CatalogBundle;
import '../../content/models/training_mode.dart';
import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';
import 'engine/round_engine.dart';
import 'engine/session_assembler.dart';
import 'widgets/training_scaffold.dart';

/// 内容仓库 Provider（main.dart override：mock / remote 一处切换）。
final contentRepositoryProvider = Provider<ContentRepository>((ref) {
  throw UnimplementedError('请在 main() 中 override contentRepositoryProvider');
});

/// 课程回合池（≙ {categoryId}/getroundres）。
final coursePoolProviderFamily = FutureProvider.autoDispose
    .family<CourseRoundSet, String>((ref, courseId) {
  return ref.watch(contentRepositoryProvider).loadCourse(courseId);
});

/// 课程入口（对应 MainScene 图标点击 → SceneMgr.toScene → GxxScene）：
/// 加载回合池 → 设置面板（或恢复上次设置直入）→ 引擎启动 → TrainingScaffold。
class TrainingScreen extends ConsumerStatefulWidget {
  const TrainingScreen({super.key, required this.courseId});

  final String courseId;

  @override
  ConsumerState<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends ConsumerState<TrainingScreen> {
  String _courseName = '';
  bool _engineStarted = false;

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final course = catalog.value?.courseById(widget.courseId);
    final courseName = course?.name ?? widget.courseId;
    if (_courseName != courseName) {
      _courseName = courseName;
    }

    final poolAsync = ref.watch(coursePoolProviderFamily(widget.courseId));

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => _exit(context)),
        title: Text(courseName),
      ),
      body: poolAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('训练内容加载失败：$e', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => ref
                      .invalidate(coursePoolProviderFamily(widget.courseId)),
                  child: const Text('重试'),
                ),
              ],
            ),
          );
        },
        data: (pool) {
          // 引擎启动改 provider 状态，不能发生在 build 期间 → post-frame。
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _startEngineOnce(pool);
          });
          return TrainingScaffold(
            courseId: widget.courseId,
            courseName: courseName,
          );
        },
      ),
    );
  }

  /// 引擎单次启动（池数据到达时；中断恢复：readingSaved → 跳过设置面板）。
  void _startEngineOnce(CourseRoundSet pool) {
    if (_engineStarted) return;
    _engineStarted = true;

    final prefs = ref.read(sharedPrefsProvider);
    final settingSaved = prefs.getBool(
        StorageKeys.progressSettingSaved(widget.courseId),
        fallback: false);
    final savedContents = prefs
        .getStringList(StorageKeys.progressSelectedContents(widget.courseId));
    final savedMode = prefs.getString(StorageKeys.progressSceneMode(widget.courseId));

    final engine = ref.read(roundEngineProvider.notifier);
    engine.start(
      pool: pool,
      config: TrainingConfig(
        courseId: widget.courseId,
        categoryId: pool.categoryId,
        // savedMode 为 null 时走默认（teachEasy），面板恢复会覆盖显示。
        mode: TrainingModeX.tryParse(savedMode),
        selectedContents: savedContents,
        cardCount: prefs.getInt(StorageKeys.progressCardCount(widget.courseId),
            fallback: 3),
      ),
      settingSaved: settingSaved && savedContents.isNotEmpty,
      toast: (msg) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
              content: Text(msg),
              duration: const Duration(milliseconds: 1500),
              behavior: SnackBarBehavior.floating));
      },
    );
  }

  void _exit(BuildContext context) {
    ref.read(roundEngineProvider.notifier).exitSession();
    context.go('/');
  }
}

/// 课程目录 Provider（主界面/训练页共用；由 home_controller 定义，此处转引）。
final catalogProvider = FutureProvider<CatalogBundle>((ref) {
  return ref.watch(contentRepositoryProvider).loadCatalog();
});

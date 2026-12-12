import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/models/course_models.dart';
import '../../core/ui/app_toast.dart';
import '../training/training_screen.dart' show catalogProvider;
import 'home_controller.dart';

/// 主界面（对应原版 MainScene，1280×720 横屏）：
/// 顶部功能栏 5 槽位（收藏/评估/家长中心/设置/公告）+ 公告条 +
/// 7 分类页横向滚动（每页 5 列课程图标墙）+ 收藏编辑模式 + 版本号。
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(homeProvider);
    final catalogAsync = ref.watch(catalogProvider);

    final kinds = catalogAsync.value?.kinds ?? const [];
    final kindsSorted = [...kinds]..sort((a, b) => a.pageOrder.compareTo(b.pageOrder));

    return Scaffold(
      body: Column(
        children: [
          _TopBar(),
          _NoticeBar(),
          Expanded(
            child: catalogAsync.when(
              loading: () =>
                  const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('课程目录加载失败：$e')),
              data: (_) => PageView.builder(
                itemCount: kindsSorted.length,
                controller: PageController(initialPage: home.pageIndex),
                onPageChanged: (i) =>
                    ref.read(homeProvider.notifier).setPage(i),
                itemBuilder: (ctx, i) =>
                    _CategoryPage(kind: kindsSorted[i]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 顶部功能栏（layoutBar：slotFavorite/slotEval/slotUserService/slotSetting/slotNotice）。
class _TopBar extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(homeProvider).mode;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: const Color(0xFFF6E7C8),
      child: Row(
        children: [
          if (context.canPop())
            IconButton(
              tooltip: '返回',
              icon: const Icon(Icons.arrow_back),
              onPressed: () => context.pop(),
            ),
          IconButton(
            tooltip: '收藏',
            icon: Icon(
              mode == FavoritesMode.normal
                  ? Icons.star_border
                  : Icons.star,
              color: const Color(0xFFFFC107),
            ),
            onPressed: () {
              // 收藏按钮：normal↔editing 切换；editing 下再按进入仅看收藏。
              final notifier = ref.read(homeProvider.notifier);
              switch (mode) {
                case FavoritesMode.normal:
                  notifier.setMode(FavoritesMode.editing);
                  AppToast.show(context, '已进入收藏编辑模式，点击图标收藏/取消');
                  break;
                case FavoritesMode.editing:
                  notifier.setMode(FavoritesMode.filtering);
                  break;
                case FavoritesMode.filtering:
                  notifier.setMode(FavoritesMode.normal);
                  break;
              }
            },
          ),
          IconButton(
            tooltip: '认知评估',
            icon: const Icon(Icons.insights, color: Color(0xFF64B5F6)),
            onPressed: () => context.push('/eval'),
          ),
          const Spacer(),
          const Text(
            'ai4asd 自闭症训练',
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF8D6E63)),
          ),
          const Spacer(),
          IconButton(
            tooltip: '家长中心',
            icon: const Icon(Icons.family_restroom, color: Color(0xFF81C784)),
            onPressed: () => context.push('/profile'),
          ),
          IconButton(
            tooltip: '设置',
            icon: const Icon(Icons.settings, color: Color(0xFFA1887F)),
            onPressed: () => context.push('/settings'),
          ),
          IconButton(
            tooltip: '公告',
            icon: const Icon(Icons.campaign, color: Color(0xFFFFB74D)),
            onPressed: () =>
                AppToast.show(context, '暂无公告'),
          ),
        ],
      ),
    );
  }
}

/// 公告条（spriteNotice + textNotice；个人版静态占位）。
class _NoticeBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 32,
      color: const Color(0xFFFFF8E1),
      alignment: Alignment.center,
      child: const Text(
        '欢迎使用 ai4asd 训练 App',
        style: TextStyle(fontSize: 14, color: Color(0xFF8D6E63)),
      ),
    );
  }
}

/// 分类页：一页 = 一个分类的 5 列课程图标墙。
class _CategoryPage extends ConsumerWidget {
  const _CategoryPage({required this.kind});

  final CatalogKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courses = ref.watch(coursesByKindProvider(kind.kindId));
    final mode = ref.watch(homeProvider).mode;

    if (courses.isEmpty && mode == FavoritesMode.filtering) {
      return const Center(
        child: Text(
          '没有任何收藏，请先收藏功能，或取消仅显示收藏',
          style: TextStyle(fontSize: 16, color: Color(0xFF757575)),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 5,
        mainAxisSpacing: 16,
        crossAxisSpacing: 20,
        childAspectRatio: 0.82,
      ),
      itemCount: courses.length,
      itemBuilder: (ctx, i) => _CourseIcon(course: courses[i]),
    );
  }
}

/// 课程项（btnTemplate 184×224、点击缩放 1.1、收藏星标）。
class _CourseIcon extends ConsumerStatefulWidget {
  const _CourseIcon({required this.course});

  final CatalogCourse course;

  @override
  ConsumerState<_CourseIcon> createState() => _CourseIconState();
}

class _CourseIconState extends ConsumerState<_CourseIcon> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final home = ref.watch(homeProvider);
    final isFavorite = home.favorites.contains(widget.course.courseId);
    final editing = home.mode == FavoritesMode.editing;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: () {
        // 编辑模式 → 收藏切换；正常模式 → 进训练。
        if (editing) {
          ref
              .read(homeProvider.notifier)
              .toggleFavorite(widget.course.courseId);
        } else {
          context.push('/training/${widget.course.courseId}');
        }
      },
      child: Transform.scale(
        scale: _pressed ? 1.1 : 1.0,
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isFavorite
                            ? const Color(0xFFFFC107)
                            : const Color(0xFFE0E0E0),
                        width: isFavorite ? 3 : 1,
                      ),
                      boxShadow: const [
                        BoxShadow(
                            color: Color(0x1A000000),
                            blurRadius: 6,
                            offset: Offset(0, 3)),
                      ],
                    ),
                    padding: const EdgeInsets.all(8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset(
                        widget.course.iconAsset,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Center(
                          child: Icon(Icons.image, size: 40, color: Color(0xFFBDBDBD)),
                        ),
                      ),
                    ),
                  ),
                  if (isFavorite)
                    const Positioned(
                      top: 4,
                      right: 4,
                      child: Icon(Icons.star,
                          size: 22, color: Color(0xFFFFC107)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.course.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}

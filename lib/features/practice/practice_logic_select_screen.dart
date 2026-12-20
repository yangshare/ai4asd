import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/course_catalog_repository.dart';
import '../../content/models/practice_course.dart';
import '../../core/ui/app_toast.dart';
import 'practice_logic_template.dart';

/// 逻辑课「请选择训练内容」页（对齐竞品）：
/// 浅蓝底 + 左上返回 + 居中标题 + 粉色胶囊单选（选中打 ✓）+ 右下「开始」。
///
/// 只在课程带 `contents` 时展示；无子内容的直达课/空池由本页重定向回会话路径。
class LogicSelectScreen extends ConsumerStatefulWidget {
  const LogicSelectScreen({
    super.key,
    required this.courseId,
    this.initialContentId,
  });

  final String courseId;

  /// 路由 `?content=<id>`：从会话齿轮/换内容回来时预选上次的子内容。
  final String? initialContentId;

  @override
  ConsumerState<LogicSelectScreen> createState() => _LogicSelectScreenState();
}

class _LogicSelectScreenState extends ConsumerState<LogicSelectScreen> {
  static const Color _bgColor = Color(0xFFAEE5FE);

  String? _selectedId;
  bool _redirectScheduled = false;

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialContentId;
  }

  void _deferGo(String location) {
    if (_redirectScheduled) return;
    _redirectScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go(location);
    });
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/practice?domain=2');
    }
  }

  void _start() {
    final id = _selectedId;
    if (id == null) {
      AppToast.show(context, '最少选择 1 个哦！');
      return;
    }
    context.push(
      '/practice/2/${widget.courseId}/session'
      '?content=${Uri.encodeQueryComponent(id)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(courseCatalogProvider);
    if (catalogAsync.isLoading) {
      return const Scaffold(
        backgroundColor: _bgColor,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final error = catalogAsync.error;
    if (error != null) {
      return Scaffold(
        backgroundColor: _bgColor,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('加载失败：$error', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => ref.invalidate(courseCatalogProvider),
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      );
    }
    final catalog = catalogAsync.requireValue;
    final course = catalog.findCourse(2, widget.courseId);
    final template = course == null ? null : LogicTemplate.byId(course.template);
    final allRounds = catalog.logicRoundsOf(widget.courseId);
    final roundKeys = {for (final r in allRounds) r.contentKey};
    final contents = [
      for (final c in catalog.logicContentsOf(widget.courseId))
        if (c.roundKeys.any(roundKeys.contains)) c,
    ];
    if (course == null ||
        template == null ||
        allRounds.isEmpty ||
        contents.isEmpty) {
      // 直达课（无 contents）或空池/非法数据：沿用直达会话路径。
      _deferGo('/practice/2/${widget.courseId}/session');
      return const Scaffold(backgroundColor: _bgColor, body: SizedBox.shrink());
    }
    final selectedId =
        _selectedId != null && contents.any((c) => c.id == _selectedId)
            ? _selectedId
            : null;
    return Scaffold(
      backgroundColor: _bgColor,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 64,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      key: const ValueKey('logic-select-back'),
                      tooltip: '返回',
                      icon: const Icon(
                        Icons.arrow_back,
                        size: 34,
                        color: Color(0xFFFFB300),
                      ),
                      onPressed: _back,
                    ),
                  ),
                  const Center(
                    child: Text(
                      '请选择训练内容',
                      style: TextStyle(
                        fontSize: 30,
                        color: Colors.black,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(36, 16, 36, 8),
                child: Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  children: [
                    for (final content in contents)
                      _ContentPill(
                        key: ValueKey('logic-content-${content.id}'),
                        content: content,
                        selected: selectedId == content.id,
                        onTap: () => setState(() => _selectedId = content.id),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: Align(
                alignment: Alignment.centerRight,
                child: _StartButton(
                  key: const ValueKey('logic-start'),
                  onPressed: _start,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 粉色圆角胶囊：白字单行省略号；选中时右上叠加深色 ✓（不挤动文字）。
class _ContentPill extends StatelessWidget {
  const _ContentPill({
    super.key,
    required this.content,
    required this.selected,
    required this.onTap,
  });

  final LogicContent content;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 260),
      child: Material(
        color: const Color(0xFFF76C76),
        borderRadius: BorderRadius.circular(26),
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Text(
                  content.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (selected)
                  Positioned(
                    right: -16,
                    top: -8,
                    child: Transform.rotate(
                      angle: -0.25,
                      child: Icon(
                        Icons.check,
                        key: ValueKey('logic-content-check-${content.id}'),
                        size: 30,
                        color: const Color(0xFF7B1D4F),
                      ),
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

/// 右下角蓝色「开始」按钮。
class _StartButton extends StatelessWidget {
  const _StartButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF4FA9F5),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onPressed,
        child: const SizedBox(
          width: 150,
          height: 60,
          child: Center(
            child: Text(
              '开始',
              style: TextStyle(
                fontSize: 28,
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

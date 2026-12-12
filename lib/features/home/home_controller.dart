import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../content/models/course_models.dart';
import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';
import '../training/training_screen.dart' show catalogProvider;

/// 收藏模式三态（对应原版 favoriteEditMode/favoriteOnly）。
enum FavoritesMode { normal, editing, filtering }

/// 主界面控制器：分类页索引 + 收藏集合 + 收藏编辑状态。
class HomeController extends Notifier<HomeState> {
  @override
  HomeState build() {
    final prefs = ref.read(sharedPrefsProvider);
    ref.keepAlive();
    return HomeState(
      favorites: prefs.getStringList(StorageKeys.favorites).toSet(),
    );
  }

  void setPage(int index) {
    state = state.copyWith(pageIndex: index);
  }

  /// 收藏/取消收藏（原版 toggleNodeFavorite，纯本地无同步）。
  void toggleFavorite(String courseId) {
    final next = {...state.favorites};
    if (!next.remove(courseId)) {
      next.add(courseId);
    }
    state = state.copyWith(favorites: next);
    ref
        .read(sharedPrefsProvider)
        .setStringList(StorageKeys.favorites, next.toList());
  }

  void setMode(FavoritesMode mode) {
    state = state.copyWith(mode: mode);
  }
}

class HomeState {
  const HomeState({
    this.favorites = const {},
    this.pageIndex = 0,
    this.mode = FavoritesMode.normal,
  });

  final Set<String> favorites;
  final int pageIndex;
  final FavoritesMode mode;

  HomeState copyWith({
    Set<String>? favorites,
    int? pageIndex,
    FavoritesMode? mode,
  }) =>
      HomeState(
        favorites: favorites ?? this.favorites,
        pageIndex: pageIndex ?? this.pageIndex,
        mode: mode ?? this.mode,
      );
}

final homeProvider = NotifierProvider<HomeController, HomeState>(HomeController.new);

/// 按分类取课程列表（catalogProvider 加载后派生）。
final coursesByKindProvider =
    Provider.family<List<CatalogCourse>, String>((ref, kindId) {
  final catalog = ref.watch(catalogProvider).value;
  if (catalog == null) return const [];
  final favorites = ref.watch(homeProvider).favorites;
  final mode = ref.watch(homeProvider).mode;
  final courses = catalog.coursesOfKind(kindId);
  // 仅看收藏过滤（favoriteOnly）。
  if (mode == FavoritesMode.filtering) {
    return courses.where((c) => favorites.contains(c.courseId)).toList();
  }
  return courses;
});

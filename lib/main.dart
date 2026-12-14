import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'content/content_repository.dart';
import 'core/audio/audio_assets.dart';
import 'core/audio/audio_service.dart';
import 'core/audio/audioplayers_service.dart';
import 'core/eval/eval_store.dart';
import 'core/eval/json_eval_store.dart';
import 'content/mock/mock_content_repository.dart';
// 切换远端仓库时取消下面注释：
// import 'content/remote/remote_content_repository.dart';
import 'core/record/file_sharer.dart';
import 'core/record/json_record_store.dart';
import 'core/record/record_store.dart';
import 'core/storage/prefs_service.dart';
import 'features/training/training_screen.dart' show contentRepositoryProvider;

/// 应用级生命周期观察者：前后台切换 → 音频 pauseAll/resumeAll
/// （对应原版 game_on_hide/show → pauseAll/resumeAll）。
class _AppLifecycleObserver with WidgetsBindingObserver {
  _AppLifecycleObserver(this._audio);

  final AudioService _audio;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _audio.pauseAll();
        break;
      case AppLifecycleState.resumed:
        _audio.resumeAll();
        break;
      default:
        break;
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 横屏锁定（原版设计分辨率 1280×720 横屏，OrientationAdapter）。
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  // 本地存储就绪（StorageMgr 对应物）。
  final prefs = PrefsService(await SharedPreferences.getInstance());

  // 记录落盘目录：应用文档目录/records/YYYY-MM-DD.json（规格 §9.2）。
  final documents = await getApplicationDocumentsDirectory();
  final RecordStore recordStore = JsonRecordStore(
    root: Directory('${documents.path}${Platform.pathSeparator}records'),
  );

  // 评估历史落盘：应用文档目录/evals.json（规格 §5.3）。
  final EvalStore evalStore = JsonEvalStore(
    file: File('${documents.path}${Platform.pathSeparator}evals.json'),
  );

  // 音频实现：素材已入库（第 2 步），运行时由 audioplayers 全离线播放；
  // 资源缺失时 AudioplayersService 内部静默降级，业务代码零改动。
  final AudioService audio = AudioplayersService();

  // 内容仓库：mock（assets JSON）⟷ remote（getroundres 风格 API）。
  // 服务端就位后对调下面两行 + 填 baseUrl 即完成切换。
  final ContentRepository repository = MockContentRepository();
  // final ContentRepositoryLike repository = RemoteContentRepository(
  //   baseUrl: 'https://your-server.example.com/api',
  //   logRequests: true, // 抓包对齐期开启日志拦截器
  // );

  final observer = _AppLifecycleObserver(audio);
  WidgetsBinding.instance.addObserver(observer);

  runApp(ProviderScope(
    overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      audioServiceProvider.overrideWithValue(audio),
      contentRepositoryProvider.overrideWithValue(repository),
      recordStoreProvider.overrideWithValue(recordStore),
      evalStoreProvider.overrideWithValue(evalStore),
      fileSharerProvider.overrideWithValue(const SharePlusFileSharer()),
      exportTempDirProvider.overrideWithValue(getTemporaryDirectory),
    ],
    child: const Ai4asdApp(),
  ));
}

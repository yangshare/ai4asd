import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// 文件分享抽象（规格 §7）：UI 只依赖本接口，测试注入假实现，
/// 不触发真实分享插件。
abstract class FileSharer {
  Future<void> shareFile(String path, {String? subject});
}

/// 分享不可用：设备上没有能接收内容的应用（与用户主动取消区分）。
class ShareUnavailableException implements Exception {
  const ShareUnavailableException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// share_plus 的 `unavailable` 表示系统没有可接收内容的应用，属于失败；
/// `dismissed` 是用户主动取消，不算异常。
void ensureShareSucceeded(ShareResult result) {
  if (result.status == ShareResultStatus.unavailable) {
    throw const ShareUnavailableException('没有可用的分享应用');
  }
}

/// 系统分享实现（share_plus）。
class SharePlusFileSharer implements FileSharer {
  const SharePlusFileSharer();

  @override
  Future<void> shareFile(String path, {String? subject}) async {
    final result = await SharePlus.instance.share(
      ShareParams(files: [XFile(path)], subject: subject),
    );
    ensureShareSucceeded(result);
  }
}

/// main() 注入（与 RecordStore 同风格）。
final fileSharerProvider = Provider<FileSharer>((ref) {
  throw UnimplementedError('请在 main() 中 override fileSharerProvider');
});

/// 导出临时文件目录（测试注入临时目录，生产为系统临时目录）。
final exportTempDirProvider = Provider<Future<Directory> Function()>(
  (ref) => getTemporaryDirectory,
);

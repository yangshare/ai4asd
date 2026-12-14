import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';

import 'package:ai4asd/core/record/file_sharer.dart';

void main() {
  test('unavailable 分享结果视为失败', () {
    expect(
      () => ensureShareSucceeded(ShareResult.unavailable),
      throwsA(isA<ShareUnavailableException>()),
    );
  });

  test('dismissed 与 success 不算失败（用户取消是正常操作）', () {
    expect(
      () => ensureShareSucceeded(
        const ShareResult('', ShareResultStatus.dismissed),
      ),
      returnsNormally,
    );
    expect(
      () => ensureShareSucceeded(
        const ShareResult('com.app', ShareResultStatus.success),
      ),
      returnsNormally,
    );
  });
}

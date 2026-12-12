import 'dart:convert';
import 'dart:io';

/// 8 个基础词的 ARASAAC 图卡抓取（一次性工具，可复用于二期批量）。
///
/// 用法（项目根目录）：dart run tools/fetch_word_cards.dart
/// 输出：`assets/content/cards/<wordId>.png`
///
/// 口径：搜索 API 取第一条结果；中文检索不对时，改 terms 里的检索词重跑，
/// 并人工抽查每张图。ARASAAC 署名见 assets/content/cards/ATTRIBUTION.md。
///
/// 例外：[pinnedPictograms] 里固定的两个词，中文检索首条结果不可用
/// （见各条注释），改按人工抽查确认的 pictogram id 下载。
const Map<String, String> terms = {
  'food_binggan': '饼干',
  'food_suannai': '酸奶',
  'food_miantiao': '面条',
  'food_mifan': '米饭',
  'fruit_pingguo': '苹果',
  'fruit_xiangjiao': '香蕉',
  // 「橘子」在 ARASAAC 中文关键词库里无结果，改用同义的「柑橘」。
  'fruit_juzi': '柑橘',
  'fruit_putao': '葡萄',
};

/// 中文检索首条结果不可用时的固定条目（均已人工抽查确认）。
const Map<String, int> pinnedPictograms = {
  // 中文「米饭」首条 id 2259 是「番茄酱米饭」（图上覆盖番茄酱）；
  // 白米饭 id 39387 没有 zh 关键词，无法通过中文检索命中，只能按 id 固定。
  'food_mifan': 39387,
  // 中文「面条」首条 id 8584 是「汤面 + 干面条 + 箭头」示意图；
  // id 25486 是干净的盘中面条，更适合词卡。
  'food_miantiao': 25486,
};

Future<void> main() async {
  final client = HttpClient();
  final outDir = Directory('assets/content/cards')..createSync(recursive: true);
  try {
    for (final entry in terms.entries) {
      final id =
          pinnedPictograms[entry.key] ?? await _search(client, entry.value);
      if (id == null) {
        stderr.writeln('未找到「${entry.value}」（${entry.key}），跳过');
        continue;
      }
      final bytes = await _download(client, id);
      final file = File(
        '${outDir.path}${Platform.pathSeparator}${entry.key}.png',
      );
      await file.writeAsBytes(bytes);
      stdout.writeln('已下载 ${file.path} ←「${entry.value}」pictogram $id');
    }
  } finally {
    client.close(force: true);
  }
}

Future<int?> _search(HttpClient client, String term) async {
  final uri = Uri.parse(
    'https://api.arasaac.org/v1/pictograms/zh/search/${Uri.encodeComponent(term)}',
  );
  final request = await client.getUrl(uri);
  request.headers.set(HttpHeaders.userAgentHeader, 'ai4asd-asset-fetcher/1.0');
  final response = await request.close();
  final body = await response.transform(utf8.decoder).join();
  if (response.statusCode != 200) {
    stderr.writeln('搜索失败 ${response.statusCode}：$term');
    return null;
  }
  final decoded = jsonDecode(body);
  if (decoded is! List || decoded.isEmpty) return null;
  final first = decoded.first;
  if (first is! Map) return null;
  final rawId = first['_id'];
  return rawId is num ? rawId.toInt() : int.tryParse('$rawId');
}

Future<List<int>> _download(HttpClient client, int id) async {
  final uri = Uri.parse(
    'https://static.arasaac.org/pictograms/$id/${id}_500.png',
  );
  final request = await client.getUrl(uri);
  request.headers.set(HttpHeaders.userAgentHeader, 'ai4asd-asset-fetcher/1.0');
  final response = await request.close();
  if (response.statusCode != 200) {
    throw HttpException('图片下载失败：$uri（${response.statusCode}）');
  }
  return response.fold<List<int>>(<int>[], (acc, chunk) => acc..addAll(chunk));
}

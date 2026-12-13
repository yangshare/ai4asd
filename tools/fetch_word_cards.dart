import 'dart:convert';
import 'dart:io';

/// 全词库 ARASAAC 图卡抓取（规格 §4.3）。
///
/// 用法（项目根目录）：
///   dart run tools/fetch_word_cards.dart
///   dart run tools/fetch_word_cards.dart --only food_binggan
/// 输出：`assets/content/cards/<wordId>.png`
///
/// 口径：
/// - 从 assets/content/words/ 的索引与类别文件读取全部词，按词名检索；
/// - 默认跳过已存在文件（幂等）；--only 只处理一个词；
/// - 中文检索不理想时改 [terms] 覆盖表，删掉对应 png 后重跑；
/// - 首条结果仍不可用时，到 arasaac.org 找到合适 pictogram，把 id 写进
///   [pinnedPictograms] 后重跑；
/// - 抓完逐张人工核对（图与词义一致），不符的按上面两条修正。
/// - 无对应图的词按规格 §4.3 直接换词：原「粥」在 ARASAAC 中英文及多语言
///   检索均无对应图（仅米饭类菜肴），已换成有精确图的「汤」（food_tang）。
/// ARASAAC 署名见 assets/content/cards/ATTRIBUTION.md。
const Map<String, String> terms = {
  // 「橘子」在 ARASAAC 中文关键词库里无结果，改用同义的「柑橘」。
  'fruit_juzi': '柑橘',
  // 以下词的中文检索无结果（404）或首条结果不可用，改用同义/上位词检索，
  // 图均已逐张人工核对（见提交说明）。
  'fruit_tao': '桃',
  'fruit_li': '梨子',
  'daily_xiangzao': '肥皂',
  'animal_niu': '奶牛',
  'animal_yazi': '鸭',
  'body_zuiba': '嘴',
  'action_bao': '拥抱',
  'daily_qiu': '球 皮球',
};

/// 中文检索首条结果不可用时的固定条目（均已人工抽查确认）。
const Map<String, int> pinnedPictograms = {
  // 中文「米饭」首条 id 2259 是「番茄酱米饭」；白米饭 id 39387 无 zh 关键词。
  'food_mifan': 39387,
  // 中文「面条」首条 id 8584 是示意图；id 25486 是干净的盘中面条。
  'food_miantiao': 25486,
  // 「肥皂」首条 id 8094 是洗手液瓶；id 2964 是皂块（对应「香皂」）。
  'daily_xiangzao': 2964,
  // 「鸭」首条 id 28479 是绿头野鸭；id 2563 是更简洁的小黄鸭。
  'animal_yazi': 2563,
  // zh「鸟」首条 id 6923 是「鸟+公鸡+老鹰」三鸟拼图（公鸡易混）；
  // id 2490 是单只干净的鸟，更适合词卡。
  'animal_niao': 2490,
};

/// 词库之外需要抓取的卡（两步指令的收件人卡）。
const Map<String, String> extraCards = {'person_mom': '妈妈'};

Future<void> main(List<String> args) async {
  final only = _argValue(args, '--only');
  final words = <String, String>{..._loadWords(), ...extraCards};
  final client = HttpClient();
  final outDir = Directory('assets/content/cards')..createSync(recursive: true);
  var failures = 0;
  try {
    for (final entry in words.entries) {
      if (only != null && only != entry.key) continue;
      final file = File(
        '${outDir.path}${Platform.pathSeparator}${entry.key}.png',
      );
      if (file.existsSync()) continue;
      final term = terms[entry.key] ?? entry.value;
      try {
        final id = pinnedPictograms[entry.key] ?? await _search(client, term);
        if (id == null) {
          stderr.writeln('未找到「$term」（${entry.key}），跳过');
          failures++;
          continue;
        }
        final bytes = await _download(client, id);
        await file.writeAsBytes(bytes);
        stdout.writeln('已下载 ${file.path} ←「$term」pictogram $id');
      } catch (e) {
        stderr.writeln('失败 ${entry.key}：$e');
        failures++;
      }
    }
  } finally {
    client.close(force: true);
  }
  if (failures > 0) {
    stderr.writeln('共 $failures 个失败，修正 terms / pinnedPictograms 后重跑。');
    exitCode = 1;
  }
}

/// 读取 assets/content/words/ 的索引与全部类别文件，返回 wordId → 词名。
Map<String, String> _loadWords() {
  final wordsDir = Directory('assets/content/words');
  final index = jsonDecode(
    File('${wordsDir.path}${Platform.pathSeparator}index.json')
        .readAsStringSync(),
  ) as Map<String, dynamic>;
  final ids = (index['categoryIds'] as List<dynamic>? ?? const [])
      .map((e) => e.toString())
      .toList();
  final result = <String, String>{};
  for (final id in ids) {
    final raw = jsonDecode(
      File('${wordsDir.path}${Platform.pathSeparator}$id.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>;
    for (final w in (raw['words'] as List<dynamic>? ?? const [])) {
      if (w is! Map) continue;
      final wordId = w['wordId']?.toString() ?? '';
      final name = w['name']?.toString() ?? '';
      if (wordId.isNotEmpty && name.isNotEmpty) result[wordId] = name;
    }
  }
  return result;
}

String? _argValue(List<String> args, String name) {
  final i = args.indexOf(name);
  if (i < 0 || i + 1 >= args.length) return null;
  return args[i + 1];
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

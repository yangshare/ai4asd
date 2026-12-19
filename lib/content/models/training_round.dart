import 'answer_type.dart';
import 'card_info.dart';

/// 数字对（数字题 questionNumberPairs：num1/num2 + 音）。
class NumPair {
  const NumPair({this.num1, this.num2, this.label = '', this.extra = const {}});

  final int? num1;
  final int? num2;
  final String label;
  final Map<String, dynamic> extra;

  factory NumPair.fromJson(Map<String, dynamic> json) {
    final rest = Map<String, dynamic>.from(json);
    int? takeInt(String key) {
      final v = rest.remove(key);
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v);
      return null;
    }

    return NumPair(
      num1: takeInt('num1'),
      num2: takeInt('num2'),
      label: (rest.remove('label') ?? rest.remove('name'))?.toString() ?? '',
      extra: rest,
    );
  }
}

/// 遮罩区信息（找不同/什么不见了：questionMaskInfo，每块带 isAnswer/answer）。
/// 本期只建模，遮罩题模板留待后续注册。
class MaskInfo {
  const MaskInfo(
      {this.label = '', this.isCorrect = false, this.extra = const {}});

  final String label;
  final bool isCorrect;
  final Map<String, dynamic> extra;

  factory MaskInfo.fromJson(Map<String, dynamic> json) {
    final rest = Map<String, dynamic>.from(json);
    return MaskInfo(
      label: (rest.remove('label') ?? rest.remove('name'))?.toString() ?? '',
      isCorrect: _truthy(rest.remove('isCorrect')) ||
          _truthy(rest.remove('isAnswer')) ||
          _truthy(rest.remove('answer')),
      extra: rest,
    );
  }
}

bool _truthy(Object? v) =>
    (v is bool && v) ||
    (v is num && v != 0) ||
    (v is String && (v == 'true' || v == '1'));

/// 一个训练回合 —— 与原版 getroundres 单回合对象同构（字段级还原自情报 05 §3.2）。
///
/// 解析策略（内容层可演进性的支点）：
/// - 所有字段宽松解析，缺字段给默认值；
/// - 已建模字段从原始 map 中摘除，**剩余未知字段整体保留在 [extra]**，
///   抓包定稿 getroundres 顶层结构后新字段零丢失；
/// - [templateKey] 决定 UI 走哪个题型模板（mock 与服务端都可下发），
///   [answerType] 只决定判定方式，两者解耦。
class TrainingRound {
  const TrainingRound({
    this.templateKey = 'tapSelect',
    this.contentKey = '',
    this.questionString = '',
    this.questionAudios = const [],
    this.questionCards = const [],
    this.promptCards = const [],
    this.destCards = const [],
    this.answerString,
    this.answerType = AnswerType.stringEqual,
    this.answerNumber,
    this.numberPairs = const [],
    this.maskInfos = const [],
    this.num1,
    this.num2,
    this.answerYAudio,
    this.answerNAudio,
    this.describeAudio,
    this.categoryAudio,
    this.extra = const {},
  });

  /// 题型模板键：'tapSelect' | 'listenTap' | 'dragDrop' | 后续扩展。
  final String templateKey;

  /// 内容键（教学模式按内容出题的过滤键；mock 用词表单词，服务端可下发内容 id）。
  final String contentKey;

  /// 题干文本（questionString）。
  final String questionString;

  /// 题干语音，可多段拼接（questionAudio(s) → combineAudios/playAudioQueue）。
  final List<String> questionAudios;

  /// 候选卡/拖拽卡池（questionCardInfo(s) / dragCard(s)）。
  final List<CardInfo> questionCards;

  /// 提示卡（promptCards / promptCard，单对象或列表）。
  final List<CardInfo> promptCards;

  /// 目标区卡（destCard(s)/destCardInfos，拖拽配对类专用）。
  final List<CardInfo> destCards;

  /// 正确答案串（answerString，等值/包含判定）。
  final String? answerString;

  /// 判定类型（answerType，取值未还原 → 自定四值枚举，宽松回退）。
  final AnswerType answerType;

  /// 数字答案（answerNumber）。
  final int? answerNumber;

  /// 数字对（questionNumberPairs）。
  final List<NumPair> numberPairs;

  /// 遮罩区（questionMaskInfo，找不同/什么不见了类）。
  final List<MaskInfo> maskInfos;

  /// 数字题数值（num1/num2）。
  final int? num1;
  final int? num2;

  /// 答对/答错音效（answerYAudio/answerNAudio，另有 correctAudio 双套并存）。
  final String? answerYAudio;
  final String? answerNAudio;

  /// 描述语音/分类语音（听觉题 describeAudio/categoryAudio）。
  final String? describeAudio;
  final String? categoryAudio;

  /// 未知字段保留（顶层与未建模字段的原始值）。
  final Map<String, dynamic> extra;

  factory TrainingRound.fromJson(Map<String, dynamic> json) {
    final rest = Map<String, dynamic>.from(json);

    String? takeStr(String key) {
      final v = rest.remove(key);
      if (v == null) return null;
      final s = v.toString();
      return s.isEmpty ? null : s;
    }

    int? takeInt(String key) {
      final v = rest.remove(key);
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v);
      return null;
    }

    List<Map<String, dynamic>> rawList(Object? v, {Object? fallback}) {
      final list = (v ?? fallback) as List<dynamic>?;
      return list
              ?.whereType<Map<String, dynamic>>()
              .toList() ??
          const [];
    }

    List<CardInfo> cards(Object? v) =>
        rawList(v).map(CardInfo.fromJson).toList();

    // answerCardInfo 若为对象且无候选卡，则转成单元素候选卡（保留 isCorrect 语义）。
    var questionCards = cards(rest.remove('questionCards') ??
        rest.remove('questionCardInfos') ??
        rest.remove('questionCardInfo'));
    final answerCardRaw =
        rest.remove('answerCardInfo') ?? rest.remove('answerCard');
    if (answerCardRaw is Map<String, dynamic> && questionCards.isEmpty) {
      questionCards = [CardInfo.fromJson(answerCardRaw)];
    }

    final promptRaw = rest.remove('promptCards') ?? rest.remove('promptCard');
    final promptCards = promptRaw is Map<String, dynamic>
        ? [CardInfo.fromJson(promptRaw)]
        : cards(promptRaw);

    final maskRaw = rest.remove('questionMaskInfos') ??
        rest.remove('questionMaskInfo');
    final maskList = maskRaw is List
        ? rawList(maskRaw)
        : (maskRaw is Map<String, dynamic> ? [maskRaw] : const <Map<String, dynamic>>[]);

    return TrainingRound(
      templateKey:
          takeStr('templateKey') ?? takeStr('template') ?? 'tapSelect',
      contentKey: takeStr('contentKey') ??
          takeStr('content') ??
          takeStr('answerString') ??
          '',
      questionString: (rest.remove('questionString') ?? '').toString(),
      questionAudios: _audioList(rest.remove('questionAudios') ??
          rest.remove('questionAudio')),
      questionCards: questionCards,
      promptCards: promptCards,
      destCards: cards(rest.remove('destCards') ??
          rest.remove('destCardInfos') ??
          rest.remove('destCardInfo')),
      answerString: takeStr('answerString'),
      answerType: AnswerType.tryParse(
          rest.remove('answerType') ?? rest.remove('answerJudgement')),
      answerNumber: takeInt('answerNumber'),
      numberPairs:
          rawList(rest.remove('questionNumberPairs')).map(NumPair.fromJson).toList(),
      maskInfos: maskList.map(MaskInfo.fromJson).toList(),
      num1: takeInt('num1'),
      num2: takeInt('num2'),
      answerYAudio: takeStr('answerYAudio') ?? takeStr('correctAudio'),
      answerNAudio: takeStr('answerNAudio') ?? takeStr('incorrectAudio'),
      describeAudio: takeStr('describeAudio'),
      categoryAudio: takeStr('categoryAudio'),
      extra: rest,
    );
  }

  static List<String> _audioList(Object? v) {
    if (v == null) return const [];
    if (v is String) return v.isEmpty ? const [] : [v];
    if (v is List) return v.map((e) => e.toString()).toList();
    return [v.toString()];
  }

  /// 候选卡采样/洗牌用复制（其余字段原样保留）。
  TrainingRound copyWith({List<CardInfo>? questionCards}) => TrainingRound(
        templateKey: templateKey,
        contentKey: contentKey,
        questionString: questionString,
        questionAudios: questionAudios,
        questionCards: questionCards ?? this.questionCards,
        promptCards: promptCards,
        destCards: destCards,
        answerString: answerString,
        answerType: answerType,
        answerNumber: answerNumber,
        numberPairs: numberPairs,
        maskInfos: maskInfos,
        num1: num1,
        num2: num2,
        answerYAudio: answerYAudio,
        answerNAudio: answerNAudio,
        describeAudio: describeAudio,
        categoryAudio: categoryAudio,
        extra: extra,
      );
}

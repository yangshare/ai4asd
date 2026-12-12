/// 判定类型枚举。
///
/// 原版 answerType 的枚举取值未还原（仅有字段名证据 t2:1258），
/// 这里按情报文档还原的三种判定方式 + 遮罩区域自定四值；
/// 解析未知值时回退 [stringEqual] 并保留原始字符串于 round.extra。
enum AnswerType {
  /// 字符串等值/包含比对（选择、配对类，answerString）。
  stringEqual,

  /// 数值比对（数字题，answerNumber / questionNumberPairs）。
  number,

  /// 序列/顺序比对（排序题，作答序列逐位比对）。
  sequence,

  /// 区域判定（拖拽落点命中目标区 / 遮罩块命中）。
  region;

  /// 宽松解析：未知字符串回退 stringEqual。
  static AnswerType tryParse(Object? value) {
    switch (value?.toString()) {
      case 'stringEqual':
        return stringEqual;
      case 'number':
        return number;
      case 'sequence':
        return sequence;
      case 'region':
        return region;
      default:
        return stringEqual;
    }
  }

  String get serializedName => switch (this) {
        stringEqual => 'stringEqual',
        number => 'number',
        sequence => 'sequence',
        region => 'region',
      };
}

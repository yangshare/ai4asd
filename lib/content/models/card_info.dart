import 'package:flutter/foundation.dart';

/// 卡片数据四元组（原版 cardInfo：getCardUrl / cardAudio / nameLabel / isCorrect）。
///
/// 「图 + 音 + 文 + 对错」是所有玩法共用的最小卡片单元。
/// 解析策略：宽松 —— 缺字段给默认值，未知字段原样保留在 [extra]，
/// 保证将来 getroundres 结构定稿后新增字段不丢数据。
@immutable
class CardInfo {
  const CardInfo({
    this.url,
    this.audio,
    this.label = '',
    this.isCorrect = false,
    this.extra = const {},
  });

  /// 卡面图片地址（null → UI 层用占位色块渲染）。
  final String? url;

  /// 卡片配音地址（null → AudioService 静默降级）。
  final String? audio;

  /// 卡面文字（nameLabel）。
  final String label;

  /// 答案标记（选项侧另有 isAnswer/answer 同义字段，解析时合并到这里）。
  final bool isCorrect;

  /// 未知/未建模字段的原始值（如 gluePosition、isChecked 等玩法扩展）。
  final Map<String, dynamic> extra;

  factory CardInfo.fromJson(Map<String, dynamic> json) {
    final rest = Map<String, dynamic>.from(json);
    String? take(String key) => rest.remove(key)?.toString();

    bool takeBool(String key, [bool fallback = false]) {
      final v = rest.remove(key);
      if (v is bool) return v;
      if (v is num) return v != 0;
      if (v is String) return v == 'true' || v == '1';
      return fallback;
    }

    final card = CardInfo(
      url: (take('url') ?? take('getCardUrl') ?? take('cardUrl'))
          ?.trimOrNull(),
      audio: (take('audio') ?? take('cardAudio'))?.trimOrNull(),
      label: (take('label') ?? take('nameLabel') ?? take('name')) ?? '',
      // isCorrect / isAnswer / answer / isCardAnswer 同义字段合并。
      isCorrect: takeBool('isCorrect') ||
          takeBool('isAnswer') ||
          takeBool('answer') ||
          takeBool('isCardAnswer'),
      extra: rest,
    );
    return card;
  }

  Map<String, dynamic> toJson() => {
        if (url != null) 'url': url,
        if (audio != null) 'audio': audio,
        'label': label,
        'isCorrect': isCorrect,
        ...extra,
      };

  @override
  String toString() => 'CardInfo($label, isCorrect=$isCorrect)';
}

extension on String {
  String? trimOrNull() => trim().isEmpty ? null : trim();
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 当前时间（测试可 override 固定时间，避免跨天/时钟抖动）。
final nowProvider = Provider<DateTime Function()>((ref) => DateTime.now);

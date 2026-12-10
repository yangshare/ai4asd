import 'package:dio/dio.dart';

/// dio 单例工厂 + 统一错误文案映射。
///
/// 对应原版 HttpMgr（POST + application/json + 独立超时）。
/// 断线统一话术取自情报 02 §1 原文（个人版无客服，保留话术格式）。
class DioFactory {
  DioFactory._();

  static Dio create({
    required String baseUrl,
    Duration connectTimeout = const Duration(seconds: 10),
    Duration receiveTimeout = const Duration(seconds: 15),
    bool logRequests = false,
  }) {
    final dio = Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: connectTimeout,
      receiveTimeout: receiveTimeout,
      contentType: 'application/json',
    ));
    if (logRequests) {
      dio.interceptors.add(LogInterceptor(requestBody: true, responseBody: true));
    }
    return dio;
  }
}

/// 网络错误 → 中文话术（原版统一断线文案）。
String mapNetworkError(Object error) {
  if (error is DioException) {
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        '网络超时，请检查网络或稍后再试！',
      DioExceptionType.connectionError => '网络被中断，请检查网络！',
      _ => '网络错误，请稍后再试！',
    };
  }
  return '获取数据失败，请稍后再试！';
}

import 'dart:async';

import 'package:dio/dio.dart';

/// Dio [Interceptor] untuk melakukan retry otomatis pada kegagalan jaringan
/// sementara untuk request yang aman diulang (idempotent).
class RetryInterceptor extends Interceptor {
  RetryInterceptor({
    required this.dio,
    this.maxRetries = 2,
    this.retryDelays = const [
      Duration(milliseconds: 600),
      Duration(milliseconds: 1200),
    ],
  });

  final Dio dio;
  final int maxRetries;
  final List<Duration> retryDelays;

  static const String _retryCountKey = '_retryCount';

  bool _shouldRetry(DioException err) {
    if (err.type == DioExceptionType.cancel || CancelToken.isCancel(err)) {
      return false;
    }

    final options = err.requestOptions;
    final isIdempotent = options.method.toUpperCase() == 'GET' ||
        options.extra['idempotent'] == true;
    if (!isIdempotent) return false;

    final retryCount = (options.extra[_retryCountKey] as int?) ?? 0;
    if (retryCount >= maxRetries) return false;

    final statusCode = err.response?.statusCode;
    if (statusCode != null && statusCode >= 400 && statusCode < 500) {
      return false;
    }

    return err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.sendTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.connectionError ||
        (statusCode != null && statusCode >= 500);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (!_shouldRetry(err)) {
      return handler.next(err);
    }

    final options = err.requestOptions;
    final retryCount = (options.extra[_retryCountKey] as int?) ?? 0;
    final delayIndex =
        retryCount < retryDelays.length ? retryCount : retryDelays.length - 1;
    final delay =
        retryDelays.isEmpty ? Duration.zero : retryDelays[delayIndex];

    options.extra[_retryCountKey] = retryCount + 1;

    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }

    if (options.cancelToken?.isCancelled ?? false) {
      return handler.next(err);
    }

    try {
      final response = await dio.fetch<dynamic>(options);
      return handler.resolve(response);
    } on DioException catch (retryError) {
      return handler.next(retryError);
    }
  }
}

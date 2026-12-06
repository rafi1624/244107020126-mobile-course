import 'package:dio/dio.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/repositories/token_repository.dart';
import 'retry_interceptor.dart';

Dio buildApiClient(TokenRepository tokenRepo, AuthRepository authRepo) {
  final dio = Dio(
    BaseOptions(
      baseUrl: authRepo.baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Accept-Encoding': 'gzip, deflate',
        'X-Android-Package': 'com.example.authentication_security_fcm',
        'X-Android-Cert': '8A426CC9E88D175E1018BD98096A080BAEE839EE',
      },
    ),
  );

  dio.interceptors.add(RetryInterceptor(dio: dio));

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        final access = await tokenRepo.readAccess();
        if (access != null && access.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $access';
        }
        handler.next(options);
      },
      onError: (e, handler) async {
        if (e.response?.statusCode == 401) {
          final refresh = await tokenRepo.readRefresh();
          if (refresh == null || refresh.isEmpty) {
            await tokenRepo.clear();
            return handler.next(e);
          }

          try {
            final renewed = await authRepo.refresh(refresh);
            await tokenRepo.save(access: renewed, refresh: refresh);

            final retryOptions = e.requestOptions;
            retryOptions.headers['Authorization'] = 'Bearer $renewed';

            final retry = await dio.fetch(retryOptions);
            return handler.resolve(retry);
          } catch (_) {
            await tokenRepo.clear(); // refresh ikut mati -> paksa login ulang
          }
        }
        handler.next(e);
      },
    ),
  );

  return dio;
}

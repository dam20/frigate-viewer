import 'package:dio/dio.dart';
import '../config/app_config.dart';
import 'auth_headers.dart';

/// Inyecta credenciales (Basic Auth o header personalizado/token, según
/// config) en cada request, y maneja reintento ante 401/403 (típicos de un
/// reverse proxy mal configurado o credenciales vencidas).
class AuthInterceptor extends Interceptor {
  final ConnectionConfig Function() getConfig;
  final Future<void> Function()? onAuthFailure;

  AuthInterceptor({required this.getConfig, this.onAuthFailure});

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final config = getConfig();
    options.headers.addAll(buildAuthHeaders(config));

    // Timeouts generosos pero acotados: un reverse proxy agrega una capa
    // extra de latencia (sobre todo en el primer handshake TLS).
    options.connectTimeout ??= const Duration(seconds: 6);
    options.receiveTimeout ??= const Duration(seconds: 10);
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final status = err.response?.statusCode;
    if ((status == 401 || status == 403) && onAuthFailure != null) {
      await onAuthFailure!();
    }
    handler.next(err);
  }
}

/// Reintenta automáticamente errores transitorios de red (típico de un
/// handshake TLS lento al reverse proxy, o un cambio de LAN a WAN a mitad
/// de request).
class RetryInterceptor extends Interceptor {
  final Dio dio;
  final int maxRetries;
  RetryInterceptor({required this.dio, this.maxRetries = 2});

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final isTransient = err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.connectionError;

    final attempt = (err.requestOptions.extra['retry_attempt'] as int?) ?? 0;

    if (isTransient && attempt < maxRetries) {
      final delay = Duration(milliseconds: 400 * (attempt + 1));
      await Future.delayed(delay);
      final opts = err.requestOptions;
      opts.extra['retry_attempt'] = attempt + 1;
      try {
        final response = await dio.fetch(opts);
        return handler.resolve(response);
      } catch (_) {
        return handler.next(err);
      }
    }
    handler.next(err);
  }
}

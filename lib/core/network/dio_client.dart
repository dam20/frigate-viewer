import 'package:dio/dio.dart';
import '../config/app_config.dart';
import 'auth_interceptor.dart';
import 'host_resolver.dart';

/// Punto único de construcción de Dio. Recibe un [HostResolver] ya
/// instanciado (compartido con el servicio de go2rtc vía Riverpod) para que
/// REST y WebRTC siempre estén de acuerdo en si estamos en LAN o WAN —
/// tener dos resoluciones independientes es la forma más fácil de terminar
/// con la grilla en WAN y los clips en LAN (o viceversa) tras un cambio de red.
class DioClient {
  final Dio dio;

  DioClient._(this.dio);

  factory DioClient({
    required HostResolver hostResolver,
    required ConnectionConfig Function() getConfig,
    Future<void> Function()? onAuthFailure,
  }) {
    final dio = Dio(BaseOptions(
      // baseUrl se resuelve por request vía _BaseUrlInterceptor, no es fija.
      headers: {'Accept': 'application/json'},
    ));

    dio.interceptors.addAll([
      _BaseUrlInterceptor(hostResolver: hostResolver),
      AuthInterceptor(getConfig: getConfig, onAuthFailure: onAuthFailure),
      RetryInterceptor(dio: dio),
      if (_kDebugLogging) LogInterceptor(responseBody: false, requestBody: false),
    ]);

    return DioClient._(dio);
  }
}

const bool _kDebugLogging = bool.fromEnvironment('dart.vm.product') == false;

/// Antepone el host correcto (LAN o WAN) a cada request, delegando toda la
/// decisión al HostResolver compartido (que ya cachea internamente).
class _BaseUrlInterceptor extends Interceptor {
  final HostResolver hostResolver;
  _BaseUrlInterceptor({required this.hostResolver});

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    final resolved = await hostResolver.resolve();
    options.baseUrl = resolved.httpBaseUrl;
    handler.next(options);
  }
}

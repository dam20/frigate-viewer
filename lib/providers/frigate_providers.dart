import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/config/app_config.dart';
import '../core/network/auth_headers.dart';
import '../core/network/dio_client.dart';
import '../core/network/host_resolver.dart';
import '../core/storage/secure_storage_service.dart';
import '../data/models/camera.dart';
import '../data/services/frigate_api_service.dart';
import '../data/services/go2rtc_api_service.dart';

/// Config de conexión. IMPORTANTE: este provider se overridea en main.dart
/// con la config ya leída de SecureStorage *antes* de correr runApp() —
/// si se deja sin override, arranca en ConnectionConfig.empty y dispara una
/// carga asíncrona en el constructor, lo que genera una carrera: el primer
/// fetch de cámaras (FutureProvider, dispara apenas se construye el árbol)
/// puede ganarle a la lectura del Keystore de Android y quedarse con
/// localBaseUrl vacío — exactamente el bug de "no mantiene guardada la IP".
final connectionConfigProvider =
    StateNotifierProvider<ConnectionConfigNotifier, ConnectionConfig>((ref) {
  return ConnectionConfigNotifier(ConnectionConfig.empty);
});

class ConnectionConfigNotifier extends StateNotifier<ConnectionConfig> {
  ConnectionConfigNotifier(super.initial);

  Future<void> update(ConnectionConfig config) async {
    state = config;
    await SecureStorageService.instance.saveConnectionConfig(config);
  }
}

/// Lee la config persistida. Se llama una sola vez, en main(), antes de
/// runApp() — así connectionConfigProvider arranca con el valor correcto
/// desde el primer frame, sin ventana de carrera con los demás providers.
Future<ConnectionConfig> loadInitialConnectionConfig() {
  return SecureStorageService.instance.readConnectionConfig();
}

/// Un único HostResolver para toda la app: es la fuente de verdad de si
/// estamos hablando por LAN o por WAN, compartida entre Dio (REST) y
/// go2rtc (WebRTC) para que nunca queden desincronizados.
final hostResolverProvider = Provider<HostResolver>((ref) {
  final resolver = HostResolver(getConfig: () => ref.read(connectionConfigProvider));
  ref.onDispose(resolver.dispose);
  return resolver;
});

/// Estado de conexión en vivo (LAN/WAN + URLs resueltas), para que la UI
/// (el indicador en la AppBar) y los servicios de datos compartan la misma
/// fuente. Arranca resolviendo apenas se crea.
final connectionStatusProvider = StreamProvider<ResolvedEndpoint>((ref) async* {
  final resolver = ref.watch(hostResolverProvider);
  yield await resolver.resolve();
  yield* resolver.onResolved;
});

/// Headers de autenticación (Basic o token custom) derivados de la config;
/// se reusan tal cual tanto en Dio como en el WebSocket de go2rtc.
final authHeadersProvider = Provider<Map<String, String>>((ref) {
  final config = ref.watch(connectionConfigProvider);
  return buildAuthHeaders(config);
});

final dioClientProvider = Provider<DioClient>((ref) {
  return DioClient(
    hostResolver: ref.watch(hostResolverProvider),
    getConfig: () => ref.read(connectionConfigProvider),
  );
});

final frigateApiProvider = Provider<FrigateApiService>((ref) {
  return FrigateApiService(ref.watch(dioClientProvider).dio);
});

/// Lista de cámaras, refrescada on-demand (pull-to-refresh en la UI) y
/// cacheada por Riverpod entre navegaciones.
final camerasProvider = FutureProvider<List<Camera>>((ref) async {
  final api = ref.watch(frigateApiProvider);
  return api.fetchCameras();
});

/// Base HTTP (no WS) de go2rtc: mismo host/puerto que el WebSocket de
/// signaling ya resuelto, pero con esquema http(s) en vez de ws(s) — para
/// poder pegarle a /api/streams, que es la API REST normal de go2rtc.
final go2rtcHttpBaseUrlProvider = Provider<String?>((ref) {
  final endpoint = ref.watch(connectionStatusProvider).valueOrNull;
  if (endpoint == null) return null;
  return endpoint.wsBaseUrl
      .replaceFirst('wss://', 'https://')
      .replaceFirst('ws://', 'http://');
});

/// Nombres de stream que go2rtc tiene realmente configurados. Se usa para
/// decidir, cámara por cámara, si existe un "<camera>_sub" de verdad o si
/// hay que usar el stream principal también para la grilla — en vez de
/// adivinar la convención de nombres a partir del config de Frigate (frágil
/// y la causa de que la grilla se quede "conectando" para siempre cuando el
/// sub-stream pedido no existe). Si la consulta falla (red, proxy que no
/// expone /api/streams, etc.) devuelve un set vacío, lo cual hace que todas
/// las cámaras caigan al fallback seguro: usar el stream principal.
final go2rtcStreamNamesProvider = FutureProvider<Set<String>>((ref) async {
  final baseUrl = ref.watch(go2rtcHttpBaseUrlProvider);
  if (baseUrl == null) return <String>{};
  final headers = ref.watch(authHeadersProvider);
  final dio = Dio(BaseOptions(
    baseUrl: baseUrl,
    headers: headers,
    connectTimeout: const Duration(seconds: 4),
    receiveTimeout: const Duration(seconds: 4),
  ));
  try {
    return await Go2rtcApiService(dio).listStreamNames();
  } catch (_) {
    return <String>{};
  }
});

/// Resuelve el nombre REAL del stream principal en go2rtc para una cámara
/// de Frigate. No siempre coincide 1:1 con el nombre de la cámara: algunos
/// setups (ej. integración HomeKit, como go2rtc_homekit.yml) nombran los
/// streams con sufijos propios (`fondo_1`, `cocina_1`, etc.), y pedirle a
/// go2rtc un nombre que no existe hace que nunca conteste el offer — la app
/// se queda "conectando" o directamente en rojo sin ninguna pista de por
/// qué. Orden de intento: coincidencia exacta -> "<cámara>_1" (convención
/// vista en HomeKit) -> cualquier stream que empiece con "<cámara>_" o
/// "<cámara>" -> si nada matchea, se devuelve el nombre tal cual (va a
/// fallar, pero no hay mejor alternativa sin más info).
String resolveMainStreamName(String cameraName, Set<String> availableStreams) {
  if (availableStreams.contains(cameraName)) return cameraName;

  final homekitStyle = '${cameraName}_1';
  if (availableStreams.contains(homekitStyle)) return homekitStyle;

  final prefixMatch = availableStreams.where(
    (s) => s == cameraName || s.startsWith('${cameraName}_'),
  );
  if (prefixMatch.isNotEmpty) {
    final sorted = prefixMatch.toList()..sort();
    return sorted.first;
  }

  return cameraName;
}

/// Dado el nombre de una cámara, devuelve el nombre de stream de go2rtc a
/// pedir para la GRILLA: sub-stream del stream principal ya resuelto, si
/// existe, si no el principal mismo.
String gridStreamNameFor(String cameraName, Set<String> availableStreams) {
  final main = resolveMainStreamName(cameraName, availableStreams);
  final subName = '${main}_sub';
  return availableStreams.contains(subName) ? subName : main;
}

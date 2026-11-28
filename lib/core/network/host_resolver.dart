import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../config/app_config.dart';

enum ConnectionMode { lan, wan }

/// Resultado de resolver a qué endpoint hablarle en este momento: incluye
/// tanto la URL HTTP base (para Dio) como la URL WS base ya armada para
/// go2rtc, para que nadie más tenga que repetir la lógica de ws/wss y
/// puertos.
class ResolvedEndpoint {
  final ConnectionMode mode;
  final String httpBaseUrl;
  final String wsBaseUrl;
  final String wsPath;

  const ResolvedEndpoint({
    required this.mode,
    required this.httpBaseUrl,
    required this.wsBaseUrl,
    required this.wsPath,
  });
}

/// Decide si hablarle al homelab por LAN (IP local, rápido y sin gastar
/// datos) o por WAN a través del reverse proxy HTTPS (dominio propio o
/// DDNS). Sin VPN de por medio: ambos caminos son HTTP(S) directos.
///
/// Se re-evalúa:
///  - al arrancar (primer resolve())
///  - cada vez que connectivity_plus reporta un cambio de red
///  - si el caller fuerza un refresh (ej. tras un error de red)
class HostResolver {
  final ConnectionConfig Function() getConfig;

  HostResolver({required this.getConfig}) {
    _connectivitySub = Connectivity().onConnectivityChanged.listen((_) {
      // Cualquier cambio de red (Wi-Fi <-> datos, o reconexión del mismo
      // Wi-Fi) invalida el cache: la próxima request vuelve a decidir
      // LAN vs WAN desde cero en vez de esperar el TTL.
      _invalidate();
      // Dispara una resolución inmediata para que el indicador de la UI
      // reaccione sin esperar a la próxima request HTTP.
      unawaited(resolve());
    });
  }

  late final StreamSubscription _connectivitySub;

  final _controller = StreamController<ResolvedEndpoint>.broadcast();
  Stream<ResolvedEndpoint> get onResolved => _controller.stream;

  ResolvedEndpoint? _cached;
  DateTime? _cachedAt;
  static const _ttl = Duration(seconds: 5);

  void _invalidate() {
    _cached = null;
    _cachedAt = null;
  }

  /// Resuelve el endpoint activo. Probe agresivo (500-700ms) contra la URL
  /// local; si no responde, o directamente no estamos en Wi-Fi, se usa la
  /// URL remota HTTPS sin más vueltas (no hay túnel que "esperar").
  Future<ResolvedEndpoint> resolve({bool force = false}) async {
    final now = DateTime.now();
    if (!force && _cached != null && now.difference(_cachedAt!) < _ttl) {
      return _cached!;
    }

    final config = getConfig();
    final connectivity = await Connectivity().checkConnectivity();
    final onWifi = connectivity.contains(ConnectivityResult.wifi);

    ResolvedEndpoint resolved;
    if (onWifi && config.localBaseUrl.isNotEmpty && await _probeLocal(config.localBaseUrl)) {
      resolved = _buildLan(config);
    } else {
      resolved = _buildWan(config);
    }

    _cached = resolved;
    _cachedAt = now;
    _controller.add(resolved);
    return resolved;
  }

  Future<bool> _probeLocal(String baseUrl) async {
    try {
      final uri = Uri.parse('$baseUrl/api/version');
      return await _HttpProbe.headOk(uri, timeout: const Duration(milliseconds: 600));
    } catch (_) {
      return false;
    }
  }

  ResolvedEndpoint _buildLan(ConnectionConfig config) {
    final uri = Uri.parse(config.localBaseUrl);
    // En LAN hablamos directo al puerto de go2rtc (sin reverse proxy de
    // por medio), típicamente 1984, por eso sí es explícito acá.
    final wsBase = 'ws://${uri.host}:${config.go2rtcLocalPort}';
    return ResolvedEndpoint(
      mode: ConnectionMode.lan,
      httpBaseUrl: config.localBaseUrl,
      wsBaseUrl: wsBase,
      wsPath: '/api/ws',
    );
  }

  ResolvedEndpoint _buildWan(ConnectionConfig config) {
    final uri = Uri.parse(config.remoteBaseUrl);
    // En WAN NO agregamos puerto: el reverse proxy (Caddy/NPM) ya terminó
    // TLS en el puerto estándar (443 para https, 80 para http) y enruta
    // internamente al go2rtc real. Si remoteBaseUrl trae un puerto
    // explícito (ej. dominio:8443), se respeta tal cual.
    final scheme = uri.scheme == 'https' ? 'wss' : 'ws';
    final hasExplicitPort = uri.hasPort &&
        !((uri.scheme == 'https' && uri.port == 443) || (uri.scheme == 'http' && uri.port == 80));
    final hostPart = hasExplicitPort ? '${uri.host}:${uri.port}' : uri.host;
    final wsBase = '$scheme://$hostPart';
    return ResolvedEndpoint(
      mode: ConnectionMode.wan,
      httpBaseUrl: config.remoteBaseUrl,
      wsBaseUrl: wsBase,
      wsPath: config.go2rtcRemotePath,
    );
  }

  void dispose() {
    _connectivitySub.cancel();
    _controller.close();
  }
}

/// Mini helper HTTP sin Dio, pensado solo para probes ultra rápidos
/// de "¿está vivo este host en LAN?" sin pagar el costo de interceptores.
class _HttpProbe {
  static Future<bool> headOk(Uri uri, {required Duration timeout}) async {
    try {
      final client = HttpClient()..connectionTimeout = timeout;
      final request = await client.openUrl('HEAD', uri).timeout(timeout);
      final response = await request.close().timeout(timeout);
      client.close(force: true);
      return response.statusCode < 500;
    } catch (_) {
      return false;
    }
  }
}

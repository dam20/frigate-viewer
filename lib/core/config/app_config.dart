/// Configuración de conexión al homelab. Se persiste en
/// [SecureStorageService] y se expone vía Riverpod ([connectionConfigProvider]).
///
/// Modelo "sin VPN": la app conmuta entre una URL LAN (IP local del
/// homelab, sin TLS normalmente) y una URL WAN servida por un reverse
/// proxy (Caddy/Nginx Proxy Manager) con HTTPS válido, sea por un dominio
/// propio o un DDNS gratuito (DuckDNS, etc.). No hay restricciones de
/// formato sobre remoteBaseUrl: cualquier https://<lo-que-sea> sirve.
library;

class ConnectionConfig {
  /// Ej: http://192.168.1.50:5000 (Frigate expone su API/UI en :5000 por defecto)
  final String localBaseUrl;

  /// Ej: https://cctv.midominio.com  o  https://miuser.duckdns.org
  /// Cualquier dominio HTTPS detrás del reverse proxy; sin formato especial.
  final String remoteBaseUrl;

  /// Puerto directo de go2rtc SOLO quando se accede por LAN (ej. 1984).
  /// En WAN no se usa: el reverse proxy expone go2rtc bajo el mismo host y
  /// puerto estándar (443) que el resto de Frigate, vía el path configurado
  /// en [go2rtcRemotePath] — no hace falta abrir un puerto extra en el router.
  final int go2rtcLocalPort;

  /// Path del endpoint de signaling de go2rtc detrás del reverse proxy
  /// remoto. Por defecto coincide con el nativo de go2rtc ("/api/ws"), pero
  /// se deja configurable por si el proxy lo remapea bajo otro prefijo
  /// (ej. "/go2rtc/api/ws").
  final String go2rtcRemotePath;

  /// Credenciales de Basic Auth (reverse proxy o Frigate con auth propia).
  final String username;
  final String password;

  /// Alternativa a Basic Auth: un header HTTP personalizado (ej. un token
  /// de API, "X-Api-Key", "Authorization: Bearer ..."), típico cuando el
  /// reverse proxy valida contra ese header en vez de Basic Auth. Si está
  /// seteado, tiene prioridad sobre username/password.
  final String customHeaderName;
  final String customHeaderValue;

  const ConnectionConfig({
    required this.localBaseUrl,
    required this.remoteBaseUrl,
    this.go2rtcLocalPort = 1984,
    this.go2rtcRemotePath = '/api/ws',
    this.username = '',
    this.password = '',
    this.customHeaderName = '',
    this.customHeaderValue = '',
  });

  bool get hasCustomHeaderAuth => customHeaderName.trim().isNotEmpty;
  bool get hasBasicAuth => username.trim().isNotEmpty;

  ConnectionConfig copyWith({
    String? localBaseUrl,
    String? remoteBaseUrl,
    int? go2rtcLocalPort,
    String? go2rtcRemotePath,
    String? username,
    String? password,
    String? customHeaderName,
    String? customHeaderValue,
  }) {
    return ConnectionConfig(
      localBaseUrl: localBaseUrl ?? this.localBaseUrl,
      remoteBaseUrl: remoteBaseUrl ?? this.remoteBaseUrl,
      go2rtcLocalPort: go2rtcLocalPort ?? this.go2rtcLocalPort,
      go2rtcRemotePath: go2rtcRemotePath ?? this.go2rtcRemotePath,
      username: username ?? this.username,
      password: password ?? this.password,
      customHeaderName: customHeaderName ?? this.customHeaderName,
      customHeaderValue: customHeaderValue ?? this.customHeaderValue,
    );
  }

  Map<String, dynamic> toJson() => {
        'localBaseUrl': localBaseUrl,
        'remoteBaseUrl': remoteBaseUrl,
        'go2rtcLocalPort': go2rtcLocalPort,
        'go2rtcRemotePath': go2rtcRemotePath,
        'username': username,
        'password': password,
        'customHeaderName': customHeaderName,
        'customHeaderValue': customHeaderValue,
      };

  factory ConnectionConfig.fromJson(Map<String, dynamic> json) {
    return ConnectionConfig(
      localBaseUrl: json['localBaseUrl'] ?? '',
      remoteBaseUrl: json['remoteBaseUrl'] ?? '',
      go2rtcLocalPort: json['go2rtcLocalPort'] ?? 1984,
      go2rtcRemotePath: json['go2rtcRemotePath'] ?? '/api/ws',
      username: json['username'] ?? '',
      password: json['password'] ?? '',
      customHeaderName: json['customHeaderName'] ?? '',
      customHeaderValue: json['customHeaderValue'] ?? '',
    );
  }

  static const empty = ConnectionConfig(localBaseUrl: '', remoteBaseUrl: '');
}

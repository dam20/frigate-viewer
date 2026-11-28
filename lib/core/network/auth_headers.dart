import 'dart:convert';
import '../config/app_config.dart';

/// Construye los headers de autenticación a partir de la config, para que
/// Dio (REST) y el WebSocket de go2rtc (signaling) usen exactamente la
/// misma lógica y no se desincronicen. Prioridad: header personalizado
/// (token/API key) > Basic Auth > sin auth.
Map<String, String> buildAuthHeaders(ConnectionConfig config) {
  if (config.hasCustomHeaderAuth) {
    return {config.customHeaderName.trim(): config.customHeaderValue};
  }
  if (config.hasBasicAuth) {
    final basic = base64Encode(utf8.encode('${config.username}:${config.password}'));
    return {'Authorization': 'Basic $basic'};
  }
  return const {};
}

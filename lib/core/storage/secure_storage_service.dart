import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../config/app_config.dart';

/// Wrapper fino sobre FlutterSecureStorage. Guarda la configuración de
/// conexión completa (URLs, credenciales/token) — por eso va cifrado y no
/// en SharedPreferences. El modo LAN/WAN activo NO se persiste: se
/// recalcula en cada arranque y ante cada cambio de red (ver HostResolver).
class SecureStorageService {
  SecureStorageService._internal();
  static final SecureStorageService instance = SecureStorageService._internal();

  final _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static const _kConnectionConfig = 'connection_config';

  Future<void> saveConnectionConfig(ConnectionConfig config) async {
    await _storage.write(
      key: _kConnectionConfig,
      value: jsonEncode(config.toJson()),
    );
  }

  Future<ConnectionConfig> readConnectionConfig() async {
    final raw = await _storage.read(key: _kConnectionConfig);
    if (raw == null) return ConnectionConfig.empty;
    return ConnectionConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> clearAll() => _storage.deleteAll();
}

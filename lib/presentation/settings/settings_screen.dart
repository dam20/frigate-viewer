import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config/app_config.dart';
import '../../providers/frigate_providers.dart';

/// Pantalla de Configuración: URL local, URL remota (dominio propio o DDNS
/// detrás de un reverse proxy HTTPS), credenciales (Basic Auth o header/
/// token personalizado) y los parámetros avanzados de go2rtc. Todo se
/// guarda cifrado vía connectionConfigProvider -> FlutterSecureStorage.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _local;
  late final TextEditingController _remote;
  late final TextEditingController _user;
  late final TextEditingController _pass;
  late final TextEditingController _headerName;
  late final TextEditingController _headerValue;
  late final TextEditingController _go2rtcLocalPort;
  late final TextEditingController _go2rtcRemotePath;

  bool _advancedOpen = false;
  bool _useCustomHeader = false;

  @override
  void initState() {
    super.initState();
    final config = ref.read(connectionConfigProvider);
    _local = TextEditingController(text: config.localBaseUrl);
    _remote = TextEditingController(text: config.remoteBaseUrl);
    _user = TextEditingController(text: config.username);
    _pass = TextEditingController(text: config.password);
    _headerName = TextEditingController(text: config.customHeaderName);
    _headerValue = TextEditingController(text: config.customHeaderValue);
    _go2rtcLocalPort = TextEditingController(text: config.go2rtcLocalPort.toString());
    _go2rtcRemotePath = TextEditingController(text: config.go2rtcRemotePath);
    _useCustomHeader = config.hasCustomHeaderAuth;
  }

  @override
  void dispose() {
    for (final c in [
      _local,
      _remote,
      _user,
      _pass,
      _headerName,
      _headerValue,
      _go2rtcLocalPort,
      _go2rtcRemotePath,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final port = int.tryParse(_go2rtcLocalPort.text.trim()) ?? 1984;
    ref.read(connectionConfigProvider.notifier).update(
          ConnectionConfig(
            localBaseUrl: _local.text.trim(),
            remoteBaseUrl: _remote.text.trim(),
            go2rtcLocalPort: port,
            go2rtcRemotePath: _go2rtcRemotePath.text.trim().isEmpty
                ? '/api/ws'
                : _go2rtcRemotePath.text.trim(),
            username: _useCustomHeader ? '' : _user.text.trim(),
            password: _useCustomHeader ? '' : _pass.text,
            customHeaderName: _useCustomHeader ? _headerName.text.trim() : '',
            customHeaderValue: _useCustomHeader ? _headerValue.text : '',
          ),
        );
    // Fuerza una re-resolución inmediata (en vez de esperar el TTL de 5s)
    // para que "Guardar" se sienta instantáneo si el usuario cambió de host.
    ref.read(hostResolverProvider).resolve(force: true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Configuración guardada')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Configuración')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _SectionTitle('Conexión'),
          TextField(
            controller: _local,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'URL local (LAN)',
              hintText: 'http://192.168.1.50:5000',
              helperText: 'Se usa cuando el teléfono está en el Wi-Fi del homelab.',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _remote,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'URL remota (WAN, vía reverse proxy HTTPS)',
              hintText: 'https://cctv.tudominio.com  ó  https://tuusuario.duckdns.org',
              helperText: 'Dominio propio o DDNS gratuito — cualquier formato HTTPS sirve.',
            ),
          ),
          const SizedBox(height: 20),
          const _SectionTitle('Autenticación'),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Usuario / Contraseña')),
              ButtonSegment(value: true, label: Text('Header / Token')),
            ],
            selected: {_useCustomHeader},
            onSelectionChanged: (s) => setState(() => _useCustomHeader = s.first),
          ),
          const SizedBox(height: 12),
          if (!_useCustomHeader) ...[
            TextField(
              controller: _user,
              decoration: const InputDecoration(labelText: 'Usuario (Basic Auth, opcional)'),
            ),
            TextField(
              controller: _pass,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Contraseña'),
            ),
          ] else ...[
            TextField(
              controller: _headerName,
              decoration: const InputDecoration(
                labelText: 'Nombre del header',
                hintText: 'X-Api-Key  ó  Authorization',
              ),
            ),
            TextField(
              controller: _headerValue,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Valor del header',
                hintText: 'Bearer eyJhbGciOi...  ó  tu-api-key',
              ),
            ),
          ],
          const SizedBox(height: 20),
          ExpansionTile(
            title: const Text('Avanzado (go2rtc)'),
            initiallyExpanded: _advancedOpen,
            onExpansionChanged: (v) => setState(() => _advancedOpen = v),
            children: [
              TextField(
                controller: _go2rtcLocalPort,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Puerto de go2rtc en LAN',
                  helperText: 'Puerto directo (sin proxy) al hablar por Wi-Fi local. Default 1984.',
                ),
              ),
              TextField(
                controller: _go2rtcRemotePath,
                decoration: const InputDecoration(
                  labelText: 'Path de go2rtc detrás del reverse proxy',
                  helperText:
                      'Ej. /api/ws (default) o /go2rtc/api/ws si tu proxy lo remapea. '
                      'En WAN no se usa un puerto separado: el proxy ya expone todo por 443.',
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _save, child: const Text('Guardar')),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}

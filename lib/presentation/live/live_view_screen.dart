import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/host_resolver.dart';
import '../../providers/frigate_providers.dart';
import 'widgets/camera_tile.dart';
import 'fullscreen_camera_screen.dart';

class LiveViewScreen extends ConsumerWidget {
  const LiveViewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final camerasAsync = ref.watch(camerasProvider);
    final connectionAsync = ref.watch(connectionStatusProvider);
    final authHeaders = ref.watch(authHeadersProvider);
    // No bloqueamos la UI si todavía no resolvió: mientras tanto se asume
    // "sin sub-streams" (set vacío) y se usa el principal — ver
    // gridStreamNameFor. En cuanto resuelve, los tiles se reconstruyen con
    // el nombre correcto automáticamente (didUpdateWidget en el player).
    final availableStreams = ref.watch(go2rtcStreamNamesProvider).valueOrNull ?? <String>{};

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('En Vivo'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(child: _ConnectionBadge(connectionAsync: connectionAsync)),
          ),
        ],
      ),
      body: camerasAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Text('No se pudo conectar al homelab:\n$err',
              textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
        ),
        data: (cameras) {
          final endpoint = connectionAsync.valueOrNull;
          if (endpoint == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (cameras.isEmpty) {
            return const Center(
              child: Text('No hay cámaras habilitadas', style: TextStyle(color: Colors.white70)),
            );
          }
          // Grilla adaptativa: 1 cámara = full, 2-4 = 2x2, 5-9 = 3x3, etc.
          final columns = cameras.length <= 1
              ? 1
              : cameras.length <= 4
                  ? 2
                  : 3;

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(camerasProvider);
              await ref.read(hostResolverProvider).resolve(force: true);
            },
            child: GridView.builder(
              padding: const EdgeInsets.all(2),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: 2,
                crossAxisSpacing: 2,
                childAspectRatio: 16 / 9,
              ),
              itemCount: cameras.length,
              itemBuilder: (context, index) {
                final camera = cameras[index];
                final mainStream = resolveMainStreamName(camera.name, availableStreams);
                final gridStream = gridStreamNameFor(camera.name, availableStreams);
                return CameraTile(
                  camera: camera,
                  streamName: gridStream,
                  endpoint: endpoint,
                  authHeaders: authHeaders,
                  onOpenFullscreen: () {
                    Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => FullscreenCameraScreen(
                        camera: camera,
                        streamName: mainStream,
                        endpoint: endpoint,
                        authHeaders: authHeaders,
                      ),
                    ));
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// Indicador sutil en la AppBar: LAN (verde, wifi) o WAN remoto (azul, nube).
class _ConnectionBadge extends StatelessWidget {
  final AsyncValue<ResolvedEndpoint> connectionAsync;
  const _ConnectionBadge({required this.connectionAsync});

  @override
  Widget build(BuildContext context) {
    return connectionAsync.when(
      loading: () => const _Badge(icon: Icons.sync, label: '...', color: Colors.grey),
      error: (_, __) => const _Badge(icon: Icons.cloud_off, label: 'Sin conexión', color: Colors.redAccent),
      data: (endpoint) => switch (endpoint.mode) {
        ConnectionMode.lan => const _Badge(icon: Icons.wifi, label: 'LAN', color: Colors.greenAccent),
        ConnectionMode.wan => const _Badge(icon: Icons.cloud, label: 'WAN', color: Colors.lightBlueAccent),
      },
    );
  }
}

class _Badge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _Badge({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: color, fontSize: 12)),
        ],
      ),
    );
  }
}

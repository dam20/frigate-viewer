import 'package:flutter/material.dart';
import '../../core/network/host_resolver.dart';
import '../../data/models/camera.dart';
import 'widgets/webrtc_stream_player.dart';

/// Vista fullscreen de una cámara: acá sí se pide el main_stream (alta
/// resolución) en vez del sub_stream de la grilla, y se habilita zoom
/// digital con InteractiveViewer (pellizco) sobre el video ya decodificado.
class FullscreenCameraScreen extends StatelessWidget {
  final Camera camera;

  /// Nombre real del stream principal en go2rtc, ya resuelto (puede no
  /// coincidir con camera.name — ver resolveMainStreamName).
  final String streamName;
  final ResolvedEndpoint endpoint;
  final Map<String, String> authHeaders;

  const FullscreenCameraScreen({
    super.key,
    required this.camera,
    required this.streamName,
    required this.endpoint,
    required this.authHeaders,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: WebrtcStreamPlayer(
                    wsBaseUrl: endpoint.wsBaseUrl,
                    wsPath: endpoint.wsPath,
                    headers: authHeaders,
                    streamName: streamName,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: Text(camera.label, style: const TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../../../core/network/host_resolver.dart';
import '../../../data/models/camera.dart';
import 'webrtc_stream_player.dart';

/// Un tile de la grilla "En Vivo": stream en sub-resolución + indicador de
/// estado + gestos (doble tap -> fullscreen, delegado al padre vía callback).
class CameraTile extends StatefulWidget {
  final Camera camera;

  /// Nombre real del stream de go2rtc a pedir (ya resuelto: sub-stream si
  /// existe, si no el principal — ver gridStreamNameFor en los providers).
  final String streamName;
  final ResolvedEndpoint endpoint;
  final Map<String, String> authHeaders;
  final VoidCallback onOpenFullscreen;

  const CameraTile({
    super.key,
    required this.camera,
    required this.streamName,
    required this.endpoint,
    required this.authHeaders,
    required this.onOpenFullscreen,
  });

  @override
  State<CameraTile> createState() => _CameraTileState();
}

class _CameraTileState extends State<CameraTile> {
  CameraLiveStatus _status = CameraLiveStatus.connecting;

  void _handleStateChanged(RTCPeerConnectionState state) {
    setState(() {
      _status = switch (state) {
        RTCPeerConnectionState.RTCPeerConnectionStateConnected => CameraLiveStatus.connected,
        RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
        RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
        RTCPeerConnectionState.RTCPeerConnectionStateClosed =>
          CameraLiveStatus.error,
        _ => CameraLiveStatus.connecting,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTap: widget.onOpenFullscreen,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: Colors.black,
            child: WebrtcStreamPlayer(
              wsBaseUrl: widget.endpoint.wsBaseUrl,
              wsPath: widget.endpoint.wsPath,
              headers: widget.authHeaders,
              // Ya viene resuelto: sub_stream si existe en go2rtc (menor
              // resolución/bitrate, crítico con 4-9 cámaras simultáneas),
              // si no el stream principal.
              streamName: widget.streamName,
              onStateChanged: _handleStateChanged,
            ),
          ),
          Positioned(
            top: 6,
            left: 6,
            child: _StatusDot(status: _status),
          ),
          Positioned(
            bottom: 6,
            left: 6,
            child: Text(
              widget.camera.label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                shadows: [Shadow(blurRadius: 4, color: Colors.black)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  final CameraLiveStatus status;
  const _StatusDot({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      CameraLiveStatus.connected => Colors.greenAccent,
      CameraLiveStatus.connecting => Colors.amberAccent,
      CameraLiveStatus.error => Colors.redAccent,
      CameraLiveStatus.disabled => Colors.grey,
    };
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: color.withOpacity(0.6), blurRadius: 4)],
      ),
    );
  }
}

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../../../data/services/go2rtc_signaling_service.dart';

/// Reproductor de un único stream WebRTC de go2rtc, con:
///  - reconexión automática con backoff ante corte de señal
///  - callback de estado para pintar el indicador verde/rojo en la grilla
///  - helpers de doble-toque (fullscreen) y pellizco (zoom digital) que la
///    pantalla contenedora puede usar envolviendo este widget en
///    GestureDetector/InteractiveViewer (se deja desacoplado a propósito).
class WebrtcStreamPlayer extends StatefulWidget {
  final String wsBaseUrl;
  final String wsPath;
  final String streamName;
  final Map<String, String> headers;
  final ValueChanged<RTCPeerConnectionState>? onStateChanged;
  final bool muted;

  const WebrtcStreamPlayer({
    super.key,
    required this.wsBaseUrl,
    required this.streamName,
    this.wsPath = '/api/ws',
    this.headers = const {},
    this.onStateChanged,
    this.muted = true,
  });

  @override
  State<WebrtcStreamPlayer> createState() => _WebrtcStreamPlayerState();
}

class _WebrtcStreamPlayerState extends State<WebrtcStreamPlayer> {
  Go2rtcSignalingService? _signaling;
  final _renderer = RTCVideoRenderer();
  StreamSubscription? _trackSub;
  StreamSubscription? _stateSub;

  int _reconnectAttempt = 0;
  Timer? _reconnectTimer;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _renderer.initialize().then((_) => _connect());
  }

  @override
  void didUpdateWidget(covariant WebrtcStreamPlayer old) {
    super.didUpdateWidget(old);
    // Si cambia la cámara (ej. el usuario reordenó la grilla) o el host
    // (cambio de red), se reconstruye la conexión desde cero.
    if (old.streamName != widget.streamName ||
        old.wsBaseUrl != widget.wsBaseUrl ||
        old.wsPath != widget.wsPath) {
      _teardown();
      _connect();
    }
  }

  Future<void> _connect() async {
    _teardown(disposeRenderer: false);

    final signaling = Go2rtcSignalingService(
      wsBaseUrl: widget.wsBaseUrl,
      wsPath: widget.wsPath,
      streamName: widget.streamName,
      headers: widget.headers,
    );
    _signaling = signaling;

    _trackSub = signaling.onRemoteStream.listen((stream) {
      _renderer.srcObject = stream;
      if (mounted) setState(() {});
    });

    _stateSub = signaling.onConnectionState.listen((state) {
      widget.onStateChanged?.call(state);
      final broken = state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed;
      if (broken && !_disposed) {
        _scheduleReconnect();
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _reconnectAttempt = 0;
      }
    });

    try {
      await signaling.connect();
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    // Backoff exponencial acotado: 1s, 2s, 4s, 8s, tope 15s. Esto es clave
    // para no freír la batería/CPU reintentando sin parar si el homelab
    // está realmente caído, pero recuperar rápido ante cortes breves de Wi-Fi.
    final delaySeconds = (1 << _reconnectAttempt).clamp(1, 15);
    _reconnectAttempt++;
    _reconnectTimer = Timer(Duration(seconds: delaySeconds), () {
      if (!_disposed) _connect();
    });
  }

  void _teardown({bool disposeRenderer = true}) {
    _trackSub?.cancel();
    _stateSub?.cancel();
    _signaling?.dispose();
    _signaling = null;
    _reconnectTimer?.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    _teardown();
    _renderer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RTCVideoView(
      _renderer,
      objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
      mirror: false,
    );
  }
}

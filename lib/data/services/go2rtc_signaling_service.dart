import 'dart:async';
import 'dart:convert';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/io.dart';

/// Habla el protocolo de signaling WebSocket propio de go2rtc.
///
/// La URL final se arma como `<wsBaseUrl><wsPath>?src=<streamName>`, donde
/// `wsBaseUrl` ya viene resuelto por HostResolver con el esquema correcto:
///   - LAN:  ws://192.168.1.50:1984           (puerto directo de go2rtc)
///   - WAN:  wss://cctv.midominio.com          (reverse proxy con TLS,
///           puerto estándar 443 implícito, mismo dominio que la API REST)
///
/// go2rtc intercambia mensajes JSON con forma {type, value}:
///   cliente -> servidor: {"type":"webrtc/offer",   "value": "<sdp>"}
///   servidor -> cliente: {"type":"webrtc/answer",  "value": "<sdp>"}
///   ambos direcciones:   {"type":"webrtc/candidate","value": "<candidate>"}
///
/// Una instancia = una conexión WebRTC a un stream. Se crea una por cada
/// tile de la grilla (sub_stream) y otra para la vista fullscreen
/// (main_stream), y se descarta al salir de esa vista para liberar banda.
class Go2rtcSignalingService {
  final String wsBaseUrl;
  final String wsPath;
  final String streamName;

  /// Mismos headers que usa Dio para la API REST (ver [buildAuthHeaders]),
  /// para que el reverse proxy autentique el upgrade de WebSocket igual
  /// que cualquier otro request — sin esto, un proxy con Basic Auth o un
  /// token por header corta el handshake con 401/403 antes de llegar a
  /// go2rtc.
  final Map<String, String> headers;

  WebSocketChannel? _channel;
  RTCPeerConnection? _pc;
  MediaStream? _remoteStream;
  Timer? _answerTimeout;

  final _remoteStreamController = StreamController<MediaStream>.broadcast();
  final _connectionStateController =
      StreamController<RTCPeerConnectionState>.broadcast();

  Stream<MediaStream> get onRemoteStream => _remoteStreamController.stream;
  Stream<RTCPeerConnectionState> get onConnectionState => _connectionStateController.stream;

  Go2rtcSignalingService({
    required this.wsBaseUrl,
    required this.streamName,
    this.wsPath = '/api/ws',
    this.headers = const {},
  });

  Future<void> connect() async {
    _pc = await createPeerConnection({
      'iceServers': [
        // Tanto LAN como WAN acá son conexiones directas HTTP(S)/WS(S) al
        // mismo host que sirve la señalización — no hace falta NAT
        // traversal (STUN/TURN) porque el video no viaja peer-to-peer
        // "real", sino cliente<->servidor go2rtc, que ya está expuesto
        // públicamente detrás del reverse proxy.
      ],
      'sdpSemantics': 'unified-plan',
    });

    _pc!.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams.first;
        _remoteStreamController.add(_remoteStream!);
      }
    };

    _pc!.onConnectionState = (state) {
      _connectionStateController.add(state);
    };

    _pc!.onIceCandidate = (candidate) {
      if (candidate.candidate != null) {
        _send({'type': 'webrtc/candidate', 'value': candidate.candidate});
      }
    };

    // go2rtc es "receive-only" desde la perspectiva del cliente para
    // streams de cámara: solo recibimos video (y audio si la cámara lo tiene).
    _pc!.addTransceiver(
      kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
      init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
    );
    _pc!.addTransceiver(
      kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
      init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
    );

    final offer = await _pc!.createOffer();
    await _pc!.setLocalDescription(offer);

    final uri = Uri.parse('$wsBaseUrl$wsPath').replace(
      queryParameters: {'src': streamName},
    );

    // IOWebSocketChannel (no el WebSocketChannel.connect genérico) porque
    // es el que permite mandar headers custom en el handshake HTTP de
    // upgrade — imprescindible para pasar Basic Auth / token por el
    // reverse proxy antes de llegar a go2rtc.
    _channel = IOWebSocketChannel.connect(uri, headers: headers.isEmpty ? null : headers);

    _channel!.stream.listen(_onMessage, onError: (_) {
      _connectionStateController.add(RTCPeerConnectionState.RTCPeerConnectionStateFailed);
    }, onDone: () {
      _connectionStateController.add(RTCPeerConnectionState.RTCPeerConnectionStateDisconnected);
    });

    _send({'type': 'webrtc/offer', 'value': offer.sdp});

    // Si el stream pedido no existe en go2rtc (nombre mal armado, sub-
    // stream no configurado, etc.), go2rtc puede no mandar ni answer ni un
    // mensaje de error explícito — simplemente no responde, y sin esto el
    // RTCPeerConnection se queda en 'new' para siempre (el indicador en la
    // UI quedaría "conectando" eternamente en vez de mostrar el error y
    // dejar que el backoff reintente).
    _answerTimeout = Timer(const Duration(seconds: 6), () {
      _connectionStateController.add(RTCPeerConnectionState.RTCPeerConnectionStateFailed);
    });
  }

  void _onMessage(dynamic raw) async {
    final msg = jsonDecode(raw as String) as Map<String, dynamic>;
    switch (msg['type']) {
      case 'webrtc/answer':
        _answerTimeout?.cancel();
        await _pc?.setRemoteDescription(
          RTCSessionDescription(msg['value'] as String, 'answer'),
        );
        break;
      case 'webrtc/candidate':
        // sdpMid=null acá hace que la librería nativa de WebRTC en Android
        // (org.webrtc.PeerConnection.nativeAddIceCandidate -> JniHelper
        // .getStringBytes) crashee con NullPointerException -> SIGABRT,
        // tirando abajo la app entera (no es un error de Dart, es un crash
        // nativo que ni try/catch puede frenar). go2rtc no manda mid en
        // sus mensajes de candidate, así que usamos '0' — con BUNDLE
        // (todos los m-lines multiplexados en un solo transporte, el caso
        // normal acá) el valor exacto del mid no cambia a qué transporte
        // se asocia el candidato.
        await _pc?.addCandidate(
          RTCIceCandidate(msg['value'] as String, '0', 0),
        );
        break;
      case 'error':
        // go2rtc sí manda este tipo en algunos casos (ej. stream
        // desconocido) — lo tratamos igual que un fallo de conexión.
        _answerTimeout?.cancel();
        _connectionStateController.add(RTCPeerConnectionState.RTCPeerConnectionStateFailed);
        break;
      default:
        // Mensaje no reconocido: lo ignoramos sin romper el flujo, pero no
        // cancelamos el timeout — si nunca llega un answer de verdad, el
        // timeout de arriba igual va a marcar el error.
        break;
    }
  }

  void _send(Map<String, dynamic> msg) {
    _channel?.sink.add(jsonEncode(msg));
  }

  Future<void> dispose() async {
    _answerTimeout?.cancel();
    await _pc?.close();
    await _channel?.sink.close();
    await _remoteStreamController.close();
    await _connectionStateController.close();
  }
}

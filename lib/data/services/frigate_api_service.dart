import 'package:dio/dio.dart';
import '../models/camera.dart';
import '../models/frigate_event.dart';

/// Cliente tipado de la API REST de Frigate. No conoce nada de WebRTC/go2rtc
/// (eso vive en Go2rtcSignalingService): este servicio es solo
/// config/eventos/clips/snapshots, el "plano de control".
class FrigateApiService {
  final Dio _dio;
  FrigateApiService(this._dio);

  /// GET /api/config -> arma la lista de cámaras disponibles.
  Future<List<Camera>> fetchCameras() async {
    final response = await _dio.get('/api/config');
    final cameras = (response.data['cameras'] as Map).cast<String, dynamic>();
    return cameras.entries
        .map((e) => Camera.fromFrigateConfig(e.key, e.value as Map<String, dynamic>))
        .where((c) => c.enabled)
        .toList(growable: false);
  }

  /// GET /api/<camera>/latest.jpg — miniatura para mostrar mientras el
  /// stream en vivo conecta, o como fallback si WebRTC falla.
  String snapshotUrl(String cameraName, {int quality = 70}) {
    return '/api/$cameraName/latest.jpg?quality=$quality';
  }

  /// GET /api/events con filtros, paginado por 'before' (timestamp del
  /// evento más viejo ya cargado) para scroll infinito.
  Future<List<FrigateEvent>> fetchEvents(EventQuery query) async {
    final response = await _dio.get(
      '/api/events',
      queryParameters: query.toQueryParams(),
    );
    final list = response.data as List;
    return list
        .map((e) => FrigateEvent.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  /// GET /api/events/<id>/clip.mp4 — URL directa reproducible con
  /// video_player (Frigate sirve el archivo con soporte de range requests,
  /// necesario para que el scrubber funcione bien).
  String clipUrl(String eventId) => '/api/events/$eventId/clip.mp4';

  /// GET /api/events/<id>/snapshot.jpg
  String eventSnapshotUrl(String eventId) => '/api/events/$eventId/snapshot.jpg';

  /// GET /api/events/summary — útil para pintar un calendario/heatmap de
  /// actividad por día en la pantalla de Eventos.
  Future<List<Map<String, dynamic>>> fetchEventsSummary({String? camera}) async {
    final response = await _dio.get(
      '/api/events/summary',
      queryParameters: {if (camera != null) 'cameras': camera},
    );
    return (response.data as List).cast<Map<String, dynamic>>();
  }

  /// DELETE /api/events/<id> — borrar un evento (requiere que el usuario
  /// tenga permisos; Frigate no diferencia roles por API key, así que esto
  /// depende de cómo esté protegido el reverse proxy).
  Future<void> deleteEvent(String eventId) async {
    await _dio.delete('/api/events/$eventId');
  }

  /// GET /api/version — usado también por HostResolver como probe rápido.
  Future<String> fetchVersion() async {
    final response = await _dio.get('/api/version');
    return response.data.toString();
  }
}

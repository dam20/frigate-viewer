import 'package:dio/dio.dart';

/// Habla con la API REST propia de go2rtc (no la de Frigate) para saber
/// qué streams existen realmente. Evita adivinar nombres de sub-stream que
/// pueden no estar configurados — si Frigate no tiene definido un
/// sub_stream para una cámara, pedirle ese nombre a go2rtc simplemente no
/// devuelve video ni error visible: la UI queda "conectando" para siempre.
class Go2rtcApiService {
  final Dio _dio;
  Go2rtcApiService(this._dio);

  /// GET /api/streams -> {"porton_frente": {...}, "porton_frente_sub": {...}, ...}
  /// Devuelve el set de nombres de stream configurados en go2rtc.
  Future<Set<String>> listStreamNames() async {
    final response = await _dio.get('/api/streams');
    final data = response.data;
    if (data is Map) return data.keys.map((k) => k.toString()).toSet();
    return <String>{};
  }
}

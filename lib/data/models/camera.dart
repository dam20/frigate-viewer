/// Representa una cámara configurada en Frigate (tal como aparece en su
/// endpoint /api/config). No usamos freezed acá para mantener el ejemplo
/// legible; en el proyecto real conviene generarlo con freezed.
///
/// IMPORTANTE: el nombre del stream principal en go2rtc es, por convención
/// de Frigate, exactamente el nombre de la cámara (`name`) — Frigate
/// registra ese stream en go2rtc automáticamente, exista o no un
/// `live.streams` custom en el config.yml. NO intentamos adivinar nombres
/// de sub-stream acá parseando `live.streams` (es frágil y varía entre
/// configs): la existencia real de un sub-stream se verifica aparte,
/// contra la propia API de go2rtc (ver Go2rtcApiService / streamNameFor
/// en los providers), y si no existe, se usa el stream principal también
/// para la grilla.
class Camera {
  final String name; // id interno usado en Frigate, ej: "porton_frente"
  final String label; // nombre a mostrar en la UI
  final bool enabled;
  final bool hasAudio;

  const Camera({
    required this.name,
    required this.label,
    this.enabled = true,
    this.hasAudio = false,
  });

  factory Camera.fromFrigateConfig(String name, Map<String, dynamic> json) {
    return Camera(
      name: name,
      label: name,
      enabled: json['enabled'] ?? true,
      hasAudio: json['audio']?['enabled'] ?? false,
    );
  }
}

/// Estado de conexión en vivo de una cámara, para pintar el indicador
/// verde/rojo en la grilla.
enum CameraLiveStatus { connecting, connected, error, disabled }

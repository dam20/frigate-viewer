enum EventLabel { person, car, animal, package, other }

EventLabel eventLabelFromString(String raw) {
  switch (raw) {
    case 'person':
      return EventLabel.person;
    case 'car':
      return EventLabel.car;
    case 'dog':
    case 'cat':
      return EventLabel.animal;
    case 'package':
      return EventLabel.package;
    default:
      return EventLabel.other;
  }
}

/// Mapea la respuesta de GET /api/events de Frigate.
class FrigateEvent {
  final String id;
  final String camera;
  final EventLabel label;
  final DateTime startTime;
  final DateTime? endTime;
  final double topScore;
  final bool hasClip;
  final bool hasSnapshot;
  final String? zone;

  const FrigateEvent({
    required this.id,
    required this.camera,
    required this.label,
    required this.startTime,
    required this.topScore,
    this.endTime,
    this.hasClip = false,
    this.hasSnapshot = false,
    this.zone,
  });

  factory FrigateEvent.fromJson(Map<String, dynamic> json) {
    return FrigateEvent(
      id: json['id'] as String,
      camera: json['camera'] as String,
      label: eventLabelFromString(json['label'] as String? ?? ''),
      startTime: DateTime.fromMillisecondsSinceEpoch(
        ((json['start_time'] as num).toDouble() * 1000).round(),
      ),
      endTime: json['end_time'] != null
          ? DateTime.fromMillisecondsSinceEpoch(
              ((json['end_time'] as num).toDouble() * 1000).round(),
            )
          : null,
      topScore: (json['top_score'] as num?)?.toDouble() ?? 0.0,
      hasClip: json['has_clip'] ?? false,
      hasSnapshot: json['has_snapshot'] ?? false,
      zone: (json['zones'] as List?)?.isNotEmpty == true ? json['zones'][0] as String : null,
    );
  }
}

/// Filtros soportados por /api/events (ver docs de Frigate).
class EventQuery {
  final String? camera;
  final List<String>? labels;
  final DateTime? before;
  final DateTime? after;
  final int limit;
  final bool hasClip;

  const EventQuery({
    this.camera,
    this.labels,
    this.before,
    this.after,
    this.limit = 50,
    this.hasClip = true,
  });

  Map<String, dynamic> toQueryParams() {
    return {
      if (camera != null) 'cameras': camera,
      if (labels != null && labels!.isNotEmpty) 'labels': labels!.join(','),
      if (before != null) 'before': before!.millisecondsSinceEpoch ~/ 1000,
      if (after != null) 'after': after!.millisecondsSinceEpoch ~/ 1000,
      'limit': limit,
      'has_clip': hasClip,
    };
  }
}

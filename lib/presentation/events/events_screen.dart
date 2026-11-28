import 'package:flutter/material.dart';

/// Stub: lista paginada de eventos (GET /api/events) con scrubber al abrir
/// un clip. Consume FrigateApiService.fetchEvents + clipUrl, y usa
/// video_player/chewie para la reproducción — se omite acá por foco del
/// pedido (streaming en vivo), pero la arquitectura de datos ya está lista
/// en FrigateApiService y FrigateEvent.
class EventsScreen extends StatelessWidget {
  const EventsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: Text('Eventos / Grabaciones')),
    );
  }
}

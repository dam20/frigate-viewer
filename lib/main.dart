import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'presentation/live/live_view_screen.dart';
import 'presentation/events/events_screen.dart';
import 'presentation/settings/settings_screen.dart';
import 'providers/frigate_providers.dart';

Future<void> main() async {
  // Hace falta antes de cualquier await en main() (acá, la lectura de
  // SecureStorage) porque usamos plugins con canales de plataforma.
  WidgetsFlutterBinding.ensureInitialized();

  // Carga la config ANTES de levantar la UI: evita la carrera donde el
  // primer fetch de cámaras dispara con localBaseUrl todavía vacío porque
  // la lectura async del Keystore de Android no llegó a tiempo.
  final initialConfig = await loadInitialConnectionConfig();

  runApp(
    ProviderScope(
      overrides: [
        connectionConfigProvider.overrideWith(
          (ref) => ConnectionConfigNotifier(initialConfig),
        ),
      ],
      child: const FrigateViewerApp(),
    ),
  );
}

class FrigateViewerApp extends StatelessWidget {
  const FrigateViewerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Frigate Viewer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.light),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: Colors.blueGrey,
      ),
      themeMode: ThemeMode.dark, // oscuro por defecto, como pide el enunciado
      home: const RootNav(),
    );
  }
}

class RootNav extends StatefulWidget {
  const RootNav({super.key});
  @override
  State<RootNav> createState() => _RootNavState();
}

class _RootNavState extends State<RootNav> {
  int _index = 0;

  static const _screens = [
    LiveViewScreen(),
    EventsScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.videocam), label: 'En Vivo'),
          NavigationDestination(icon: Icon(Icons.event_note), label: 'Eventos'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'Config'),
        ],
      ),
    );
  }
}

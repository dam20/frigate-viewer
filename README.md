# Frigate Viewer (Android)

Cliente móvil nativo desarrollado en **Flutter** para visualizar cámaras en vivo desde un servidor **Frigate NVR** homelab, con conmutación automática entre red local (LAN) y acceso remoto (WAN) sin depender de navegadores web.

## Características principales

* **Conmutación inteligente LAN / WAN (`HostResolver`):** Detecta automáticamente si el dispositivo está en la red local del servidor o fuera de casa, cambiando de forma transparente entre la IP interna y el dominio/IP remota.
* **Streaming de baja latencia:** Integración directa con **go2rtc** mediante WebRTC para visualizar las cámaras en tiempo real.
* **Almacenamiento seguro:** Guarda URLs y credenciales de acceso de forma encriptada en el dispositivo mediante `FlutterSecureStorage`.
* **Soporte de autenticación:** Compatible con redes locales abiertas, Basic Auth (directo o vía Reverse Proxy como Caddy) y redes privadas virtuales (Tailscale).

## Requisitos previos

* Servidor **Frigate NVR** activo con **go2rtc** configurado.
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.x o superior).
* Dispositivo Android o emulador con depuración USB habilitada.

## Instalación y compilación

1. Cloná el repositorio:
   ```bash
   git clone https://github.com/dam20/frigate-viewer.git
   cd frigate-viewer
   ```

2. Descargá las dependencias del proyecto:
   ```bash
   flutter pub get
   ```

3. Compilá e instalá en tu dispositivo Android conectado:
   ```bash
   flutter run --release
   ```

## Configuración inicial en la app

1. Abrí la aplicación y dirigite a la pestaña de **Configuración (Settings)**.
2. **URL Local (LAN):** Ingresá la dirección interna de tu servidor Frigate con protocolo y puerto (ej. `http://192.168.1.100:5000`).
3. **URL Remota (WAN):** Ingresá tu dominio público detrás de un reverse proxy (ej. `https://cctv.tudominio.com`).
4. **Autenticación:** Si tu proxy o Frigate requieren usuario y contraseña, seleccioná **Basic Auth** e ingresá tus credenciales.

## Roadmap

* [x] Arquitectura base y resolución automática de host (LAN/WAN)
* [x] Visualización de cámaras en vivo con go2rtc
* [ ] Visor de eventos y reproducción de clips MP4 (`/api/events`)
* [ ] Filtros por cámara y tipo de objeto detectado
* [ ] Notificaciones push mediante MQTT / Firebase
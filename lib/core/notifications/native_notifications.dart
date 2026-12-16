import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Notificaciones nativas del teléfono con el sonido propio de MediOps (prueba).
///
/// Sólo Android por ahora: el canal `avisos_v1` suena con `res/raw/aviso.wav`. Android fija el
/// sonido de un canal al crearlo, así que cambiar el sonido pide un id nuevo (`avisos_v2`).
/// En web no hay sonido propio y en iOS hace falta un `.caf` en el paquete de la app.
///
/// Esto prueba cómo se ve y suena el aviso. Para que llegue con la app cerrada, el backend
/// tiene que mandarlo por push (Firebase Cloud Messaging) a este mismo canal.
class NativeNotifications {
  NativeNotifications._();

  static final instance = NativeNotifications._();

  static const _channel = AndroidNotificationChannel(
    'avisos_v1',
    'Avisos de MediOps',
    description: 'Alertas, interconsultas y recordatorios de tus citas.',
    importance: Importance.high,
    sound: RawResourceAndroidNotificationSound('aviso'),
  );

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  int _nextId = 1;

  /// Sólo hay prueba donde hay sonido propio.
  bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> start() async {
    if (!supported || _ready) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      await _android?.createNotificationChannel(_channel);
      _ready = true;
    } catch (e) {
      debugPrint('NativeNotifications: $e');
    }
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Pide el permiso (Android 13+). `false` si la persona lo negó.
  Future<bool> requestPermission() async {
    await start();
    return await _android?.requestNotificationsPermission() ?? false;
  }

  Future<void> show({required String title, required String body}) async {
    await start();
    if (!_ready) return;
    await _plugin.show(
      id: _nextId++,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          sound: _channel.sound,
        ),
      ),
    );
  }
}

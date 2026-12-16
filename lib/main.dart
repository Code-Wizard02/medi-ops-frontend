import 'package:flutter/material.dart';

import 'app/app.dart';
import 'app/di/service_locator.dart';
import 'core/notifications/native_notifications.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await configureDependencies();
  await NativeNotifications.instance.start();
  runApp(const MediopsApp());
}

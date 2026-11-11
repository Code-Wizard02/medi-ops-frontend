import 'package:flutter/material.dart';

import 'app/app.dart';
import 'app/di/service_locator.dart';
import 'features/auth/infrastructure/federated/browser.dart' as browser;
import 'features/auth/infrastructure/federated/google_sign_in_service.dart';

void main() async {
  // Cognito regresa a /auth/callback?code=…; la app enruta con #, así que se
  // recarga una vez en /#/auth/callback?code=… (HU-001a).
  if (browser.currentPath() == GoogleSignInService.callbackPath) {
    final query = browser.currentQuery();
    browser.redirectTo(
      '${browser.currentOrigin()}/#${GoogleSignInService.callbackPath}'
      '${query.isEmpty ? '' : '?$query'}',
    );
    return;
  }

  WidgetsFlutterBinding.ensureInitialized();
  await configureDependencies();
  runApp(const MediopsApp());
}
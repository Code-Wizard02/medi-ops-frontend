import 'package:flutter/material.dart';

import 'app/app.dart';
import 'app/di/service_locator.dart';
import 'features/auth/infrastructure/federated/browser.dart' as browser;
import 'features/auth/infrastructure/federated/google_sign_in_service.dart';

void main() async {
  // Cognito regresa a la raíz con ?code=… o ?error=…; la app enruta con #, así
  // que se recarga una vez en /#/auth/callback?… (HU-001a).
  final query = browser.currentQuery();
  final params = Uri.splitQueryString(query);
  final isHostedUiReturn = params.containsKey('code') ||
      params.containsKey('error') ||
      params.containsKey('error_description');
  if (isHostedUiReturn && browser.currentHash().isEmpty) {
    browser.redirectTo(
      '${browser.currentOrigin()}/#${GoogleSignInService.callbackPath}?$query',
    );
    return;
  }

  WidgetsFlutterBinding.ensureInitialized();
  await configureDependencies();
  runApp(const MediopsApp());
}
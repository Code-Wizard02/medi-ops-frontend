import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:medi_ops_frontend/app/app.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';

void main() {
  setUpAll(() async {
    WidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await configureDependencies();
  });

  testWidgets('login reaches home with demo credentials', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MediopsApp());

    expect(
      find.text('Bienvenido de nuevo, por favor ingresa tus datos'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'demo@mediops.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'Mediops123!');
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();

    expect(
      find.text('You have pushed the button this many times:'),
      findsOneWidget,
    );
  });
}

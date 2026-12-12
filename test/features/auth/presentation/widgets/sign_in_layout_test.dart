import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:medi_ops_frontend/app/cubits/settings_cubit.dart';
import 'package:medi_ops_frontend/app/cubits/settings_state.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/mfa_models.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_state.dart';
import 'package:medi_ops_frontend/features/auth/presentation/widgets/login_form_widget.dart';
import 'package:medi_ops_frontend/features/auth/presentation/widgets/mfa_challenge_form.dart';
import 'package:medi_ops_frontend/features/auth/presentation/widgets/sign_in_layout.dart';
import 'package:medi_ops_frontend/l10n/app_localizations.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Settings extends MockCubit<SettingsState> implements SettingsCubit {}

const _phone = Size(412, 915);
const _small = Size(360, 640);
const _wide = Size(1440, 900);

const _mfa = MfaChallengeRequired(
  challenge: MfaChallenge(
    email: 'qa.e3.medico1.81b624@example.com',
    challengeName: 'SOFTWARE_TOKEN_MFA',
    challengeSession: 's',
  ),
);

Future<void> _pump(WidgetTester tester, AuthState state, Size size, {bool dark = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  // Barra de estado y de gestos de un teléfono: el contenido debe quedar dentro.
  tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
  addTearDown(tester.view.reset);
  final auth = _Auth();
  final settings = _Settings();
  when(() => auth.state).thenReturn(state);
  when(() => settings.state).thenReturn(
    SettingsState(
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      locale: const Locale('es'),
      colorPalette: ColorPalette.clinic,
    ),
  );
  final child = state is MfaChallengeRequired
      ? SignInLayout(
          onBack: () {},
          child: MfaChallengeForm(state: state),
        )
      : SignInLayout(
          child: LoginFormWidget(onGoogle: () {}, onCreateAccount: () {}),
        );
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<AuthCubit>.value(value: auth),
        BlocProvider<SettingsCubit>.value(value: settings),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildUiTheme(dark ? UiTheme.dark : UiTheme.light),
        locale: const Locale('es'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en'), Locale('es')],
        home: child,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  for (final size in [_phone, _small, _wide]) {
    for (final dark in [false, true]) {
      final name = '${size.width.toInt()} ${dark ? 'oscuro' : 'claro'}';

      testWidgets('ingreso $name sin desbordes', (tester) async {
        await _pump(tester, const Unauthenticated(), size, dark: dark);
        expect(tester.takeException(), isNull);
        expect(find.text('Ingresa a tu cuenta'), findsOneWidget);
        expect(find.text('Continuar con Google'), findsOneWidget);
        expect(
          find.text('Tema oscuro').evaluate().length + find.text('Tema claro').evaluate().length,
          1,
        );
        // En ventana ancha la marca va en el panel; en teléfono, sobre el título.
        expect(find.text('Datos protegidos'), size == _wide ? findsOneWidget : findsNothing);
      });

      testWidgets('contraseña incorrecta $name', (tester) async {
        await _pump(
          tester,
          const AuthFailureState('El correo o la contraseña no coinciden.'),
          size,
          dark: dark,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('No pudimos ingresar'), findsOneWidget);
      });

      testWidgets('dos pasos $name', (tester) async {
        await _pump(tester, _mfa, size, dark: dark);
        expect(tester.takeException(), isNull);
        expect(find.text('Verificación en dos pasos'), findsOneWidget);
        expect(find.text('Faltan 6 dígitos'), findsOneWidget);
      });
    }
  }

  testWidgets('en teléfono el bloque queda centrado y dentro de las áreas seguras', (tester) async {
    await _pump(tester, const Unauthenticated(), _phone);
    final title = tester.getRect(find.text('Ingresa a tu cuenta'));
    final top = tester.getRect(find.byType(UiBrandMark)).top;
    final bottom = tester.getRect(find.text('Crear una cuenta')).bottom;
    expect(top, greaterThan(32));
    final prefs = tester.getRect(find.byType(SignInPreferences));
    expect(prefs.bottom, lessThanOrEqualTo(915 - 24));
    // Margen arriba y abajo del bloque parecidos (centrado entre el borde y el pie).
    final above = top - 32;
    final below = prefs.top - bottom;
    expect(
      (above - below).abs(),
      lessThan(48),
      reason: 'arriba $above, abajo $below, título $title',
    );
  });

  testWidgets('seis dígitos habilitan Verificar', (tester) async {
    await _pump(tester, _mfa, _phone);
    await tester.enterText(find.byType(EditableText), '123456');
    await tester.pump();
    expect(find.text('Faltan 6 dígitos'), findsNothing);
    expect(find.text('6'), findsOneWidget);
  });
}

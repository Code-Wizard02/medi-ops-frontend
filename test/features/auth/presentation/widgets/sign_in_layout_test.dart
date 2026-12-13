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
import 'package:medi_ops_frontend/features/auth/presentation/cubits/register_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/register_state.dart';
import 'package:medi_ops_frontend/features/auth/presentation/widgets/register_form_widget.dart';
import 'package:medi_ops_frontend/features/privacy/domain/entities/privacy_config.dart';
import 'package:medi_ops_frontend/features/privacy/presentation/cubits/privacy_config_cubit.dart';
import 'package:medi_ops_frontend/features/privacy/presentation/cubits/privacy_config_state.dart';
import 'package:medi_ops_frontend/features/auth/presentation/widgets/login_form_widget.dart';
import 'package:medi_ops_frontend/features/auth/presentation/widgets/mfa_challenge_form.dart';
import 'package:medi_ops_frontend/features/auth/presentation/widgets/sign_in_layout.dart';
import 'package:medi_ops_frontend/l10n/app_localizations.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Settings extends MockCubit<SettingsState> implements SettingsCubit {}

class _Register extends MockCubit<RegisterState> implements RegisterCubit {}

class _Privacy extends MockCubit<PrivacyConfigState> implements PrivacyConfigCubit {}

/// Estado del formulario de registro que se pinta en lugar del ingreso.
class _Registro {
  const _Registro(this.state, {this.privacy});

  final RegisterState state;
  final PrivacyConfigState? privacy;
}

final _privacyLoaded = PrivacyConfigLoaded(
  PrivacyConfig(
    version: '1',
    vigenteDesde: DateTime(2026),
    exigeRenovacion: false,
    titulo: 'Aviso',
  ),
);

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

Future<void> _pump(WidgetTester tester, Object state, Size size, {bool dark = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  // Barra de estado y de gestos de un teléfono: el contenido debe quedar dentro.
  tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
  addTearDown(tester.view.reset);
  final auth = _Auth();
  final settings = _Settings();
  final register = _Register();
  final privacy = _Privacy();
  when(() => auth.state).thenReturn(state is AuthState ? state : const Unauthenticated());
  when(() => register.state).thenReturn(state is _Registro ? state.state : const RegisterInitial());
  when(
    () => privacy.state,
  ).thenReturn(state is _Registro ? (state.privacy ?? _privacyLoaded) : _privacyLoaded);
  when(() => settings.state).thenReturn(
    SettingsState(
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      locale: const Locale('es'),
      colorPalette: ColorPalette.clinic,
    ),
  );
  final child = switch (state) {
    MfaChallengeRequired() => SignInLayout(
      onBack: () {},
      child: MfaChallengeForm(state: state),
    ),
    _Registro() => const SignInLayout(child: RegisterFormWidget()),
    _ => SignInLayout(
      child: LoginFormWidget(onGoogle: () {}, onCreateAccount: () {}),
    ),
  };
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<AuthCubit>.value(value: auth),
        BlocProvider<SettingsCubit>.value(value: settings),
        BlocProvider<RegisterCubit>.value(value: register),
        BlocProvider<PrivacyConfigCubit>.value(value: privacy),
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

      testWidgets('registro $name sin desbordes', (tester) async {
        await _pump(tester, const _Registro(RegisterInitial()), size, dark: dark);
        expect(tester.takeException(), isNull);
        expect(find.text('Crea tu cuenta'), findsOneWidget);
        expect(find.text('Crear cuenta'), findsOneWidget);
      });

      testWidgets('registro con error $name', (tester) async {
        await _pump(
          tester,
          const _Registro(
            RegisterFailed('Ese correo ya tiene una cuenta.'),
            privacy: PrivacyConfigFailure('Sin conexión'),
          ),
          size,
          dark: dark,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('No pudimos crear tu cuenta'), findsOneWidget);
        expect(find.text('No se pudo cargar el aviso de privacidad'), findsOneWidget);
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

  testWidgets('en teléfono el registro queda centrado como el ingreso', (tester) async {
    await _pump(tester, const _Registro(RegisterInitial()), _phone);
    final top = tester.getRect(find.byType(UiBrandMark)).top;
    final bottom = tester.getRect(find.text('Crear cuenta')).bottom;
    final prefs = tester.getRect(find.byType(SignInPreferences));
    final above = top - 32;
    final below = prefs.top - bottom;
    expect(top, greaterThan(32));
    expect((above - below).abs(), lessThan(48), reason: 'arriba $above, abajo $below');
  });

  testWidgets('registro: sin aceptar el aviso no se envía y lo dice', (tester) async {
    await _pump(tester, const _Registro(RegisterInitial()), _phone);
    final fields = find.byType(EditableText);
    await tester.enterText(fields.at(0), 'Laura López');
    await tester.enterText(fields.at(1), 'laura@correo.com');
    await tester.enterText(fields.at(2), 'Clave-Segura1');
    await tester.tap(find.text('Crear cuenta'));
    await tester.pump();
    expect(find.text('Acepta el aviso para crear tu cuenta.'), findsOneWidget);
  });

  testWidgets('registro: la contraseña dice qué le falta y, al enviar, lo marca en rojo', (
    tester,
  ) async {
    await _pump(tester, const _Registro(RegisterInitial()), _phone);
    expect(find.bySemanticsLabel('8 caracteres o más: ✗'), findsOneWidget);
    final fields = find.byType(EditableText);
    await tester.enterText(fields.at(2), 'lucia2026');
    await tester.pump();
    expect(find.bySemanticsLabel('8 caracteres o más: ✓'), findsOneWidget);
    expect(find.bySemanticsLabel('Una minúscula: ✓'), findsOneWidget);
    expect(find.bySemanticsLabel('Un número: ✓'), findsOneWidget);
    expect(find.bySemanticsLabel('Una mayúscula: ✗'), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsNothing);
    await tester.tap(find.text('Crear cuenta'));
    await tester.pump();
    // Lo que falta se marca con una ✗ roja.
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
  });

  testWidgets('registro: el aviso vigente se abre en una hoja y aceptarlo marca la casilla', (
    tester,
  ) async {
    await _pump(
      tester,
      _Registro(
        const RegisterInitial(),
        privacy: PrivacyConfigLoaded(
          PrivacyConfig(
            version: '2026.1',
            vigenteDesde: DateTime.utc(2026),
            exigeRenovacion: true,
            titulo: 'Aviso de Privacidad Integral de MediOps',
            urlDocumento: 'https://mediops.io/legal/aviso.pdf',
            contenidoMarkdown: '## Datos que recabamos\n\nNombre, CURP y correo.',
          ),
        ),
      ),
      _phone,
    );
    final check = find.bySemanticsLabel('Leí y acepto el Aviso de privacidad');
    expect(tester.getSemantics(check), isSemantics(isChecked: false));
    await tester.tap(find.text('Aviso de privacidad'));
    await tester.pumpAndSettle();
    expect(find.text('Aviso de Privacidad Integral de MediOps'), findsOneWidget);
    expect(find.text('Versión 2026.1 · vigente desde el 1 ene 2026'), findsOneWidget);
    expect(find.text('Datos que recabamos'), findsOneWidget);
    expect(find.text('Documento completo'), findsOneWidget);
    expect(find.textContaining('TEMPLATE'), findsNothing);
    await tester.tap(find.text('Aceptar el aviso'));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(check), isSemantics(isChecked: true));
  });

  testWidgets(
    'dos pasos: sin la etiqueta «Código» y cada dígito se oculta al escribir el siguiente',
    (tester) async {
      await _pump(tester, _mfa, _phone);
      expect(find.text('Código'), findsNothing);
      await tester.enterText(find.byType(EditableText), '4821');
      await tester.pump();
      expect(find.text('•'), findsNWidgets(3));
      expect(find.text('1'), findsOneWidget);
      // A los 5 s también se oculta el último.
      await tester.pump(const Duration(seconds: 6));
      expect(find.text('•'), findsNWidgets(4));
      expect(find.text('1'), findsNothing);
    },
  );
}

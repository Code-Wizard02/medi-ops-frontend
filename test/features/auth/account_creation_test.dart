import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:medi_ops_frontend/app/cubits/settings_cubit.dart';
import 'package:medi_ops_frontend/app/cubits/settings_state.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_state.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/verify_email_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/verify_email_state.dart';
import 'package:medi_ops_frontend/features/auth/presentation/pages/login_page.dart';
import 'package:medi_ops_frontend/features/auth/presentation/pages/verify_email_page.dart';
import 'package:medi_ops_frontend/features/auth/presentation/widgets/code_boxes.dart';
import 'package:medi_ops_frontend/features/onboarding/domain/entities/onboarding_status.dart';
import 'package:medi_ops_frontend/features/onboarding/presentation/cubits/onboarding_cubit.dart';
import 'package:medi_ops_frontend/features/onboarding/presentation/cubits/onboarding_state.dart';
import 'package:medi_ops_frontend/features/onboarding/presentation/pages/route_selection_page.dart';
import 'package:medi_ops_frontend/features/privacy/domain/entities/privacy_config.dart';
import 'package:medi_ops_frontend/features/privacy/presentation/cubits/privacy_config_cubit.dart';
import 'package:medi_ops_frontend/features/privacy/presentation/cubits/privacy_config_state.dart';
import 'package:medi_ops_frontend/features/privacy/presentation/cubits/privacy_consent_cubit.dart';
import 'package:medi_ops_frontend/features/privacy/presentation/cubits/privacy_consent_state.dart';
import 'package:medi_ops_frontend/features/privacy/presentation/pages/privacy_consent_page.dart';
import 'package:medi_ops_frontend/l10n/app_localizations.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Settings extends MockCubit<SettingsState> implements SettingsCubit {}

class _Verify extends MockCubit<VerifyEmailState> implements VerifyEmailCubit {}

class _Onboarding extends MockCubit<OnboardingState> implements OnboardingCubit {}

class _Config extends MockCubit<PrivacyConfigState> implements PrivacyConfigCubit {}

class _Consent extends MockCubit<PrivacyConsentState> implements PrivacyConsentCubit {}

const _email = 'lucia.paciente@correo.com';
const _phone = Size(412, 915);
const _wide = Size(1440, 900);

late _Auth _auth;
late _Verify _verify;
late _Onboarding _onboarding;
late _Config _config;
late _Consent _consent;

PrivacyConfig _notice(String markdown) => PrivacyConfig(
  version: '2026.1',
  vigenteDesde: DateTime.utc(2026),
  exigeRenovacion: true,
  titulo: 'Aviso de Privacidad Integral de MediOps',
  contenidoMarkdown: markdown,
);

/// Pinta [location] con las rutas de alta; `/` muestra lo que recibió del correo verificado.
Future<void> _pump(
  WidgetTester tester,
  String location, {
  Object? extra,
  Size size = _phone,
  AuthState auth = const Unauthenticated(),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final settings = _Settings();
  when(() => settings.state).thenReturn(
    const SettingsState(
      themeMode: ThemeMode.light,
      locale: Locale('es'),
      colorPalette: ColorPalette.clinic,
    ),
  );
  when(() => _auth.state).thenReturn(auth);
  final router = GoRouter(
    initialLocation: location,
    initialExtra: extra,
    routes: [
      GoRoute(
        path: '/',
        builder: (_, state) => Scaffold(
          body: Text('inicio ${state.uri.query} ${(state.extra as VerifiedEmail?)?.email ?? ''}'),
        ),
      ),
      GoRoute(
        path: '/verify-email',
        builder: (_, state) => switch (state.extra) {
          VerifyEmailArgs(:final email, :final fromSignIn) => VerifyEmailPage(
            email: email,
            fromSignIn: fromSignIn,
          ),
          _ => const VerifyEmailPage(email: _email),
        },
      ),
      GoRoute(path: '/route', builder: (_, _) => const RouteSelectionPage()),
      GoRoute(path: '/consent', builder: (_, _) => const PrivacyConsentPage()),
      GoRoute(
        path: '/onboarding/independent-doctor',
        builder: (_, _) => const Text('médico independiente'),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<AuthCubit>.value(value: _auth),
        BlocProvider<SettingsCubit>.value(value: settings),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: buildUiTheme(UiTheme.light),
        locale: const Locale('es'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en'), Locale('es')],
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(() {
    _auth = _Auth();
    _verify = _Verify();
    _onboarding = _Onboarding();
    _config = _Config();
    _consent = _Consent();
    when(() => _auth.signOut()).thenAnswer((_) async {});
    when(() => _auth.initialize()).thenAnswer((_) async {});
    whenListen(
      _verify,
      const Stream<VerifyEmailState>.empty(),
      initialState: const VerifyEmailInitial(),
    );
    when(
      () => _verify.submit(
        email: any(named: 'email'),
        code: any(named: 'code'),
      ),
    ).thenAnswer((_) async {});
    when(() => _verify.resendCode(email: any(named: 'email'))).thenAnswer((_) async {});
    whenListen(
      _onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingInitial(),
    );
    when(() => _onboarding.fetchStatus()).thenAnswer((_) async {});
    when(() => _onboarding.selectRoute(any())).thenAnswer((_) async {});
    when(() => _config.fetchCurrentConfig()).thenAnswer((_) async {});
    whenListen(
      _consent,
      const Stream<PrivacyConsentState>.empty(),
      initialState: const PrivacyConsentInitial(),
    );
    when(
      () => _consent.acceptConsent(
        version: any(named: 'version'),
        mecanismo: any(named: 'mecanismo'),
      ),
    ).thenAnswer((_) async {});
    serviceLocator.registerFactory<VerifyEmailCubit>(() => _verify);
    serviceLocator.registerFactory<OnboardingCubit>(() => _onboarding);
    serviceLocator.registerFactory<PrivacyConfigCubit>(() => _config);
    serviceLocator.registerFactory<PrivacyConsentCubit>(() => _consent);
  });

  tearDown(() => serviceLocator.reset());

  group('verificar correo', () {
    testWidgets('sin etiqueta «Código», con el correo resaltado y reenviar en espera', (
      tester,
    ) async {
      await _pump(tester, '/verify-email', extra: const VerifyEmailArgs(_email));
      expect(tester.takeException(), isNull);
      expect(find.text('Revisa tu correo'), findsOneWidget);
      expect(find.textContaining(_email, findRichText: true), findsOneWidget);
      expect(find.text('Código'), findsNothing);
      expect(find.text('Falta verificar tu correo'), findsNothing);
      expect(find.text('Escribe los 6 dígitos'), findsOneWidget);
      // Recién registrado ya hay un código en camino: reenviar espera un minuto.
      expect(find.text('Pide otro en 1:00'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Pide otro en 0:59'), findsOneWidget);
      expect(find.text('Enviar otro código'), findsNothing);
    });

    testWidgets('las casillas tienen el foco al llegar', (tester) async {
      await _pump(tester, '/verify-email', extra: const VerifyEmailArgs(_email));
      await tester.pump();
      final focused = FocusManager.instance.primaryFocus?.context;
      expect(focused?.findAncestorWidgetOfExactType<CodeBoxes>(), isNotNull, reason: '$focused');
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('al llegar desde Ingresar lo explica y deja pedir otro código', (tester) async {
      await _pump(tester, '/verify-email', extra: const VerifyEmailArgs(_email, fromSignIn: true));
      expect(find.text('Falta verificar tu correo'), findsOneWidget);
      await tester.tap(find.text('Enviar otro código'));
      verify(() => _verify.resendCode(email: _email)).called(1);
    });

    testWidgets('oculta los dígitos y envía al completar los seis', (tester) async {
      await _pump(tester, '/verify-email', extra: const VerifyEmailArgs(_email));
      await tester.enterText(find.byType(EditableText), '73');
      await tester.pump();
      expect(find.text('Faltan 4 dígitos'), findsOneWidget);
      expect(find.text('•'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '739214');
      await tester.pump();
      verify(() => _verify.submit(email: _email, code: '739214')).called(1);
    });

    testWidgets('un código equivocado se dice bajo las casillas y se va al corregir', (
      tester,
    ) async {
      whenListen(
        _verify,
        Stream<VerifyEmailState>.value(const VerifyEmailFailed('El código no coincide.')),
        initialState: const VerifyEmailInitial(),
      );
      await _pump(tester, '/verify-email', extra: const VerifyEmailArgs(_email));
      expect(find.text('El código no coincide.'), findsOneWidget);
      expect(
        find.text('Puedes pegarlo completo. Si no lo ves, revisa la carpeta de spam.'),
        findsNothing,
      );
      await tester.enterText(find.byType(EditableText), '1');
      await tester.pump();
      expect(find.text('El código no coincide.'), findsNothing);
    });

    testWidgets('al verificar vuelve a Ingresar con el correo', (tester) async {
      whenListen(
        _verify,
        Stream<VerifyEmailState>.value(const VerifyEmailSucceeded()),
        initialState: const VerifyEmailInitial(),
      );
      await _pump(tester, '/verify-email', extra: const VerifyEmailArgs(_email));
      await tester.pumpAndSettle();
      expect(find.text('inicio  $_email'), findsOneWidget);
    });

    testWidgets('«Registrarte con otro» abre Crear cuenta', (tester) async {
      await _pump(tester, '/verify-email', extra: const VerifyEmailArgs(_email));
      await tester.tap(find.text('Registrarte con otro'));
      await tester.pumpAndSettle();
      expect(find.text('inicio registro=1 '), findsOneWidget);
    });

    testWidgets('en ventana ancha sin desbordes', (tester) async {
      await _pump(
        tester,
        '/verify-email',
        extra: const VerifyEmailArgs(_email, fromSignIn: true),
        size: _wide,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('¿cómo usarás MediOps?', () {
    testWidgets('nada se envía hasta elegir; el botón dice qué se eligió', (tester) async {
      await _pump(tester, '/route', auth: const OnboardingRequired(email: _email));
      expect(tester.takeException(), isNull);
      expect(find.text('¿Cómo usarás MediOps?'), findsOneWidget);
      expect(find.text('PARA ATENDERME'), findsOneWidget);
      expect(find.text('PARA TRABAJAR EN SALUD'), findsOneWidget);
      expect(find.text('Elige una opción'), findsOneWidget);
      expect(find.textContaining(_email), findsOneWidget);
      await tester.tap(find.text('Continuar'));
      verifyNever(() => _onboarding.selectRoute(any()));

      await tester.tap(find.text('Paciente'));
      await tester.pump();
      expect(find.text('Elige una opción'), findsNothing);
      await tester.tap(find.text('Continuar como paciente'));
      verify(() => _onboarding.selectRoute('PATIENT')).called(1);
    });

    testWidgets('médico independiente sigue a su alta', (tester) async {
      whenListen(
        _onboarding,
        Stream<OnboardingState>.value(
          OnboardingRouteActionSuccess(
            OnboardingStatus(
              currentStep: OnboardingSteps.routeSelected,
              selectedRoute: 'SOLO_DOCTOR',
              status: 'IN_PROGRESS',
              updatedAt: DateTime(2026),
              userId: 'u1',
            ),
          ),
        ),
        initialState: const OnboardingInitial(),
      );
      await _pump(tester, '/route');
      await tester.pumpAndSettle();
      expect(find.text('médico independiente'), findsOneWidget);
    });

    testWidgets('cerrar sesión', (tester) async {
      await _pump(tester, '/route', size: _wide);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Cerrar sesión'));
      await tester.tap(find.text('Cerrar sesión'));
      verify(() => _auth.signOut()).called(1);
    });
  });

  group('aceptar el aviso', () {
    final long = List.generate(
      30,
      (i) => '## Apartado ${i + 1}\n\nTexto del apartado ${i + 1} del aviso.',
    ).join('\n\n');

    for (final size in [_phone, _wide]) {
      testWidgets('${size.width.toInt()}: aceptar espera a leer hasta el final', (tester) async {
        when(() => _config.state).thenReturn(PrivacyConfigLoaded(_notice(long)));
        await _pump(tester, '/consent', size: size);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Aviso de Privacidad Integral de MediOps'), findsOneWidget);
        expect(find.text('Llega al final del aviso para aceptarlo'), findsOneWidget);
        expect(find.text('Ahora no, cerrar sesión'), findsNothing);
        await tester.tap(find.text('Aceptar y continuar'));
        verifyNever(
          () => _consent.acceptConsent(
            version: any(named: 'version'),
            mecanismo: any(named: 'mecanismo'),
          ),
        );

        await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -20000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Llega al final del aviso para aceptarlo'), findsNothing);
        expect(find.text('Ahora no, cerrar sesión'), findsOneWidget);
        await tester.tap(find.text('Aceptar y continuar'));
        verify(
          () => _consent.acceptConsent(version: '2026.1', mecanismo: 'APP_SCROLL_BUTTON'),
        ).called(1);
      });
    }

    testWidgets('si el aviso cabe completo se puede aceptar de inmediato', (tester) async {
      when(() => _config.state).thenReturn(PrivacyConfigLoaded(_notice('Texto breve.')));
      await _pump(tester, '/consent');
      await tester.pump();
      expect(find.text('Llega al final del aviso para aceptarlo'), findsNothing);
      expect(find.text('Ahora no, cerrar sesión'), findsOneWidget);
    });

    testWidgets('al aceptar se vuelve a revisar la sesión', (tester) async {
      when(() => _config.state).thenReturn(PrivacyConfigLoaded(_notice('Texto breve.')));
      whenListen(
        _consent,
        Stream<PrivacyConsentState>.value(const PrivacyConsentAccepted()),
        initialState: const PrivacyConsentInitial(),
      );
      await _pump(tester, '/consent');
      verify(() => _auth.initialize()).called(1);
    });
  });
}

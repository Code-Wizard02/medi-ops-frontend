import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:medi_ops_frontend/app/cubits/settings_cubit.dart';
import 'package:medi_ops_frontend/app/cubits/settings_state.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/core/usecases/use_case.dart';
import 'package:medi_ops_frontend/features/auth/application/use_cases/get_current_session.dart';
import 'package:medi_ops_frontend/features/auth/application/use_cases/sign_in.dart';
import 'package:medi_ops_frontend/features/auth/application/use_cases/sign_out.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/auth_session.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/user.dart';
import 'package:medi_ops_frontend/features/auth/domain/errors/auth_failure.dart';
import 'package:medi_ops_frontend/features/auth/infrastructure/repositories/mfa_repository.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_state.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/forgot_password_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/forgot_password_state.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/reset_password_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/reset_password_state.dart';
import 'package:medi_ops_frontend/features/auth/presentation/pages/auth_callback_page.dart';
import 'package:medi_ops_frontend/features/auth/presentation/pages/forgot_password_page.dart';
import 'package:medi_ops_frontend/features/auth/presentation/pages/login_page.dart';
import 'package:medi_ops_frontend/features/auth/presentation/pages/reset_password_page.dart';
import 'package:medi_ops_frontend/features/auth/presentation/widgets/login_form_widget.dart';
import 'package:medi_ops_frontend/features/auth/presentation/widgets/sign_in_layout.dart';
import 'package:medi_ops_frontend/features/prescriptions/domain/prescription_models.dart';
import 'package:medi_ops_frontend/features/prescriptions/infrastructure/prescriptions_repository.dart';
import 'package:medi_ops_frontend/features/prescriptions/presentation/pages/verify_prescription_page.dart';
import 'package:medi_ops_frontend/features/profile/application/use_cases/get_my_profile.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/user_profile.dart';
import 'package:medi_ops_frontend/features/profile/domain/errors/profile_failure.dart';
import 'package:medi_ops_frontend/l10n/app_localizations.dart';
import 'package:medi_ops_frontend/shared/presentation/pages/splash_page.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Settings extends MockCubit<SettingsState> implements SettingsCubit {}

class _Forgot extends MockCubit<ForgotPasswordState> implements ForgotPasswordCubit {}

class _Reset extends MockCubit<ResetPasswordState> implements ResetPasswordCubit {}

class _Rx extends Mock implements PrescriptionsRepository {}

class _Session extends Mock implements GetCurrentSession {}

class _SignIn extends Mock implements SignIn {}

class _SignOut extends Mock implements SignOut {}

class _Profile extends Mock implements GetMyProfile {}

class _Mfa extends Mock implements MfaRepository {}

const _email = 'lucia.ramos@correo.mx';
const _phone = Size(412, 915);
const _wide = Size(1440, 900);

late _Auth _auth;
late _Forgot _forgot;
late _Reset _reset;
late _Rx _rx;

/// Pinta [location] con las rutas de acceso; `/` dice qué recibió.
Future<void> _pump(
  WidgetTester tester,
  String location, {
  Object? extra,
  Size size = _phone,
  bool dark = false,
  Widget? page,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
  addTearDown(tester.view.reset);
  final settings = _Settings();
  when(() => settings.state).thenReturn(
    SettingsState(
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      locale: const Locale('es'),
      colorPalette: ColorPalette.clinic,
    ),
  );
  final router = GoRouter(
    initialLocation: location,
    initialExtra: extra,
    routes: [
      GoRoute(
        path: '/',
        builder: (_, state) => Scaffold(
          body: Text(switch (state.extra) {
            PasswordChanged(:final email) => 'ingresar con $email',
            _ => 'ingresar',
          }),
        ),
      ),
      GoRoute(path: '/page', builder: (_, _) => page!),
      GoRoute(
        path: '/forgot-password',
        builder: (_, state) => ForgotPasswordPage(email: state.extra as String?),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (_, state) => switch (state.extra) {
          ResetPasswordArgs(:final email, :final codeSent) => ResetPasswordPage(
            email: email,
            codeSent: codeSent,
          ),
          _ => const ResetPasswordPage(email: _email),
        },
      ),
      GoRoute(
        path: '/verificar',
        builder: (_, _) => const VerifyPrescriptionPage(),
        routes: [
          GoRoute(
            path: ':code',
            builder: (_, state) => VerifyPrescriptionPage(code: state.pathParameters['code']),
          ),
        ],
      ),
      GoRoute(path: '/splash', builder: (_, _) => const SplashPage()),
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
        theme: buildUiTheme(dark ? UiTheme.dark : UiTheme.light),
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

/// Los campos de la nueva contraseña, en orden: casillas, contraseña, repetición.
Finder _field(int i) => find.byType(EditableText).at(i);

PublicVerification _card({bool cancelled = false}) => PublicVerification(
  code: 'KPT8-JJKR-GJZK',
  status: cancelled ? 'CANCELLED' : 'EMITTED',
  issuedAt: DateTime(2026, 11, 27, 16, 43),
  doctorName: 'Laura López Gómez',
  doctorLicense: '12345678',
  organizationName: 'Clínica E3',
  legend: 'Documento informativo. Sin validez oficial.',
);

void main() {
  setUp(() {
    _auth = _Auth();
    _forgot = _Forgot();
    _reset = _Reset();
    _rx = _Rx();
    when(() => _auth.state).thenReturn(const Unauthenticated());
    when(() => _auth.retryConnection()).thenAnswer((_) async {});
    whenListen(
      _forgot,
      const Stream<ForgotPasswordState>.empty(),
      initialState: const ForgotPasswordInitial(),
    );
    whenListen(
      _reset,
      const Stream<ResetPasswordState>.empty(),
      initialState: const ResetPasswordInitial(),
    );
    when(() => _forgot.requestPasswordReset(any())).thenAnswer((_) async {});
    when(
      () => _reset.resetPassword(
        email: any(named: 'email'),
        code: any(named: 'code'),
        newPassword: any(named: 'newPassword'),
      ),
    ).thenAnswer((_) async {});
    serviceLocator.registerFactory<ForgotPasswordCubit>(() => _forgot);
    serviceLocator.registerFactory<ResetPasswordCubit>(() => _reset);
    serviceLocator.registerSingleton<PrescriptionsRepository>(_rx);
  });

  tearDown(() => serviceLocator.reset());

  group('recuperar contraseña', () {
    testWidgets('el correo llega escrito y hay una nota para quien entra con Google', (
      tester,
    ) async {
      await _pump(tester, '/forgot-password', extra: _email);
      expect(tester.takeException(), isNull);
      expect(find.text('Recupera tu contraseña'), findsOneWidget);
      expect(find.text(_email), findsOneWidget);
      expect(find.textContaining('Si siempre entras con Google'), findsOneWidget);
      await tester.tap(find.text('Enviar código'));
      verify(() => _forgot.requestPasswordReset(_email)).called(1);
    });

    testWidgets('un correo mal escrito se dice en su campo', (tester) async {
      await _pump(tester, '/forgot-password', extra: 'lucia@');
      await tester.tap(find.text('Enviar código'));
      await tester.pump();
      verifyNever(() => _forgot.requestPasswordReset(any()));
      expect(find.byType(UiNotice), findsNothing);
    });

    testWidgets('demasiadas solicitudes: esperar o usar el código que ya llegó', (tester) async {
      whenListen(
        _forgot,
        Stream<ForgotPasswordState>.value(
          const ForgotPasswordFailure('x', problem: ForgotPasswordProblem.tooManyRequests),
        ),
        initialState: const ForgotPasswordInitial(),
      );
      await _pump(tester, '/forgot-password', extra: _email);
      expect(find.text('Pediste varios códigos seguidos'), findsOneWidget);
      expect(find.text('Inténtalo de nuevo en unos minutos'), findsOneWidget);
      await tester.tap(find.text('Ya tengo un código'));
      await tester.pumpAndSettle();
      expect(find.text('Crea tu nueva contraseña'), findsOneWidget);
      // Sin código recién enviado se puede pedir otro de inmediato.
      expect(find.text('Enviar otro código'), findsOneWidget);
    });

    testWidgets('al enviar el código pasa al paso 2 con el correo', (tester) async {
      whenListen(
        _forgot,
        Stream<ForgotPasswordState>.value(const ForgotPasswordSuccess(_email)),
        initialState: const ForgotPasswordInitial(),
      );
      await _pump(tester, '/forgot-password', extra: _email);
      await tester.pumpAndSettle();
      expect(find.text('Crea tu nueva contraseña'), findsOneWidget);
      expect(find.textContaining(_email, findRichText: true), findsOneWidget);
      expect(find.text('Pide otro en 1:00'), findsOneWidget);
    });
  });

  group('nueva contraseña', () {
    testWidgets('el botón dice qué falta y se enciende con todo completo', (tester) async {
      await _pump(tester, '/reset-password', extra: const ResetPasswordArgs(_email));
      expect(tester.takeException(), isNull);
      expect(find.text('Código de 6 dígitos'), findsOneWidget);
      expect(find.text('Escribe el código y tu contraseña nueva'), findsOneWidget);
      // Las reglas están a la vista desde el principio.
      expect(find.text('8 caracteres o más'), findsOneWidget);

      await tester.enterText(_field(0), '482719');
      await tester.enterText(_field(1), 'Lucia2026x');
      await tester.enterText(_field(2), 'Lucia2026x');
      await tester.pump();
      expect(find.text('Las dos contraseñas deben coincidir'), findsNothing);
      await tester.tap(find.text('Guardar contraseña'));
      verify(
        () => _reset.resetPassword(email: _email, code: '482719', newPassword: 'Lucia2026x'),
      ).called(1);
    });

    testWidgets('falta una regla y la repetición no coincide', (tester) async {
      await _pump(tester, '/reset-password', extra: const ResetPasswordArgs(_email));
      await tester.enterText(_field(0), '482719');
      await tester.enterText(_field(1), 'lucia2026');
      await tester.enterText(_field(2), 'lucia20x');
      await tester.pump();
      expect(find.text('No coincide con la contraseña nueva'), findsOneWidget);
      expect(find.text('Completa la lista y que las dos coincidan'), findsOneWidget);
      await tester.tap(find.text('Guardar contraseña'));
      verifyNever(
        () => _reset.resetPassword(
          email: any(named: 'email'),
          code: any(named: 'code'),
          newPassword: any(named: 'newPassword'),
        ),
      );
    });

    testWidgets('un código equivocado va en las casillas y no borra la contraseña', (tester) async {
      whenListen(
        _reset,
        Stream<ResetPasswordState>.fromFuture(
          Future.delayed(
            const Duration(milliseconds: 500),
            () => const ResetPasswordFailure('x', problem: ResetPasswordProblem.wrongCode),
          ),
        ),
        initialState: const ResetPasswordInitial(),
      );
      await _pump(tester, '/reset-password', extra: const ResetPasswordArgs(_email));
      await tester.enterText(_field(1), 'Lucia2026x');
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.text('El código no coincide. Usa el del último correo que te enviamos.'),
        findsOneWidget,
      );
      expect(find.text('Corrige el código'), findsOneWidget);
      // La contraseña escrita se conserva.
      expect(tester.widget<EditableText>(_field(1)).controller.text, 'Lucia2026x');
      await tester.enterText(_field(0), '1');
      await tester.pump();
      expect(find.text('Corrige el código'), findsNothing);
    });

    testWidgets('código vencido: aviso con «Enviar un código nuevo»', (tester) async {
      whenListen(
        _reset,
        Stream<ResetPasswordState>.value(
          const ResetPasswordFailure('x', problem: ResetPasswordProblem.expiredCode),
        ),
        initialState: const ResetPasswordInitial(),
      );
      await _pump(tester, '/reset-password', extra: const ResetPasswordArgs(_email));
      expect(find.text('El código ya venció'), findsOneWidget);
      await tester.tap(find.text('Enviar un código nuevo'));
      verify(() => _forgot.requestPasswordReset(_email)).called(1);
    });

    testWidgets('demasiados intentos lo dice y pide esperar', (tester) async {
      whenListen(
        _reset,
        Stream<ResetPasswordState>.value(
          const ResetPasswordFailure('x', problem: ResetPasswordProblem.tooManyAttempts),
        ),
        initialState: const ResetPasswordInitial(),
      );
      await _pump(tester, '/reset-password', extra: const ResetPasswordArgs(_email));
      expect(find.text('Demasiados intentos'), findsOneWidget);
      await tester.pump(const Duration(minutes: 1));
    });

    testWidgets('al guardar vuelve a Ingresar con el correo', (tester) async {
      whenListen(
        _reset,
        Stream<ResetPasswordState>.value(const ResetPasswordSuccess()),
        initialState: const ResetPasswordInitial(),
      );
      await _pump(tester, '/reset-password', extra: const ResetPasswordArgs(_email));
      await tester.pumpAndSettle();
      expect(find.text('ingresar con $_email'), findsOneWidget);
    });

    testWidgets('en ventana ancha y en oscuro no se desborda', (tester) async {
      await _pump(
        tester,
        '/reset-password',
        extra: const ResetPasswordArgs(_email),
        size: _wide,
        dark: true,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Crea tu nueva contraseña'), findsOneWidget);
    });
  });

  testWidgets('Ingresar tras cambiarla: correo escrito y aviso de éxito', (tester) async {
    await _pump(
      tester,
      '/page',
      page: SignInLayout(
        child: LoginFormWidget(
          onGoogle: () {},
          onCreateAccount: () {},
          passwordChangedEmail: _email,
        ),
      ),
    );
    expect(find.text('Listo, tu contraseña cambió'), findsOneWidget);
    expect(find.text(_email), findsOneWidget);
  });

  group('entrar con Google', () {
    test('cada regreso de Cognito tiene su resultado', () {
      GoogleSignInOutcome? of(Map<String, String> q) => AuthCallbackPage.outcomeForQuery(q);
      expect(of({'code': 'abc', 'state': 's'}), isNull);
      expect(of({'error': 'access_denied'}), GoogleSignInOutcome.cancelled);
      expect(
        of({'error_description': 'PreSignUp failed with error CUENTA_VINCULADA.'}),
        GoogleSignInOutcome.linking,
      );
      expect(
        of({'error_description': 'PreSignUp failed with error CUENTA_SIN_VERIFICAR.'}),
        GoogleSignInOutcome.pendingAccount,
      );
      expect(
        of({'error_description': 'PreSignUp failed with error CORREO_NO_VERIFICADO.'}),
        GoogleSignInOutcome.otherGoogleAccount,
      );
      expect(
        of({'error_description': 'PreSignUp failed with error CUENTA_DESHABILITADA.'}),
        GoogleSignInOutcome.disabled,
      );
      expect(of({'error': 'server_error'}), GoogleSignInOutcome.error);
      expect(of({}), GoogleSignInOutcome.error);
    });

    test('lo que responde el servidor al canjear el código', () {
      GoogleSignInOutcome of(Object f) => AuthCallbackPage.outcomeForFailure(f);
      expect(of(const NetworkFailure()), GoogleSignInOutcome.offline);
      expect(
        of(const FederatedSignInFailure('x', code: 'CORREO_NO_VERIFICADO')),
        GoogleSignInOutcome.otherGoogleAccount,
      );
      expect(
        of(const FederatedSignInFailure('x', code: 'CUENTA_EXISTENTE')),
        GoogleSignInOutcome.accountExists,
      );
      expect(
        of(const FederatedSignInFailure('x', code: 'CUENTA_SUSPENDIDA')),
        GoogleSignInOutcome.disabled,
      );
      expect(of(const ServerFailure()), GoogleSignInOutcome.error);
    });

    for (final (outcome, title) in [
      (GoogleSignInOutcome.loading, 'Entrando con Google'),
      (GoogleSignInOutcome.linking, 'Uniendo Google a tu cuenta'),
      (GoogleSignInOutcome.cancelled, 'Ingreso cancelado'),
      (GoogleSignInOutcome.pendingAccount, 'Falta verificar tu correo'),
      (GoogleSignInOutcome.otherGoogleAccount, 'Usa otra cuenta de Google'),
      (GoogleSignInOutcome.accountExists, 'Ya tienes una cuenta con este correo'),
      (GoogleSignInOutcome.disabled, 'Tu cuenta está desactivada'),
      (GoogleSignInOutcome.offline, 'Sin conexión'),
      (GoogleSignInOutcome.error, 'Algo falló con Google'),
    ]) {
      testWidgets('«$title» con su salida', (tester) async {
        var google = 0;
        var email = 0;
        await _pump(
          tester,
          '/page',
          page: SignInLayout(
            child: GoogleOutcomeView(
              outcome: outcome,
              onGoogle: () => google++,
              onEmail: () => email++,
              onForgot: () {},
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text(title), findsOneWidget);
        final waiting =
            outcome == GoogleSignInOutcome.loading || outcome == GoogleSignInOutcome.linking;
        expect(find.byType(CircularProgressIndicator), waiting ? findsOneWidget : findsNothing);
        if (outcome == GoogleSignInOutcome.cancelled) {
          await tester.tap(find.text('Intentar de nuevo con Google'));
          await tester.tap(find.text('Ingresar con correo y contraseña'));
          expect((google, email), (1, 1));
        }
      });
    }
  });

  group('verificar una receta', () {
    testWidgets('vigente: banda, código grande y datos en pares, sin paciente', (tester) async {
      when(() => _rx.verify(any())).thenAnswer((_) async => Success(_card()));
      await _pump(tester, '/verificar/KPT8-JJKR-GJZK');
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Receta vigente'), findsOneWidget);
      expect(find.text('KPT8-JJKR-GJZK'), findsOneWidget);
      expect(find.text('Laura López Gómez'), findsOneWidget);
      expect(find.text('Cédula profesional'), findsOneWidget);
      expect(find.textContaining('27 nov'), findsOneWidget);
      expect(find.textContaining('no mostramos al paciente'), findsOneWidget);
      expect(find.text('Ingresar a MediOps'), findsOneWidget);
      await tester.ensureVisible(find.text('Verificar otro código'));
      await tester.tap(find.text('Verificar otro código'));
      await tester.pump();
      expect(find.text('Código de la receta'), findsOneWidget);
    });

    testWidgets('cancelada', (tester) async {
      when(() => _rx.verify(any())).thenAnswer((_) async => Success(_card(cancelled: true)));
      await _pump(tester, '/verificar/KPT8-JJKR-GJZK', size: _wide);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Receta cancelada'), findsOneWidget);
      // En ventana ancha, el panel explica qué se verifica.
      expect(find.text('Confirma que una receta fue emitida en MediOps.'), findsOneWidget);
    });

    testWidgets('sin código: el botón espera los 12 caracteres', (tester) async {
      await _pump(tester, '/verificar');
      expect(find.text('Escribe el código completo'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'kpt8jjkrgjzk');
      await tester.pump();
      expect(find.text('KPT8JJKRGJZK'), findsOneWidget);
      expect(find.text('Escribe el código completo'), findsNothing);
    });

    testWidgets('no existe: el error en el campo y qué significa', (tester) async {
      when(() => _rx.verify(any())).thenAnswer(
        (_) async => const FailureResult(PrescriptionFailure('x', code: 'RECETA_NO_ENCONTRADA')),
      );
      await _pump(tester, '/verificar/KPT8-JJKR-GJZX');
      await tester.pump();
      expect(find.textContaining('No encontramos una receta con este código'), findsOneWidget);
      expect(find.textContaining('la receta no se emitió en MediOps'), findsOneWidget);
    });

    testWidgets('sin conexión: aviso y volver a intentar', (tester) async {
      when(() => _rx.verify(any())).thenAnswer(
        (_) async =>
            const FailureResult(PrescriptionFailure('x', code: PrescriptionFailure.offline)),
      );
      await _pump(tester, '/verificar/KPT8-JJKR-GJZK');
      await tester.pump();
      expect(find.text('Sin conexión'), findsOneWidget);
      await tester.tap(find.text('Volver a intentar'));
      verify(() => _rx.verify('KPT8-JJKR-GJZK')).called(2);
    });
  });

  group('carga', () {
    testWidgets('con el logo, el nombre y el trazo, en claro y oscuro', (tester) async {
      when(() => _auth.state).thenReturn(const AuthLoading());
      await _pump(tester, '/splash');
      expect(tester.takeException(), isNull);
      expect(find.text('MediOps'), findsOneWidget);
      expect(find.text('Sin conexión'), findsNothing);
      await _pump(tester, '/splash', dark: true, size: _wide);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin conexión no saca de la sesión: lo dice y reintenta', (tester) async {
      when(() => _auth.state).thenReturn(AuthOffline(_session));
      await _pump(tester, '/splash');
      expect(find.text('Sin conexión'), findsOneWidget);
      expect(find.textContaining('Tu sesión sigue guardada'), findsOneWidget);
      await tester.tap(find.text('Reintentar'));
      verify(() => _auth.retryConnection()).called(1);
      // Y sola, cada 10 segundos.
      await tester.pump(const Duration(seconds: 10));
      verify(() => _auth.retryConnection()).called(1);
    });

    testWidgets('con el servidor fallando tampoco saca: dice que no es su internet', (
      tester,
    ) async {
      when(() => _auth.state).thenReturn(AuthOffline(_session, serverDown: true));
      await _pump(tester, '/splash');
      expect(find.text('No pudimos abrir tu cuenta'), findsOneWidget);
      expect(find.textContaining('No es tu internet'), findsOneWidget);
      expect(find.text('Sin conexión'), findsNothing);
      await tester.tap(find.text('Reintentar'));
      verify(() => _auth.retryConnection()).called(1);
    });
  });

  group('sesión sin conexión', () {
    late _Session session;
    late _Profile profile;
    late AuthCubit cubit;

    setUpAll(() => registerFallbackValue(const NoParams()));

    setUp(() {
      session = _Session();
      profile = _Profile();
      cubit = AuthCubit(
        getCurrentSessionUseCase: session,
        signInUseCase: _SignIn(),
        signOutUseCase: _SignOut(),
        getMyProfileUseCase: profile,
        mfaRepository: _Mfa(),
        logoutStream: const Stream.empty(),
        privacyPendingStream: const Stream.empty(),
        onboardingPendingStream: const Stream.empty(),
      );
      when(() => session(any())).thenAnswer((_) async => Success(_session));
    });

    blocTest<AuthCubit, AuthState>(
      'sin conexión queda en AuthOffline, no en Unauthenticated',
      build: () {
        when(
          () => profile(any()),
        ).thenAnswer((_) async => const FailureResult(ProfileOfflineFailure()));
        return cubit;
      },
      act: (c) => c.initialize(),
      expect: () => [const AuthLoading(), AuthOffline(_session)],
    );

    blocTest<AuthCubit, AuthState>(
      'al volver la conexión entra',
      build: () {
        when(() => profile(any())).thenAnswer((_) async => const Success(_active));
        return cubit;
      },
      seed: () => AuthOffline(_session),
      act: (c) => c.retryConnection(),
      expect: () => [AuthOffline(_session, retrying: true), Authenticated(_session, _active)],
    );

    blocTest<AuthCubit, AuthState>(
      'con el servidor fallando (5xx) también conserva la sesión',
      build: () {
        when(
          () => profile(any()),
        ).thenAnswer((_) async => const FailureResult(ProfileServerFailure()));
        return cubit;
      },
      act: (c) => c.initialize(),
      expect: () => [const AuthLoading(), AuthOffline(_session, serverDown: true)],
    );

    blocTest<AuthCubit, AuthState>(
      'al reintentar con el servidor aún caído lo sigue diciendo',
      build: () {
        when(
          () => profile(any()),
        ).thenAnswer((_) async => const FailureResult(ProfileServerFailure()));
        return cubit;
      },
      seed: () => AuthOffline(_session, serverDown: true),
      act: (c) => c.retryConnection(),
      expect: () => [
        AuthOffline(_session, retrying: true, serverDown: true),
        AuthOffline(_session, serverDown: true),
      ],
    );

    blocTest<AuthCubit, AuthState>(
      'otro error del perfil sigue siendo «sin sesión»',
      build: () {
        when(
          () => profile(any()),
        ).thenAnswer((_) async => const FailureResult(ProfileFailure('x')));
        return cubit;
      },
      act: (c) => c.initialize(),
      expect: () => [const AuthLoading(), const Unauthenticated()],
    );
  });
}

final _session = AuthSession(
  user: const User(id: '1', email: _email, status: 'ACTIVE'),
  accessToken: 'a',
  idToken: 'i',
  refreshToken: 'r',
  expiresAt: DateTime(2030),
);

const _active = UserProfile(id: '1', email: _email, status: UserProfileStatus.active);

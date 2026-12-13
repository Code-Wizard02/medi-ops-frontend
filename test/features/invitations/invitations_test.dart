import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:medi_ops_frontend/app/cubits/settings_cubit.dart';
import 'package:medi_ops_frontend/app/cubits/settings_state.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/features/invitations/domain/errors/invitation_failure.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/auth_session.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/user.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_state.dart';
import 'package:medi_ops_frontend/features/invitations/domain/entities/invitation.dart';
import 'package:medi_ops_frontend/features/invitations/domain/repositories/invitation_repository.dart';
import 'package:medi_ops_frontend/features/invitations/presentation/components/invitation_widgets.dart';
import 'package:medi_ops_frontend/features/invitations/presentation/pages/accept_invitation_page.dart';
import 'package:medi_ops_frontend/features/invitations/presentation/pages/invitation_resolution_page.dart';
import 'package:medi_ops_frontend/features/onboarding/domain/entities/onboarding_status.dart';
import 'package:medi_ops_frontend/features/onboarding/presentation/cubits/onboarding_cubit.dart';
import 'package:medi_ops_frontend/features/onboarding/presentation/cubits/onboarding_state.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/user_profile.dart';
import 'package:medi_ops_frontend/l10n/app_localizations.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Settings extends MockCubit<SettingsState> implements SettingsCubit {}

class _Onboarding extends MockCubit<OnboardingState> implements OnboardingCubit {}

class _Repo extends Mock implements InvitationRepository {}

final _now = DateTime(2026, 12, 13, 10);
const _phone = Size(412, 915);
const _wide = Size(1440, 900);
const _token = 'a1b2c3d4e5f6';
const _email = 'qa.e3.enfer@example.com';

late _Repo _repo;
late _Auth _auth;
late _Onboarding _onboarding;

final _inv = Invitation(
  inviteId: 'inv-1',
  organizationId: 'org-1',
  organizationName: 'Clínica E3',
  email: _email,
  governanceRole: 'MEMBER',
  operationalRole: 'NURSE',
  status: 'PENDING',
  expiresAt: DateTime(2026, 12, 19, 12),
);

AuthState _signedIn(String email) => Authenticated(
  AuthSession(
    user: User(id: 'u-1', email: email, status: 'ACTIVE', displayName: 'QA'),
    accessToken: 't',
    idToken: 'i',
    refreshToken: 'r',
    expiresAt: DateTime(2099),
  ),
  UserProfile(
    id: 'u-1',
    email: email,
    status: UserProfileStatus.active,
    displayName: 'QA',
    memberships: const [],
  ),
);

Future<void> _pump(
  WidgetTester tester,
  String location, {
  AuthState auth = const OnboardingRequired(),
  Size size = _phone,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  whenListen(_auth, const Stream<AuthState>.empty(), initialState: auth);
  final settings = _Settings();
  whenListen(
    settings,
    const Stream<SettingsState>.empty(),
    initialState: const SettingsState(
      themeMode: ThemeMode.light,
      locale: Locale('es'),
      colorPalette: ColorPalette.clinic,
    ),
  );
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(path: '/', builder: (_, s) => Text('Ingreso ${s.uri}')),
      GoRoute(path: '/home', builder: (_, _) => const Text('Inicio')),
      GoRoute(path: '/onboarding/route-selection', builder: (_, _) => const Text('Elegir perfil')),
      GoRoute(
        path: '/onboarding/accept-invitation',
        builder: (_, s) =>
            AcceptInvitationPage(initialToken: s.uri.queryParameters['token'], now: _now),
      ),
      GoRoute(
        path: '/invitaciones/:token',
        builder: (_, s) => InvitationResolutionPage(token: s.pathParameters['token']!, now: _now),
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
        debugShowCheckedModeBanner: false,
        theme: buildUiTheme(UiTheme.light),
        locale: const Locale('es'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en'), Locale('es')],
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.byWidgetPredicate((w) => w is UiField && w.label == label);

void main() {
  setUpAll(() => registerFallbackValue(''));

  setUp(() {
    _repo = _Repo();
    _auth = _Auth();
    _onboarding = _Onboarding();
    whenListen(
      _onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingInitial(),
    );
    serviceLocator.registerSingleton<InvitationRepository>(_repo);
    serviceLocator.registerFactory<OnboardingCubit>(() => _onboarding);
    when(() => _repo.getMyInvitations()).thenAnswer((_) async => Success([_inv]));
    when(() => _repo.getInvitationDetails(any())).thenAnswer((_) async => Success(_inv));
    when(() => _repo.acceptInvitation(any())).thenAnswer((_) async => const Success(null));
    when(
      () => _onboarding.advanceStep(
        expectedStep: any(named: 'expectedStep'),
        nextStep: any(named: 'nextStep'),
      ),
    ).thenAnswer((_) async {});
    when(() => _auth.refreshProfile()).thenAnswer((_) async {});
    when(() => _auth.signOut()).thenAnswer((_) async {});
  });

  tearDown(() => serviceLocator.reset());

  group('código pegado', () {
    test('saca el código del enlace completo, con o sin #', () {
      expect(invitationTokenFrom('https://app.mediops.mx/invitaciones/$_token'), _token);
      expect(invitationTokenFrom('https://app.mediops.mx/#/invitaciones/$_token?x=1'), _token);
      expect(invitationTokenFrom('/onboarding/accept-invitation?token=$_token'), _token);
      expect(invitationTokenFrom('  $_token \n'), _token);
      expect(invitationTokenFrom('   '), isNull);
    });
  });

  group('alta · unirse a la clínica', () {
    testWidgets('sin enlace: lista las pendientes con el rol traducido', (tester) async {
      await _pump(tester, '/onboarding/accept-invitation');
      expect(find.text('Tus invitaciones'), findsOneWidget);
      expect(find.textContaining(_email, findRichText: true), findsOneWidget);
      expect(find.text('Clínica E3'), findsOneWidget);
      expect(find.text('Enfermería'), findsOneWidget);
      expect(find.text('NURSE'), findsNothing);
      expect(find.text('Vale hasta el sábado 19 dic'), findsOneWidget);
      expect(find.text('Pendiente'), findsOneWidget);
      // Verificar no hace nada hasta que se pega algo.
      expect(find.text('Pega el enlace o el código'), findsOneWidget);
    });

    testWidgets('sin invitaciones lo dice y explica cómo llegan', (tester) async {
      when(() => _repo.getMyInvitations()).thenAnswer((_) async => const Success([]));
      await _pump(tester, '/onboarding/accept-invitation');
      expect(find.text('Aún no tienes invitaciones'), findsOneWidget);
      expect(find.textContaining('Pide a la clínica que te invite'), findsOneWidget);
    });

    testWidgets('pegar el enlace lo verifica y muestra la invitación', (tester) async {
      await _pump(tester, '/onboarding/accept-invitation');
      await tester.enterText(
        find.descendant(
          of: _field('¿No encuentras el correo?'),
          matching: find.byType(EditableText),
        ),
        'https://app/invitaciones/$_token',
      );
      await tester.pump();
      await _tap(tester, find.text('Verificar'));
      verify(() => _repo.getInvitationDetails(_token)).called(1);
      expect(find.text('Te invitaron a Clínica E3'), findsOneWidget);
      expect(find.text('Código verificado.'), findsOneWidget);
      expect(find.text('Tu rol'), findsOneWidget);
      expect(find.text(_email), findsOneWidget);
      expect(find.text('sábado 19 dic'), findsOneWidget);

      // La flecha regresa a la lista, no a elegir perfil.
      await _tap(tester, find.bySemanticsLabel('Volver a tus invitaciones'));
      expect(find.text('Tus invitaciones'), findsOneWidget);
    });

    testWidgets('un código que no existe se señala en el campo', (tester) async {
      when(
        () => _repo.getInvitationDetails(any()),
      ).thenAnswer((_) async => const FailureResult(NotFoundInvitationFailure()));
      await _pump(tester, '/onboarding/accept-invitation');
      await tester.enterText(
        find.descendant(
          of: _field('¿No encuentras el correo?'),
          matching: find.byType(EditableText),
        ),
        'XYZ',
      );
      await tester.pump();
      await _tap(tester, find.text('Verificar'));
      expect(find.textContaining('No encontramos una invitación vigente'), findsOneWidget);
      expect(find.text('Tus invitaciones'), findsOneWidget);
    });

    testWidgets('con el enlace: «Unirme» acepta y termina el alta', (tester) async {
      await _pump(tester, '/onboarding/accept-invitation?token=$_token');
      expect(find.text('Te invitaron a Clínica E3'), findsOneWidget);
      expect(find.text('Código verificado.'), findsNothing);
      // Tras unirse el botón sigue cargando hasta que la sesión cambia de pantalla.
      await tester.tap(find.text('Unirme a Clínica E3'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      verify(() => _repo.acceptInvitation(_token)).called(1);
      verify(
        () => _onboarding.advanceStep(expectedStep: 'ROUTE_SELECTED', nextStep: 'COMPLETED'),
      ).called(1);
      expect(find.text('Te uniste a Clínica E3'), findsOneWidget);
    });

    testWidgets('al completar el alta recarga la sesión', (tester) async {
      whenListen(
        _onboarding,
        Stream<OnboardingState>.fromIterable([
          OnboardingLoaded(
            OnboardingStatus(
              currentStep: 'COMPLETED',
              status: 'COMPLETED',
              updatedAt: DateTime(2026),
              userId: 'u-1',
            ),
          ),
        ]),
        initialState: const OnboardingInitial(),
      );
      when(() => _auth.initialize()).thenAnswer((_) async {});
      await _pump(tester, '/onboarding/accept-invitation?token=$_token');
      verify(() => _auth.initialize()).called(1);
    });

    testWidgets('un enlace vencido lo dice y lleva a la lista', (tester) async {
      when(
        () => _repo.getInvitationDetails(any()),
      ).thenAnswer((_) async => const FailureResult(NotFoundInvitationFailure()));
      await _pump(tester, '/onboarding/accept-invitation?token=$_token');
      expect(find.text('Esta invitación ya no sirve'), findsOneWidget);
      await _tap(tester, find.text('Ver mis invitaciones'));
      expect(find.text('Tus invitaciones'), findsOneWidget);
    });
  });

  group('enlace de la invitación', () {
    testWidgets('sin sesión: pide ingresar con el correo invitado y vuelve aquí', (tester) async {
      await _pump(tester, '/invitaciones/$_token', auth: const Unauthenticated());
      expect(find.text('Te invitaron a Clínica E3'), findsOneWidget);
      expect(find.text('Ingresa con $_email para aceptarla.'), findsOneWidget);
      expect(find.text('Crear cuenta'), findsOneWidget);
      await _tap(tester, find.text('Ingresar'));
      expect(find.text('Ingreso /?returnTo=%2Finvitaciones%2F$_token'), findsOneWidget);
    });

    testWidgets('sin sesión: «Crear cuenta» abre el registro', (tester) async {
      await _pump(tester, '/invitaciones/$_token', auth: const Unauthenticated());
      await _tap(tester, find.text('Crear cuenta'));
      expect(find.textContaining('registro=1'), findsOneWidget);
    });

    testWidgets('con la cuenta invitada: se une y va al inicio', (tester) async {
      await _pump(tester, '/invitaciones/$_token', auth: _signedIn(_email));
      await _tap(tester, find.text('Unirme a Clínica E3'));
      verify(() => _repo.acceptInvitation(_token)).called(1);
      verify(() => _auth.refreshProfile()).called(1);
      expect(find.text('Inicio'), findsOneWidget);
    });

    testWidgets('con otra cuenta: lo dice y ofrece cambiarla', (tester) async {
      await _pump(tester, '/invitaciones/$_token', auth: _signedIn('otra@example.com'));
      expect(find.text('Esta invitación es para otro correo'), findsOneWidget);
      expect(find.text('Unirme a Clínica E3'), findsNothing);
      await _tap(tester, find.text('Usar otra cuenta'));
      verify(() => _auth.signOut()).called(1);
      expect(find.textContaining('Ingreso /?returnTo='), findsOneWidget);
    });

    testWidgets('ventana ancha: el mismo bloque junto al panel de marca', (tester) async {
      await _pump(tester, '/invitaciones/$_token', auth: _signedIn(_email), size: _wide);
      expect(find.text('Te invitaron a Clínica E3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

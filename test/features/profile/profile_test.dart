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
import 'package:medi_ops_frontend/features/auth/domain/entities/auth_session.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/mfa_models.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/user.dart';
import 'package:medi_ops_frontend/features/auth/infrastructure/repositories/mfa_repository.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_state.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/change_password_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/change_password_state.dart';
import 'package:medi_ops_frontend/features/auth/presentation/pages/mfa_security_page.dart';
import 'package:medi_ops_frontend/features/invitations/domain/entities/invitation.dart';
import 'package:medi_ops_frontend/features/invitations/presentation/cubits/invitations_cubit.dart';
import 'package:medi_ops_frontend/features/invitations/presentation/cubits/invitations_state.dart';
import 'package:medi_ops_frontend/features/invitations/presentation/pages/my_invitations_page.dart';
import 'package:medi_ops_frontend/features/privacy/domain/entities/consent_record.dart';
import 'package:medi_ops_frontend/features/privacy/domain/entities/privacy_config.dart';
import 'package:medi_ops_frontend/features/privacy/domain/repositories/privacy_repository.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/doctor_profile_summary.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/organization_context.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/user_profile.dart';
import 'package:medi_ops_frontend/features/profile/presentation/pages/account_settings_page.dart';
import 'package:medi_ops_frontend/features/profile/presentation/pages/appearance_settings_page.dart';
import 'package:medi_ops_frontend/features/profile/presentation/pages/privacy_history_page.dart';
import 'package:medi_ops_frontend/features/profile/presentation/pages/professional_info_page.dart';
import 'package:medi_ops_frontend/features/profile/presentation/pages/profile_page.dart';
import 'package:medi_ops_frontend/l10n/app_localizations.dart';
import 'package:medi_ops_frontend/shared/presentation/layouts/main_layout.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Settings extends MockCubit<SettingsState> implements SettingsCubit {}

class _Password extends MockCubit<ChangePasswordState> implements ChangePasswordCubit {}

class _Invitations extends MockCubit<InvitationsState> implements InvitationsCubit {}

class _Mfa extends Mock implements MfaRepository {}

class _Privacy extends Mock implements PrivacyRepository {}

const _phone = Size(412, 915);
const _wide = Size(1440, 900);

late _Auth _auth;
late _Settings _settings;

OrganizationContext _org(String id, String name, {String role = 'DOCTOR'}) => OrganizationContext(
  organizationId: id,
  name: name,
  type: 'CLINIC',
  status: 'ACTIVE',
  timeZone: 'America/Mexico_City',
  governanceRole: 'MEMBER',
  operationalRole: role,
  effectiveCapabilities: const [],
);

UserProfile _profile({bool doctor = false, String phone = ''}) => UserProfile(
  id: 'u-1',
  email: 'ana.lopez@example.com',
  status: UserProfileStatus.active,
  firstName: 'Ana',
  lastName: 'López',
  displayName: 'Ana López',
  phoneNumber: phone,
  doctorProfile: doctor
      ? const DoctorProfileSummary(
          licenseNumber: '12345678',
          specialty: 'Medicina general',
          verificationStatus: 'VERIFIED',
          bio: 'Atiendo a familias desde 2010.',
        )
      : null,
  memberships: [if (doctor) _org('org-1', 'Clínica Norte')],
);

AuthState _signedIn(UserProfile profile) => Authenticated(
  AuthSession(
    user: User(id: 'u-1', email: profile.email, status: 'ACTIVE', displayName: 'Ana'),
    accessToken: 't',
    idToken: 'i',
    refreshToken: 'r',
    expiresAt: DateTime(2099),
  ),
  profile,
);

ProfileExtras _extras({
  bool patient = true,
  int represented = 0,
  int invitations = 0,
  bool mfa = false,
  bool required = false,
}) => (
  patient: patient,
  represented: represented,
  invitations: invitations,
  mfa: MfaStatus(
    mfaEnabled: mfa,
    preferredMfa: mfa ? 'SOFTWARE_TOKEN_MFA' : 'NONE',
    requiredByOrganizations: [
      if (required)
        const MfaRequiredOrganization(
          organizationId: 'org-1',
          name: 'Clínica Norte',
          mfaPolicy: MfaPolicyValues.requiredStaff,
        ),
    ],
  ),
  privacyAcceptedAt: DateTime(2026, 11, 12, 10, 32),
);

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  UserProfile? profile,
  Size size = _phone,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  whenListen(
    _auth,
    const Stream<AuthState>.empty(),
    initialState: _signedIn(profile ?? _profile()),
  );
  final router = GoRouter(
    initialLocation: '/page',
    routes: [
      GoRoute(
        path: '/page',
        builder: (_, _) => Scaffold(body: page),
      ),
      GoRoute(path: '/profile', builder: (_, _) => const Text('Perfil')),
      GoRoute(path: '/profile/:rest', builder: (_, s) => Text('Ir ${s.uri}')),
      GoRoute(path: '/profile/patient/datos', builder: (_, s) => Text('Ir ${s.uri}')),
      GoRoute(path: '/invitaciones/:token', builder: (_, s) => Text('Ir ${s.uri}')),
      GoRoute(path: '/onboarding/route-selection', builder: (_, _) => const Text('Alta')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<AuthCubit>.value(value: _auth),
        BlocProvider<SettingsCubit>.value(value: _settings),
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
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 300, scrollable: find.byType(Scrollable).first);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.byWidgetPredicate((w) => w is UiField && w.label == label);

Finder _button(String label) => find.byWidgetPredicate((w) => w is UiButton && w.label == label);

UiButton _buttonOf(WidgetTester tester, String label) => tester.widget<UiButton>(_button(label));

void main() {
  setUp(() {
    _auth = _Auth();
    _settings = _Settings();
    whenListen(
      _settings,
      const Stream<SettingsState>.empty(),
      initialState: const SettingsState(
        themeMode: ThemeMode.system,
        locale: Locale('es'),
        colorPalette: ColorPalette.clinic,
      ),
    );
    when(() => _auth.signOut(allDevices: any(named: 'allDevices'))).thenAnswer((_) async {});
    when(() => _settings.setThemeMode(any())).thenAnswer((_) async {});
    when(() => _settings.setColorPalette(any())).thenAnswer((_) async {});
  });

  setUpAll(() {
    registerFallbackValue(ThemeMode.system);
    registerFallbackValue(ColorPalette.clinic);
  });

  tearDown(() => serviceLocator.reset());

  group('Perfil', () {
    testWidgets('paciente: identidad y grupos con lo que usa', (tester) async {
      await _pump(tester, ProfilePage(load: () async => _extras(invitations: 1)));
      expect(find.text('Ana López'), findsOneWidget);
      expect(find.text('ana.lopez@example.com'), findsOneWidget);
      expect(find.text('TU ATENCIÓN'), findsOneWidget);
      expect(find.text('Mi expediente'), findsOneWidget);
      expect(find.text('Mis datos'), findsOneWidget);
      expect(find.text('Desactivada · te la recomendamos'), findsOneWidget);
      expect(find.text('1 nueva'), findsOneWidget);
      expect(find.text('Tema del sistema · color clínico'), findsOneWidget);
      expect(find.text('Aceptaste el aviso el 12 nov 2026'), findsOneWidget);
      expect(find.text('TU TRABAJO'), findsNothing);
    });

    testWidgets('sólo tutor: sin expediente propio, con «Representación»', (tester) async {
      await _pump(tester, ProfilePage(load: () async => _extras(patient: false, represented: 3)));
      expect(find.text('Mi expediente'), findsNothing);
      expect(find.text('Mis datos'), findsNothing);
      expect(find.text('REPRESENTACIÓN'), findsOneWidget);
      expect(find.text('3 personas'), findsOneWidget);
    });

    testWidgets('médico en ventana ancha: perfil profesional y dos pasos activa', (tester) async {
      await _pump(
        tester,
        ProfilePage(load: () async => _extras(patient: false, mfa: true)),
        profile: _profile(doctor: true),
        size: _wide,
      );
      expect(find.text('Perfil'), findsOneWidget);
      expect(find.text('Perfil profesional'), findsOneWidget);
      expect(find.text('Verificado'), findsOneWidget);
      expect(find.text('Activada · un código de tu teléfono al ingresar'), findsOneWidget);
      expect(find.text('Medicina general · Cédula 12345678'), findsNWidgets(2));
    });

    testWidgets('si la clínica la exige y falta, el renglón lo marca', (tester) async {
      await _pump(tester, ProfilePage(load: () async => _extras(required: true)));
      expect(find.text('Desactivada · tu clínica la exige'), findsOneWidget);
      expect(find.text('Falta'), findsOneWidget);
    });

    testWidgets('cerrar sesión pregunta y puede cerrar en todos los dispositivos', (tester) async {
      await _pump(tester, ProfilePage(load: () async => _extras()));
      await _tap(tester, find.text('Cerrar sesión'));
      expect(find.text('¿Cerrar sesión?'), findsOneWidget);
      await _tap(tester, find.text('También en mis otros dispositivos'));
      await _tap(tester, _button('Cerrar sesión'));
      verify(() => _auth.signOut(allDevices: true)).called(1);
    });

    testWidgets('«Seguir aquí» no cierra la sesión', (tester) async {
      await _pump(tester, ProfilePage(load: () async => _extras()));
      await _tap(tester, find.text('Cerrar sesión'));
      await _tap(tester, _button('Seguir aquí'));
      verifyNever(() => _auth.signOut(allDevices: any(named: 'allDevices')));
    });
  });

  group('Datos y contraseña', () {
    testWidgets('muestra los datos, dice que no se editan y el atajo de paciente', (tester) async {
      await _pump(tester, AccountSettingsPage(checkPatient: () async => true));
      expect(find.text('Ana López'), findsOneWidget);
      expect(find.text('Sin registrar'), findsOneWidget);
      expect(find.textContaining('no se puede cambiar desde la app'), findsOneWidget);
      expect(_button('Tus datos como paciente'), findsOneWidget);
      expect(find.text('Cerrar sesión en todos tus dispositivos'), findsOneWidget);
    });

    testWidgets('la hoja pide lo que falta y avisa si no coincide', (tester) async {
      final cubit = _Password();
      whenListen(
        cubit,
        const Stream<ChangePasswordState>.empty(),
        initialState: const ChangePasswordInitial(),
      );
      when(
        () => cubit.changePassword(
          oldPassword: any(named: 'oldPassword'),
          newPassword: any(named: 'newPassword'),
        ),
      ).thenAnswer((_) async {});
      await _pump(tester, AccountSettingsPage(checkPatient: () async => false));
      await tester.runAsync(() async {});
      final context = tester.element(find.byType(AccountSettingsPage));
      showChangePasswordSheet(context, cubit: cubit);
      await tester.pumpAndSettle();
      expect(_buttonOf(tester, 'Cambiar').reason, 'Falta la contraseña actual');
      await tester.enterText(_field('Contraseña actual'), 'Vieja1234');
      await tester.enterText(_field('Contraseña nueva'), 'Nuevaclave');
      await tester.pump();
      expect(_buttonOf(tester, 'Cambiar').reason, 'Falta un número');
      await tester.enterText(_field('Contraseña nueva'), 'Nuevaclave1');
      await tester.enterText(_field('Repite la contraseña nueva'), 'Nuevaclave');
      await tester.pump();
      expect(find.text('No coincide con la nueva'), findsOneWidget);
      await tester.enterText(_field('Repite la contraseña nueva'), 'Nuevaclave1');
      await tester.pump();
      expect(_buttonOf(tester, 'Cambiar').onPressed, isNotNull);
      await _tap(tester, _button('Cambiar'));
      verify(
        () => cubit.changePassword(oldPassword: 'Vieja1234', newPassword: 'Nuevaclave1'),
      ).called(1);
    });

    testWidgets('si la actual no es correcta, el error va en su campo', (tester) async {
      final cubit = _Password();
      whenListen(
        cubit,
        const Stream<ChangePasswordState>.empty(),
        initialState: const ChangePasswordFailure('x', wrongCurrent: true),
      );
      await _pump(tester, AccountSettingsPage(checkPatient: () async => false));
      final context = tester.element(find.byType(AccountSettingsPage));
      showChangePasswordSheet(context, cubit: cubit);
      await tester.pumpAndSettle();
      expect(find.text('No es tu contraseña actual'), findsOneWidget);
    });
  });

  group('Verificación en dos pasos', () {
    late _Mfa mfa;

    setUp(() {
      mfa = _Mfa();
      when(() => mfa.associateTotp()).thenAnswer(
        (_) async => const Success(
          TotpAssociation(
            secretCode: 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP',
            otpauthUri: 'otpauth://totp/MediOps:ana?secret=JBSWY3DPEHPK3PXP&issuer=MediOps',
          ),
        ),
      );
      when(
        () => mfa.verifyTotp(
          code: any(named: 'code'),
          deviceName: any(named: 'deviceName'),
        ),
      ).thenAnswer((_) async => const Success(true));
      when(
        () => mfa.disableTotp(code: any(named: 'code')),
      ).thenAnswer((_) async => const Success(true));
    });

    void status({bool on = false, bool required = false}) => when(
      () => mfa.getStatus(),
    ).thenAnswer((_) async => Success(_extras(mfa: on, required: required).mfa!));

    testWidgets('exigida por la clínica: aviso, «Falta» y botón Activar', (tester) async {
      status(required: true);
      await _pump(tester, MfaSecurityPage(requiredByPolicy: true, repository: mfa));
      expect(find.text('Clínica Norte la exige'), findsOneWidget);
      expect(find.text('Desactivada'), findsOneWidget);
      expect(find.text('Falta'), findsOneWidget);
      expect(_button('Activar'), findsOneWidget);
    });

    testWidgets('activar en el teléfono: abrir la app, la clave y el código', (tester) async {
      status();
      await _pump(tester, MfaSecurityPage(repository: mfa));
      expect(find.textContaining('Ninguna de tus clínicas la exige'), findsOneWidget);
      await _tap(tester, _button('Activar'));
      expect(find.text('Paso 1 de 2'), findsOneWidget);
      expect(_button('Abrir mi app de autenticación'), findsOneWidget);
      expect(find.text('JBSW Y3DP EHPK 3PXP JBSW Y3DP EHPK 3PXP'), findsOneWidget);
      await _tap(tester, _button('Ya la agregué'));
      expect(find.text('Paso 2 de 2'), findsOneWidget);
      expect(_buttonOf(tester, 'Activar').reason, 'Faltan 6 dígitos');
      await tester.enterText(find.byType(EditableText).first, '1234');
      await tester.pump();
      expect(_buttonOf(tester, 'Activar').reason, 'Faltan 2 dígitos');
      await tester.enterText(_field('Nombre de este dispositivo (opcional)'), 'Mi teléfono');
      await tester.enterText(find.byType(EditableText).first, '123456');
      await tester.pumpAndSettle(const Duration(seconds: 1));
      verify(() => mfa.verifyTotp(code: '123456', deviceName: 'Mi teléfono')).called(1);
    });

    testWidgets('en ventana ancha muestra el código QR', (tester) async {
      status();
      await _pump(tester, MfaSecurityPage(repository: mfa), size: _wide);
      await _tap(tester, _button('Activar'));
      expect(find.textContaining('escanea este código'), findsOneWidget);
      expect(_button('Abrir mi app de autenticación'), findsNothing);
    });

    testWidgets('desactivar pide el código y advierte si la clínica la exige', (tester) async {
      status(on: true, required: true);
      await _pump(tester, MfaSecurityPage(repository: mfa));
      expect(find.text('Cumples'), findsOneWidget);
      await _tap(tester, _button('Desactivar'));
      expect(find.text('Clínica Norte la exige al personal'), findsOneWidget);
      expect(tester.widget<UiButton>(_button('Desactivar').last).onPressed, isNull);
      await tester.enterText(find.byType(EditableText).last, '654321');
      await tester.pump();
      await _tap(tester, _button('Desactivar').last);
      verify(() => mfa.disableTotp(code: '654321')).called(1);
    });
  });

  group('Apariencia, perfil profesional', () {
    testWidgets('elegir tema y color, y el idioma sólo en español', (tester) async {
      await _pump(tester, const AppearanceSettingsPage());
      await _tap(tester, find.text('Oscuro'));
      verify(() => _settings.setThemeMode(ThemeMode.dark)).called(1);
      await _tap(tester, find.text('Violeta'));
      verify(() => _settings.setColorPalette(ColorPalette.violet)).called(1);
      expect(find.text('Por ahora MediOps sólo está en español.'), findsOneWidget);
      expect(find.text('English'), findsNothing);
    });

    testWidgets('perfil profesional con el estado traducido', (tester) async {
      await _pump(tester, const ProfessionalInfoPage(), profile: _profile(doctor: true));
      expect(find.text('Verificada'), findsOneWidget);
      expect(find.text('12345678'), findsOneWidget);
      expect(find.text('VERIFIED'), findsNothing);
    });
  });

  group('Privacidad', () {
    late _Privacy repo;
    final consent = ConsentRecord(
      consentType: 'AVISO_PRIVACIDAD',
      version: '2026.1',
      acceptedAt: DateTime(2026, 11, 12, 10, 32),
      ipAddress: '10.0.0.1',
      mecanismo: 'APP_SCROLL_BUTTON',
    );
    PrivacyConfig config(String version) => PrivacyConfig(
      version: version,
      vigenteDesde: DateTime.utc(2026, 11, 1),
      exigeRenovacion: false,
      titulo: 'Aviso de privacidad',
    );

    setUp(() {
      repo = _Privacy();
      when(() => repo.getConsentHistory()).thenAnswer((_) async => Success([consent]));
    });

    testWidgets('aviso vigente aceptado y lo aceptado, sin IP', (tester) async {
      when(() => repo.getCurrentPrivacyConfig()).thenAnswer((_) async => Success(config('2026.1')));
      await _pump(tester, PrivacyHistoryPage(repository: repo));
      expect(find.text('Aceptaste el aviso vigente'), findsOneWidget);
      expect(find.text('Aviso de privacidad · versión 2026.1'), findsOneWidget);
      expect(find.text('Lo aceptaste el 12 nov 2026, 10:32 en la app'), findsOneWidget);
      expect(find.textContaining('10.0.0.1'), findsNothing);
    });

    testWidgets('con una versión nueva pide leerla y aceptarla', (tester) async {
      when(() => repo.getCurrentPrivacyConfig()).thenAnswer((_) async => Success(config('2026.2')));
      await _pump(tester, PrivacyHistoryPage(repository: repo));
      expect(find.text('Hay una versión nueva del aviso de privacidad'), findsOneWidget);
      expect(_button('Leer y aceptar'), findsOneWidget);
    });
  });

  group('Invitaciones', () {
    late _Invitations cubit;

    setUp(() {
      cubit = _Invitations();
      when(() => cubit.fetchMyInvitations()).thenAnswer((_) async {});
    });

    testWidgets('sin pendientes lo dice; el campo abre la invitación pegada', (tester) async {
      whenListen(
        cubit,
        const Stream<InvitationsState>.empty(),
        initialState: const MyInvitationsLoaded([]),
      );
      await _pump(tester, MyInvitationsPage(cubit: cubit));
      expect(find.text('No tienes invitaciones pendientes'), findsOneWidget);
      expect(_buttonOf(tester, 'Ver invitación').onPressed, isNull);
      await tester.enterText(
        _field('Enlace o código de la invitación'),
        'https://app.mediops.mx/#/invitaciones/abc123',
      );
      await tester.pump();
      await _tap(tester, _button('Ver invitación'));
      expect(find.text('Ir /invitaciones/abc123'), findsOneWidget);
    });

    testWidgets('lista las vigentes con clínica y área, sin códigos', (tester) async {
      whenListen(
        cubit,
        const Stream<InvitationsState>.empty(),
        initialState: MyInvitationsLoaded([
          Invitation(
            inviteId: 'inv-1',
            organizationId: 'org-1',
            organizationName: 'Clínica Norte',
            email: 'ana.lopez@example.com',
            governanceRole: 'MEMBER',
            operationalRole: 'NURSE',
            status: 'PENDING',
            expiresAt: DateTime.now().add(const Duration(days: 5)),
          ),
          Invitation(
            inviteId: 'inv-2',
            organizationId: 'org-2',
            organizationName: 'Clínica Vieja',
            email: 'ana.lopez@example.com',
            governanceRole: 'MEMBER',
            operationalRole: 'DOCTOR',
            status: 'PENDING',
            expiresAt: DateTime.now().subtract(const Duration(days: 1)),
          ),
        ]),
      );
      await _pump(tester, MyInvitationsPage(cubit: cubit));
      expect(find.text('Clínica Norte'), findsOneWidget);
      expect(find.text('Te invitan al área de Enfermería'), findsOneWidget);
      expect(find.text('Clínica Vieja'), findsNothing);
      expect(find.text('NURSE'), findsNothing);
    });
  });

  group('Selector de clínica', () {
    Future<void> open(
      WidgetTester tester,
      int count, {
      required ValueChanged<String> onChoose,
    }) async {
      final memberships = [for (var i = 1; i <= count; i++) _org('org-$i', 'Clínica $i')];
      await _pump(
        tester,
        Builder(
          builder: (context) => Center(
            child: UiButton(
              label: 'Abrir',
              onPressed: () => showUiSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => OrganizationChooserSheet(
                  memberships: memberships,
                  activeId: 'org-3',
                  onChoose: onChoose,
                  onAdd: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await _tap(tester, _button('Abrir'));
    }

    testWidgets('la clínica en uso va primero y sin buscador con pocas', (tester) async {
      String? chosen;
      await open(tester, 3, onChoose: (id) => chosen = id);
      expect(find.text('¿Con qué clínica trabajas?'), findsOneWidget);
      expect(find.text('En uso'), findsOneWidget);
      expect(find.byType(UiSearchField), findsNothing);
      final first = tester.getTopLeft(find.text('Clínica 3')).dy;
      expect(first, lessThan(tester.getTopLeft(find.text('Clínica 1')).dy));
      expect(_button('Agregar un consultorio'), findsOneWidget);
      await _tap(tester, find.text('Clínica 1'));
      expect(chosen, 'org-1');
    });

    testWidgets('con más de 6 aparece el buscador y filtra', (tester) async {
      await open(tester, 8, onChoose: (_) {});
      expect(find.byType(UiSearchField), findsOneWidget);
      await tester.enterText(find.byType(UiSearchField), 'clinica 7');
      await tester.pumpAndSettle();
      expect(find.text('Clínica 7'), findsOneWidget);
      expect(find.text('Clínica 2'), findsNothing);
    });
  });
}

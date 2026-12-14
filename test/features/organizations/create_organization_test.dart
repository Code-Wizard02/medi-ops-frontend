import 'dart:async';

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
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_state.dart';
import 'package:medi_ops_frontend/features/onboarding/presentation/cubits/onboarding_cubit.dart';
import 'package:medi_ops_frontend/features/onboarding/presentation/cubits/onboarding_state.dart';
import 'package:medi_ops_frontend/features/organizations/application/use_cases/create_organization.dart';
import 'package:medi_ops_frontend/features/organizations/application/use_cases/get_active_organization_id.dart';
import 'package:medi_ops_frontend/features/organizations/application/use_cases/get_organization.dart';
import 'package:medi_ops_frontend/features/organizations/application/use_cases/set_active_organization.dart';
import 'package:medi_ops_frontend/features/organizations/domain/entities/organization.dart';
import 'package:medi_ops_frontend/features/organizations/domain/errors/organization_failure.dart';
import 'package:medi_ops_frontend/features/organizations/domain/repositories/organization_repository.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_cubit.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/pages/create_organization_page.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/state/clinic_created.dart';
import 'package:medi_ops_frontend/l10n/app_localizations.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Settings extends MockCubit<SettingsState> implements SettingsCubit {}

class _Onboarding extends MockCubit<OnboardingState> implements OnboardingCubit {}

class _Repo extends Mock implements OrganizationRepository {}

const _phone = Size(412, 915);
const _wide = Size(1440, 900);

late _Auth _auth;
late _Onboarding _onboarding;
late _Repo _repo;
late StreamController<OnboardingState> _onboardingStates;

final _created = Organization(id: 'org-1', name: 'Clínica del Valle', createdAt: DateTime(2026));

void _stubCreate(AppResult<Organization> result) => when(
  () => _repo.createOrganization(
    name: any(named: 'name'),
    type: any(named: 'type'),
    operationalRole: any(named: 'operationalRole'),
    timeZone: any(named: 'timeZone'),
    licenseNumber: any(named: 'licenseNumber'),
    specialty: any(named: 'specialty'),
    subspecialties: any(named: 'subspecialties'),
    phoneNumber: any(named: 'phoneNumber'),
    bio: any(named: 'bio'),
    city: any(named: 'city'),
    inDirectory: any(named: 'inDirectory'),
    idempotencyKey: any(named: 'idempotencyKey'),
  ),
).thenAnswer((_) async => result);

Future<void> _pump(WidgetTester tester, {Size size = _phone, bool hasProfile = false}) async {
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
  final router = GoRouter(
    initialLocation: '/crear',
    routes: [
      GoRoute(
        path: '/crear',
        builder: (_, _) => CreateOrganizationPage(
          hasDoctorProfile: hasProfile,
          timeZoneOffset: const Duration(hours: -6),
        ),
      ),
      GoRoute(path: '/onboarding/route-selection', builder: (_, _) => const Text('elegir ruta')),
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
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Future<void> _fill(WidgetTester tester, String label, String value) async {
  final field = find.ancestor(of: find.text(label), matching: find.byType(UiField));
  await tester.ensureVisible(field);
  await tester.enterText(find.descendant(of: field, matching: find.byType(TextField)), value);
  await tester.pump();
}

void main() {
  setUp(() {
    _auth = _Auth();
    _onboarding = _Onboarding();
    _repo = _Repo();
    _onboardingStates = StreamController<OnboardingState>.broadcast();
    when(() => _auth.state).thenReturn(const Unauthenticated());
    when(() => _auth.initialize()).thenAnswer((_) async {});
    whenListen(_onboarding, _onboardingStates.stream, initialState: const OnboardingInitial());
    // El servidor ya dejó el alta completa: avanzar el paso falla y aun así se sigue.
    when(
      () => _onboarding.advanceStep(
        expectedStep: any(named: 'expectedStep'),
        nextStep: any(named: 'nextStep'),
      ),
    ).thenAnswer((_) async => _onboardingStates.add(const OnboardingFailureState('ya completo')));
    when(() => _repo.setActiveOrganization(any())).thenAnswer((_) async => const Success(null));
    _stubCreate(Success(_created));
    serviceLocator
      ..registerFactory<OrganizationsCubit>(
        () => OrganizationsCubit(
          createOrganizationUseCase: CreateOrganization(_repo),
          getActiveOrganizationIdUseCase: GetActiveOrganizationId(_repo),
          setActiveOrganizationUseCase: SetActiveOrganization(_repo),
          getOrganizationUseCase: GetOrganization(_repo),
        ),
      )
      ..registerFactory<OnboardingCubit>(() => _onboarding);
    clinicJustCreated.value = null;
  });
  tearDown(() async {
    await serviceLocator.reset();
    await _onboardingStates.close();
  });

  test('zona horaria según el dispositivo y teléfono en E.164', () {
    expect(guessClinicTimeZone(const Duration(hours: -6)), 'America/Mexico_City');
    expect(guessClinicTimeZone(const Duration(hours: -5)), 'America/Cancun');
    expect(guessClinicTimeZone(const Duration(hours: -8)), 'America/Tijuana');
    expect(professionalPhone(''), isNull);
    expect(professionalPhone('33 1234 5678'), '+523312345678');
    expect(professionalPhone('+52 33 1234 5678'), '+523312345678');
  });

  testWidgets('sólo administra: dos pasos y crea con ciudad y directorio', (tester) async {
    await _pump(tester);
    expect(find.text('Paso 1 de 3'), findsOneWidget);
    expect(find.text('Tu clínica'), findsOneWidget);
    await _tapText(tester, 'Continuar');
    expect(find.text('Escribe al menos 3 letras.'), findsOneWidget);
    await _fill(tester, 'Nombre', 'Clínica del Valle');
    await _fill(tester, 'Ciudad (opcional)', 'Guadalajara');
    await _tapText(tester, 'Centro médico');
    await _tapText(tester, 'Continuar');

    expect(find.text('Paso 2 de 3'), findsOneWidget);
    expect(find.text('¿Vas a atender pacientes?'), findsOneWidget);
    await _tapText(tester, 'Continuar');
    expect(find.text('Paso 2 de 3'), findsOneWidget, reason: 'sin elegir no avanza');
    await _tapText(tester, 'No, sólo administro');
    expect(find.text('Paso 2 de 2'), findsOneWidget);
    expect(find.textContaining('Administrar no da acceso'), findsOneWidget);
    // El botón sigue cargando mientras la sesión se recarga: no se espera a que se asiente.
    await tester.tap(find.text('Crear clínica'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    verify(
      () => _repo.createOrganization(
        name: 'Clínica del Valle',
        type: 'MEDICAL_CENTER',
        operationalRole: 'NONE',
        timeZone: 'America/Mexico_City',
        licenseNumber: null,
        specialty: null,
        subspecialties: null,
        phoneNumber: null,
        bio: null,
        city: 'Guadalajara',
        inDirectory: true,
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).called(1);
    verify(() => _repo.setActiveOrganization('org-1')).called(1);
    verify(() => _auth.initialize()).called(1);
    expect(clinicJustCreated.value, 'Clínica del Valle');
    expect(createdClinics['org-1'], (inDirectory: true, city: 'Guadalajara'));
  });

  testWidgets('atiende: pide su perfil y pone la cédula repetida en su campo', (tester) async {
    _stubCreate(
      const FailureResult(ConflictOrganizationFailure('ya existe', code: 'CEDULA_YA_REGISTRADA')),
    );
    await _pump(tester);
    await _fill(tester, 'Nombre', 'Clínica del Valle');
    await _tapText(tester, 'Aparecer en el directorio');
    await tester.tap(find.byType(UiSwitch));
    await tester.pumpAndSettle();
    await _tapText(tester, 'Continuar');
    await _tapText(tester, 'Sí, también atiendo');
    await _tapText(tester, 'Continuar');
    expect(find.text('Paso 3 de 3'), findsOneWidget);
    expect(find.text('Tu perfil médico'), findsOneWidget);
    await _tapText(tester, 'Crear clínica');
    expect(find.text('De 6 a 12 letras o números, sin espacios.'), findsOneWidget);
    expect(find.text('Escribe tu especialidad.'), findsOneWidget);
    await _fill(tester, 'Cédula profesional', '1234567');
    await _fill(tester, 'Especialidad', 'Medicina familiar');
    await _fill(tester, 'Teléfono profesional (opcional)', '33 1234 5678');
    await _tapText(tester, 'Crear clínica');

    verify(
      () => _repo.createOrganization(
        name: 'Clínica del Valle',
        type: 'CLINIC',
        operationalRole: 'DOCTOR',
        timeZone: 'America/Mexico_City',
        licenseNumber: '1234567',
        specialty: 'Medicina familiar',
        subspecialties: null,
        phoneNumber: '+523312345678',
        bio: '',
        city: '',
        inDirectory: false,
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).called(1);
    expect(find.textContaining('Esta cédula ya está registrada en MediOps'), findsOneWidget);
    expect(find.text('Crear clínica'), findsOneWidget);
    verifyNever(() => _repo.setActiveOrganization(any()));
  });

  testWidgets('con perfil médico no lo vuelve a pedir', (tester) async {
    await _pump(tester, hasProfile: true);
    expect(find.text('Paso 1 de 2'), findsOneWidget);
    await _fill(tester, 'Nombre', 'Clínica del Valle');
    await _tapText(tester, 'Continuar');
    await _tapText(tester, 'Sí, también atiendo');
    expect(find.text('Paso 2 de 2'), findsOneWidget);
    expect(find.text('Crear clínica'), findsOneWidget);
  });

  testWidgets('en ventana ancha: zona horaria en una hoja y atrás regresa', (tester) async {
    await _pump(tester, size: _wide);
    expect(find.text('Centro · Ciudad de México'), findsOneWidget);
    await _tapText(tester, 'Centro · Ciudad de México');
    await _tapText(tester, 'Sureste · Cancún');
    expect(find.text('Sureste · Cancún'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.text('elegir ruta'), findsOneWidget);
  });
}

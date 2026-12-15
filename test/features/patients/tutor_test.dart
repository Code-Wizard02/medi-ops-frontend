import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/core/errors/failure.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/auth_session.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/user.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_state.dart';
import 'package:medi_ops_frontend/features/clinical/infrastructure/clinical_repository.dart';
import 'package:medi_ops_frontend/features/clinical/presentation/pages/represented_clinical_page.dart';
import 'package:medi_ops_frontend/features/home/presentation/components/subject_home.dart';
import 'package:medi_ops_frontend/features/panic/domain/panic_models.dart';
import 'package:medi_ops_frontend/features/panic/infrastructure/panic_repository.dart';
import 'package:medi_ops_frontend/features/panic/presentation/components/panic_section.dart';
import 'package:medi_ops_frontend/features/patients/domain/patient_models.dart';
import 'package:medi_ops_frontend/features/patients/infrastructure/patients_repository.dart';
import 'package:medi_ops_frontend/features/patients/presentation/components/represented_widgets.dart';
import 'package:medi_ops_frontend/features/patients/presentation/pages/represented_page.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/user_profile.dart';
import 'package:medi_ops_frontend/features/scheduling/domain/scheduling_models.dart';
import 'package:medi_ops_frontend/features/scheduling/infrastructure/scheduling_repository.dart';
import 'package:medi_ops_frontend/features/scheduling/presentation/pages/my_appointments_page.dart';
import 'package:medi_ops_frontend/l10n/app_localizations.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Patients extends Mock implements PatientsRepository {}

class _Scheduling extends Mock implements SchedulingRepository {}

class _Panic extends Mock implements PanicRepository {}

class _Clinical extends Mock implements ClinicalRepository {}

class _Fail extends Failure {
  const _Fail() : super('Sin expediente');
}

const _phone = Size(412, 915);
final _now = DateTime(2026, 11, 27, 10);

late _Auth _auth;
late _Patients _patients;
late _Scheduling _scheduling;
late _Panic _panic;

Guardian _guardian(String id, String name, String relation, List<String> actions) =>
    Guardian.fromJson({
      'patientId': id,
      'guardianUserId': 'u9',
      'guardianName': 'QA Tutor',
      'guardianEmail': 'tutor@correo.com',
      'patientName': name,
      'relationType': relation,
      'status': 'ACTIVE',
      'enabledActions': actions,
      'since': '2025-03-10T00:00:00Z',
      if (relation == 'TUTOR_LEGAL') 'validUntil': '2026-12-31',
    });

final _mateo = _guardian('p1', 'Mateo Expediente', 'PADRE_MADRE', const [
  'viewAppointments',
  'manageAppointments',
  'viewHistory',
  'viewPrescriptions',
  'approveDoctorAccess',
  'recordVitals',
  'raisePanicAlert',
]);
final _ana = _guardian('p2', 'Ana Expediente', 'TUTOR_LEGAL', const [
  'viewAppointments',
  'viewHistory',
  'raisePanicAlert',
]);
final _lucia = _guardian('p3', 'Lucía Hernández', 'CONYUGE', const ['viewAppointments']);
final _mario = _guardian('p4', 'Mario Demo', 'HIJO_HIJA', const ['raisePanicAlert']);

Appointment _appt(String id, String patient, String date, String time) => Appointment(
  appointmentId: id,
  organizationId: 'o1',
  patientId: patient,
  patientName: '',
  doctorUserId: 'd1',
  doctorName: 'QA Medico1',
  serviceId: 's1',
  serviceName: 'Consulta presencial',
  date: date,
  time: time,
  durationMin: 30,
  modality: 'PRESENCIAL',
  status: 'CONFIRMED',
  organizationName: 'Clínica E3',
);

final _agenda = [
  RepresentedAppointments('p1', 'Mateo Expediente', true, [
    _appt('m1', 'p1', '2026-12-07', '09:30'),
  ]),
  RepresentedAppointments('p2', 'Ana Expediente', false, [
    _appt('a1', 'p2', '2026-11-30', '15:30'),
  ]),
  RepresentedAppointments('p3', 'Lucía Hernández', false, const []),
];

PanicAlert _alert({String requester = 'PATIENT', String? by}) => PanicAlert.fromJson({
  'alertId': 'al1',
  'patientId': 'p2',
  'organizationId': 'o1',
  'organizationName': 'Clínica E3',
  'status': 'OPEN',
  'createdAt': DateTime(2026, 11, 27, 9, 33).toUtc().toIso8601String(),
  'requester': requester,
  'requestedByName': ?by,
  'retries': 1,
});

SubjectPanic _subject(String id, String name, {List<PanicAlert> alerts = const []}) => SubjectPanic(
  patientId: id,
  patientName: name,
  canRaise: true,
  organizations: const [('o1', 'Clínica E3')],
  alerts: alerts,
  windowMinutes: 10,
  disclaimer: panicDisclaimer,
);

Authenticated _tutor() {
  const user = User(id: 'u9', email: 'tutor@correo.com', status: 'ACTIVE');
  return Authenticated(
    AuthSession(
      user: user,
      accessToken: 't',
      idToken: 'i',
      refreshToken: 'r',
      expiresAt: DateTime(2099),
    ),
    const UserProfile(
      id: 'u9',
      email: 'tutor@correo.com',
      status: UserProfileStatus.active,
      displayName: 'QA Tutor',
    ),
  );
}

Future<void> _pump(WidgetTester tester, Widget child, {Size size = _phone}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  when(() => _auth.state).thenReturn(_tutor());
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(body: child),
      ),
      GoRoute(
        path: '/citas',
        builder: (_, _) => const Scaffold(body: Text('citas')),
        routes: [
          GoRoute(
            path: 'agendar',
            builder: (_, state) => Scaffold(body: Text('agendar ${state.uri.query}')),
          ),
        ],
      ),
      GoRoute(
        path: '/profile/represented/:id',
        builder: (_, state) =>
            Scaffold(body: Text('representado ${state.pathParameters['id']} ${state.uri.query}')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    BlocProvider<AuthCubit>.value(
      value: _auth,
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

void main() {
  setUp(() {
    _auth = _Auth();
    _patients = _Patients();
    _scheduling = _Scheduling();
    _panic = _Panic();
    serviceLocator
      ..registerSingleton<PatientsRepository>(_patients)
      ..registerSingleton<SchedulingRepository>(_scheduling)
      ..registerSingleton<PanicRepository>(_panic)
      ..registerSingleton<ClinicalRepository>(_Clinical());
    when(
      () => _patients.represented(),
    ).thenAnswer((_) async => Success([_mateo, _ana, _lucia, _mario]));
  });

  tearDown(() => serviceLocator.reset());

  group('Lo que puede hacer', () {
    test('en una frase y con su relación', () {
      expect(
        guardianSentence(_mateo),
        'Puedes ver y agendar sus citas, ver su expediente y recetas, decidir qué médicos '
        'lo ven y pedir ayuda.',
      );
      expect(guardianSentence(_ana), 'Puedes ver sus citas, ver su expediente y pedir ayuda.');
      expect(guardianSentence(_lucia), 'Puedes ver sus citas.');
      expect(
        guardianSentence(_guardian('p5', 'X', 'OTRO', const [])),
        'Aún no puedes hacer nada por esta persona.',
      );
      expect(guardianMeta(_mateo), 'Padre o madre · desde mar 2025');
      expect(guardianMeta(_ana), 'Tutor legal · desde mar 2025 · hasta el 31 dic 2026');
    });

    test('las pestañas salen de los permisos', () {
      expect(representedTabs(_mateo), [
        RepresentedTab.citas,
        RepresentedTab.notas,
        RepresentedTab.signos,
        RepresentedTab.recetas,
        RepresentedTab.acceso,
        RepresentedTab.ayuda,
      ]);
      expect(representedTabs(_ana), [
        RepresentedTab.citas,
        RepresentedTab.notas,
        RepresentedTab.signos,
        RepresentedTab.ayuda,
      ]);
      expect(representedTabs(_mario), [RepresentedTab.ayuda]);
      expect(representedPath('p2', RepresentedTab.ayuda), '/profile/represented/p2?ver=ayuda');
    });
  });

  group('Inicio del tutor', () {
    SubjectHomeData data({Map<String, SubjectPanic> panics = const {}}) => SubjectHomeData(
      represented: _agenda,
      guardians: [_mateo, _ana, _lucia, _mario],
      panics: panics,
      pendingAccesses: const {'p1': 1},
    );

    testWidgets('sus citas, quienes representa y pedir ayuda arriba', (tester) async {
      await _pump(
        tester,
        SubjectHome(load: () async => data(), loadExtras: (d) async => d, now: () => _now),
      );
      expect(find.text('Hola, QA Tutor'), findsOneWidget);
      expect(find.text('Representas a 4 personas.'), findsOneWidget);
      expect(find.text('¿Alguien necesita ayuda?'), findsOneWidget);
      expect(find.text('Próximas citas'), findsOneWidget);
      // Por fecha: primero la de Ana (30 nov), luego la de Mateo (7 dic).
      final ana = tester.getTopLeft(find.text('Para Ana')).dy;
      final mateo = tester.getTopLeft(find.text('Para Mateo')).dy;
      expect(ana, lessThan(mateo));
      expect(find.text('Lucía Hernández no tiene citas próximas.'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Mario Demo'), 200);
      expect(find.text('Quienes representas'), findsOneWidget);
      expect(find.text('1 por decidir'), findsOneWidget);
      expect(find.text('Cita el 7 dic 2026, 09:30'), findsOneWidget);
      expect(find.text('Puedes pedir ayuda.'), findsOneWidget);
      // Sin expediente propio no hay «Tu expediente» ni «Tus clínicas».
      expect(find.text('Tu expediente'), findsNothing);
      expect(find.text('Tus clínicas'), findsNothing);
    });

    testWidgets('una alerta abierta dice quién la pidió y lleva a su página', (tester) async {
      final panics = {
        'p2': _subject('p2', 'Ana Expediente', alerts: [_alert()]),
      };
      await _pump(
        tester,
        SubjectHome(
          load: () async => data(panics: panics),
          loadExtras: (d) async => d,
          now: () => _now,
        ),
      );
      expect(find.text('Ana pidió ayuda'), findsOneWidget);
      expect(find.text('Enviada'), findsOneWidget);
      expect(find.text('Nadie la ha visto aún'), findsOneWidget);
      await tester.tap(find.widgetWithText(UiButton, 'Ver'));
      await tester.pumpAndSettle();
      expect(find.text('representado p2 ver=ayuda'), findsOneWidget);
    });

    testWidgets('pedir ayuda pregunta por quién; sólo quien tiene el permiso', (tester) async {
      when(
        () => _panic.forSubject(patientId: any(named: 'patientId')),
      ).thenAnswer((_) async => Success(_subject('p2', 'Ana Expediente')));
      when(
        () => _panic.raise(
          any(),
          message: any(named: 'message'),
          patientId: any(named: 'patientId'),
        ),
      ).thenAnswer(
        (_) async => Success(
          RaiseOutcome(
            alert: _alert(requester: 'GUARDIAN', by: 'QA Tutor'),
            created: true,
            windowMinutes: 10,
            disclaimer: panicDisclaimer,
          ),
        ),
      );
      await _pump(
        tester,
        SubjectHome(load: () async => data(), loadExtras: (d) async => d, now: () => _now),
      );
      await tester.tap(find.widgetWithText(UiButton, 'Pedir ayuda'));
      await tester.pumpAndSettle();
      expect(find.text('¿Por quién pides ayuda?'), findsOneWidget);
      // Lucía sólo ve citas: no aparece.
      expect(find.widgetWithText(PersonOption, 'Lucía Hernández'), findsNothing);
      expect(find.widgetWithText(PersonOption, 'Mario Demo'), findsOneWidget);
      await tester.tap(find.widgetWithText(PersonOption, 'Ana Expediente'));
      await tester.pump();
      await tester.tap(find.text('Seguir'));
      await tester.pumpAndSettle();
      expect(find.text('¿Pedir ayuda por Ana?'), findsOneWidget);
      await tester.tap(find.text('Enviar alerta'));
      await tester.pumpAndSettle();
      verify(() => _panic.raise('o1', message: '', patientId: 'p2')).called(1);
      expect(find.text('Avisamos a la clínica de Ana'), findsOneWidget);
    });
  });

  group('Alerta repetida de un representado', () {
    Future<void> raiseDuplicate(WidgetTester tester, PanicAlert alert) async {
      when(
        () => _panic.forSubject(patientId: any(named: 'patientId')),
      ).thenAnswer((_) async => Success(_subject('p2', 'Ana Expediente')));
      when(
        () => _panic.raise(
          any(),
          message: any(named: 'message'),
          patientId: any(named: 'patientId'),
        ),
      ).thenAnswer(
        (_) async => Success(
          RaiseOutcome(
            alert: alert,
            created: false,
            windowMinutes: 10,
            disclaimer: panicDisclaimer,
          ),
        ),
      );
      await _pump(
        tester,
        SingleChildScrollView(
          child: PanicSection(patientId: 'p2', now: _now),
        ),
      );
      await tester.tap(find.text('Pedir ayuda por Ana'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar alerta'));
      await tester.pumpAndSettle();
    }

    testWidgets('si la pidió la paciente, lo dice', (tester) async {
      await raiseDuplicate(tester, _alert());
      expect(find.text('Ya había una alerta para Ana'), findsOneWidget);
      expect(find.text('Ya habías pedido ayuda'), findsNothing);
      expect(find.textContaining('Ana pidió ayuda'), findsOneWidget);
      expect(find.text('Hoy a las 09:33 · la pidió Ana · 2 intentos'), findsOneWidget);
    });

    testWidgets('si la pediste tú, también', (tester) async {
      await raiseDuplicate(tester, _alert(requester: 'GUARDIAN', by: 'QA Tutor'));
      expect(find.text('Ya había una alerta para Ana'), findsOneWidget);
      expect(find.textContaining('Pediste ayuda por Ana'), findsOneWidget);
      expect(find.text('Hoy a las 09:33 · la pediste tú · 2 intentos'), findsOneWidget);
    });
  });

  group('Quienes representas', () {
    testWidgets('cada persona con lo que puedes hacer', (tester) async {
      await _pump(tester, const RepresentedPage());
      expect(find.text('Quienes representas'), findsOneWidget);
      expect(find.text('Puedes ver sus citas, ver su expediente y pedir ayuda.'), findsOneWidget);
      expect(find.text('Tutor legal · desde mar 2025 · hasta el 31 dic 2026'), findsOneWidget);
      await tester.tap(find.text('Ana Expediente'));
      await tester.pumpAndSettle();
      expect(find.text('representado p2 '), findsOneWidget);
    });

    testWidgets('sin nadie lo explica', (tester) async {
      when(() => _patients.represented()).thenAnswer((_) async => const Success([]));
      await _pump(tester, const RepresentedPage());
      expect(find.text('Aún no representas a nadie'), findsOneWidget);
    });
  });

  group('Página del representado', () {
    testWidgets('sólo las pestañas que permite la clínica', (tester) async {
      when(
        () => _scheduling.subjectAppointments(
          patientId: any(named: 'patientId'),
          past: any(named: 'past'),
          nextToken: any(named: 'nextToken'),
        ),
      ).thenAnswer(
        (_) async => Success(
          SubjectAppointments(
            patientName: 'Ana Expediente',
            appointments: [_appt('a1', 'p2', '2026-11-30', '15:30')],
            organizations: const [('o1', 'Clínica E3')],
          ),
        ),
      );
      when(
        () => _panic.forSubject(patientId: any(named: 'patientId')),
      ).thenAnswer((_) async => Success(_subject('p2', 'Ana Expediente', alerts: [_alert()])));
      await _pump(tester, RepresentedClinicalPage(patientId: 'p2', guardian: _ana, now: _now));
      expect(find.text('Ana Expediente'), findsOneWidget);
      expect(find.text('Tutor legal · Clínica E3'), findsOneWidget);
      for (final t in ['Citas', 'Notas', 'Signos', 'Ayuda']) {
        expect(find.text(t), findsOneWidget);
      }
      expect(find.text('Recetas'), findsNothing);
      expect(find.text('Acceso'), findsNothing);
      // Ve sus citas pero no puede agendar.
      expect(find.text('Agendar'), findsNothing);
      expect(find.text('15:30 · Consulta presencial'), findsOneWidget);
      // La alerta abierta va arriba de las otras pestañas.
      expect(find.text('Ana pidió ayuda a las 09:33'), findsOneWidget);

      await tester.tap(find.text('Qué puedo hacer'));
      await tester.pumpAndSettle();
      expect(find.text('Qué puedes hacer por Ana'), findsOneWidget);
      expect(find.text('No puedes'), findsOneWidget);
      expect(find.text('Agendar, cambiar o cancelar sus citas'), findsOneWidget);
    });

    testWidgets('sin la representación a mano la pide; con una sola sección no hay pestañas', (
      tester,
    ) async {
      when(
        () => _panic.forSubject(patientId: any(named: 'patientId')),
      ).thenAnswer((_) async => Success(_subject('p4', 'Mario Demo')));
      await _pump(tester, RepresentedClinicalPage(patientId: 'p4', now: _now));
      verify(() => _patients.represented()).called(1);
      expect(find.text('Mario Demo'), findsOneWidget);
      expect(find.text('Ayuda'), findsNothing);
      expect(find.text('Botón de pánico de Mario'), findsOneWidget);
      expect(find.text('Pedir ayuda por Mario'), findsOneWidget);
    });

    testWidgets('si ya no lo representa, lo dice', (tester) async {
      await _pump(tester, RepresentedClinicalPage(patientId: 'p9', now: _now));
      expect(find.text('Ya no representas a esta persona'), findsOneWidget);
    });
  });

  group('Citas del tutor', () {
    setUp(() {
      when(
        () => _scheduling.subjectAppointments(
          patientId: any(named: 'patientId'),
          past: any(named: 'past'),
          nextToken: any(named: 'nextToken'),
        ),
      ).thenAnswer((_) async => const FailureResult(_Fail()));
      when(() => _scheduling.guardianAgenda()).thenAnswer((_) async => Success(_agenda));
    });

    testWidgets('una sola lista; quien no tiene citas, en una línea', (tester) async {
      await _pump(tester, MyAppointmentsPage(now: _now));
      expect(find.text('De quienes representas.'), findsOneWidget);
      expect(find.text('Para Ana'), findsOneWidget);
      expect(find.text('Para Mateo'), findsOneWidget);
      expect(find.text('Lucía Hernández no tiene citas próximas.'), findsOneWidget);
      expect(find.text('Sin citas próximas.'), findsNothing);
    });

    testWidgets('agendar pregunta para quién y explica a quién no', (tester) async {
      await _pump(tester, MyAppointmentsPage(now: _now));
      await tester.tap(find.widgetWithText(UiButton, 'Agendar'));
      await tester.pumpAndSettle();
      expect(find.text('¿Para quién es la cita?'), findsOneWidget);
      expect(find.text('Padre o madre'), findsOneWidget);
      expect(find.text('Sólo puedes ver sus citas'), findsNWidgets(2));
      await tester.tap(find.text('Seguir'));
      await tester.pumpAndSettle();
      expect(find.text('agendar para=p1'), findsOneWidget);
    });
  });
}

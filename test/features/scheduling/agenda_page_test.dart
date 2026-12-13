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
import 'package:medi_ops_frontend/features/notifications/infrastructure/notifications_repository.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_cubit.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_state.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/organization_context.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/user_profile.dart';
import 'package:medi_ops_frontend/features/scheduling/domain/scheduling_models.dart';
import 'package:medi_ops_frontend/features/scheduling/infrastructure/scheduling_repository.dart';
import 'package:medi_ops_frontend/features/scheduling/presentation/components/appointment_detail.dart';
import 'package:medi_ops_frontend/features/scheduling/presentation/components/scheduling_widgets.dart';
import 'package:medi_ops_frontend/features/scheduling/presentation/pages/agenda_page.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Orgs extends MockCubit<OrganizationsState> implements OrganizationsCubit {}

class _Repo extends Mock implements SchedulingRepository {}

class _Notifications extends Mock implements NotificationsRepository {}

class _Fail extends Failure {
  const _Fail() : super('sin conexión');
}

const _phone = Size(412, 915);
const _small = Size(360, 780);
const _wide = Size(1440, 900);

/// Viernes 27 de noviembre de 2026, 14:50.
DateTime _at(int h, int m) => DateTime(2026, 11, 27, h, m);

Appointment _appt(
  String id,
  String time,
  String status,
  String patient, {
  String date = '2026-11-27',
  String modality = 'PRESENCIAL',
  String doctor = 'u-doc',
}) {
  final d = DateTime.parse(date);
  final start = DateTime(
    d.year,
    d.month,
    d.day,
    int.parse(time.substring(0, 2)),
    int.parse(time.substring(3)),
  );
  return Appointment(
    appointmentId: id,
    organizationId: 'org',
    patientId: 'p-$id',
    patientName: patient,
    doctorUserId: doctor,
    doctorName: 'QA Medico1',
    serviceId: 's',
    serviceName: 'Consulta presencial',
    date: date,
    time: time,
    durationMin: 30,
    modality: modality,
    status: status,
    start: start,
    end: start.add(const Duration(minutes: 30)),
    reason: 'Dolor de cabeza',
  );
}

final _today = [
  _appt('a', '09:30', 'ATTENDED', 'Mario Demo'),
  _appt('b', '10:00', 'NO_SHOW', 'Lucía Ramos Prieto'),
  _appt('c', '14:30', 'IN_ROOM', 'Ana Expediente'),
  _appt('d', '15:00', 'CONFIRMED', 'Jorge Salinas Vega'),
  _appt('e', '16:30', 'SCHEDULED', 'Mario Demo'),
  _appt('f', '17:30', 'CANCELLED', 'Sofía Ortega Lima'),
];

const _windows = [('09:00', '14:00'), ('15:00', '19:00')];

/// La semana que empieza en [from]; la del 23 al 29 de noviembre trae las citas de prueba:
/// sábado y domingo sin atención, jueves sin citas.
Agenda _week({
  String from = '2026-11-23',
  List<Appointment>? today,
  List<AvailabilityException> blocks = const [],
}) {
  final monday = DateTime.parse(from);
  return Agenda('America/Mexico_City', [
    for (var i = 0; i < 7; i++)
      () {
        final date = isoDay(monday.add(Duration(days: i)));
        return AgendaDay(
          date,
          i < 5 ? _windows : const [],
          date == '2026-11-27' ? blocks : const [],
          switch (date) {
            '2026-11-23' => [_appt('m1', '10:00', 'ATTENDED', 'Rosa', date: date)],
            '2026-11-27' => today ?? _today,
            _ => const <Appointment>[],
          },
        );
      }(),
  ]);
}

Authenticated _session({bool manages = false, String role = 'DOCTOR'}) {
  // Quien no es médico tiene otro usuario.
  final id = role == 'DOCTOR' ? 'u-doc' : 'u-rec';
  final user = User(id: id, email: 'm@example.com', status: 'ACTIVE', displayName: 'QA');
  return Authenticated(
    AuthSession(
      user: user,
      accessToken: 't',
      idToken: 'i',
      refreshToken: 'r',
      expiresAt: DateTime(2099),
    ),
    UserProfile(
      id: id,
      email: 'm@example.com',
      status: UserProfileStatus.active,
      displayName: 'QA',
      memberships: [
        OrganizationContext(
          organizationId: 'org',
          name: 'Clínica E3',
          type: 'CLINIC',
          status: 'ACTIVE',
          timeZone: 'America/Mexico_City',
          governanceRole: 'MEMBER',
          operationalRole: role,
          effectiveCapabilities: [if (manages) SchedulingCaps.manage],
        ),
      ],
    ),
  );
}

late _Repo _repo;

Future<void> _pump(
  WidgetTester tester, {
  Size size = _phone,
  bool dark = false,
  DateTime? now,
  bool manages = false,
  String role = 'DOCTOR',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final clock = now ?? _at(14, 50);
  final auth = _Auth();
  whenListen(
    auth,
    const Stream<AuthState>.empty(),
    initialState: _session(manages: manages, role: role),
  );
  final orgs = _Orgs();
  whenListen(
    orgs,
    const Stream<OrganizationsState>.empty(),
    initialState: const ActiveOrganizationLoaded('org'),
  );
  final router = GoRouter(
    initialLocation: '/agenda',
    routes: [
      GoRoute(
        path: '/agenda',
        builder: (context, state) => Scaffold(body: AgendaPage(now: () => clock)),
        routes: [
          GoRoute(
            path: 'cita/:appointmentId',
            builder: (context, state) => Scaffold(
              body: AppointmentPage(
                appointmentId: state.pathParameters['appointmentId']!,
                args: state.extra as AppointmentRouteArgs?,
              ),
            ),
          ),
          GoRoute(
            path: 'disponibilidad',
            builder: (context, state) => const Scaffold(body: Text('Pantalla del horario')),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<AuthCubit>.value(value: auth),
        BlocProvider<OrganizationsCubit>.value(value: orgs),
      ],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: buildUiTheme(dark ? UiTheme.dark : UiTheme.light),
        locale: const Locale('es'),
        localizationsDelegates: const [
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

void _stubAgenda(Agenda Function(String from) build) {
  when(
    () => _repo.agenda(any(), any(), any(), any()),
  ).thenAnswer((i) async => Success(build(i.positionalArguments[2] as String)));
}

void main() {
  setUpAll(() => registerFallbackValue(const Duration()));

  setUp(() {
    _repo = _Repo();
    final notifications = _Notifications();
    serviceLocator
      ..registerSingleton<SchedulingRepository>(_repo)
      ..registerSingleton<NotificationsRepository>(notifications);
    when(
      () => notifications.listStaffAppointmentNotifications(any(), any()),
    ).thenAnswer((_) async => const FailureResult(_Fail()));
    when(() => _repo.catalog(any())).thenAnswer(
      (_) async => const Success(
        SchedulingCatalog(
          organizationId: 'org',
          organizationName: 'Clínica E3',
          timezone: 'America/Mexico_City',
          confirmation: 'AUTOMATICA',
          services: [],
          doctors: [Doctor('u-doc', 'QA Medico1'), Doctor('u-otro', 'Dra. Laura López')],
        ),
      ),
    );
    _stubAgenda((from) => _week(from: from));
    when(() => _repo.appointment(any(), any())).thenAnswer((i) async {
      final id = i.positionalArguments[1] as String;
      return Success(_today.firstWhere((a) => a.appointmentId == id));
    });
    when(() => _repo.events(any(), any())).thenAnswer((_) async => const Success([]));
  });

  tearDown(() => serviceLocator.reset());

  group('reglas de la cita', () {
    const doctor = AppointmentPermissions(manages: false, isOwnDoctor: true);
    const desk = AppointmentPermissions(manages: true, isOwnDoctor: false);

    test('el siguiente paso sigue el estado', () {
      expect(nextStep(_today[4], doctor)?.action, 'CONFIRM');
      expect(nextStep(_today[3], doctor)?.action, 'CHECK_IN');
      expect(nextStep(_today[2], doctor)?.action, 'ATTEND');
      expect(nextStep(_today[0], doctor), isNull);
      // Recepción pasa a sala pero no atiende.
      expect(nextStep(_today[2], desk), isNull);
    });

    test('pasar a sala se admite desde una hora antes', () {
      final step = nextStep(_today[3], doctor)!;
      expect(step.availableAt(_at(13, 59)), isFalse);
      expect(step.availableAt(_at(14, 0)), isTrue);
    });

    test('la videoconsulta se atiende sin pasar a sala', () {
      final video = _appt('v', '16:00', 'CONFIRMED', 'Mario', modality: 'VIDEOCONSULTA');
      expect(nextStep(video, doctor)?.action, 'ATTEND');
    });

    test('no asistió sólo desde la hora de inicio', () {
      expect(canMarkNoShow(_today[3], doctor, _at(14, 59)), isFalse);
      expect(canMarkNoShow(_today[3], doctor, _at(15, 0)), isTrue);
      expect(canMarkNoShow(_today[2], doctor, _at(16, 0)), isFalse);
    });

    test('dice cuándo es la cita', () {
      expect(
        appointmentWhen(_today[3], now: _at(9, 0)),
        'Hoy, viernes 27 de noviembre · 15:00 – 15:30',
      );
      expect(
        appointmentWhen(_today[3], now: DateTime(2026, 11, 20)),
        'Viernes 27 de noviembre · 15:00 – 15:30',
      );
    });
  });

  for (final (name, size) in [('412', _phone), ('360', _small), ('1440', _wide)]) {
    for (final dark in [false, true]) {
      testWidgets('agenda $name ${dark ? 'oscuro' : 'claro'} sin desbordes', (tester) async {
        await _pump(tester, size: size, dark: dark);
        expect(tester.takeException(), isNull);
        expect(find.text('Agenda'), findsOneWidget);
        expect(find.textContaining('3 citas por atender hoy'), findsOneWidget);
        expect(find.text('Hoy, viernes 27 de noviembre'), findsOneWidget);
        expect(find.text('Atiendes 09:00 – 14:00 · 15:00 – 19:00'), findsOneWidget);
        expect(find.text('Noviembre 2026'), findsOneWidget);
        expect(find.bySemanticsLabel('Ahora, 14:50'), findsOneWidget);
        if (size == _wide) {
          expect(find.text('Elige una cita'), findsOneWidget);
          expect(find.text('3 citas por atender hoy · hora de Ciudad de México'), findsOneWidget);
        }
      });
    }
  }

  testWidgets('pide la semana completa del día', (tester) async {
    await _pump(tester);
    verify(() => _repo.agenda('org', 'u-doc', '2026-11-23', '2026-11-29')).called(1);
  });

  testWidgets('el paso del momento va en la fila', (tester) async {
    await _pump(tester);
    expect(find.text('Marcar atendida'), findsOneWidget);
    expect(find.text('Pasar a sala'), findsOneWidget);
    // Confirmar no va en la fila: se hace desde el detalle.
    expect(find.text('Confirmar la cita'), findsNothing);
  });

  testWidgets('antes de una hora no hay pasar a sala en la fila', (tester) async {
    await _pump(tester, now: _at(13, 40));
    expect(find.text('Pasar a sala'), findsNothing);
  });

  testWidgets('pasar a sala desde la fila avisa y recarga', (tester) async {
    when(
      () => _repo.changeStatus(any(), any(), any()),
    ).thenAnswer((_) async => Success(_appt('d', '15:00', 'IN_ROOM', 'Jorge Salinas Vega')));
    await _pump(tester);
    await _tap(tester, find.text('Pasar a sala'));
    verify(() => _repo.changeStatus('org', 'd', 'CHECK_IN')).called(1);
    expect(find.text('Jorge Salinas Vega pasó a sala'), findsOneWidget);
    verify(() => _repo.agenda(any(), any(), any(), any())).called(2);
  });

  testWidgets('un bloqueo del día se avisa', (tester) async {
    _stubAgenda(
      (_) => _week(
        blocks: const [
          AvailabilityException(
            blockId: 'x',
            date: '2026-11-27',
            kind: 'BLOQUEO',
            start: '18:00',
            end: '19:00',
            reason: 'Junta de la clínica',
          ),
        ],
      ),
    );
    await _pump(tester);
    expect(find.text('No atiendes de 18:00 a 19:00'), findsOneWidget);
    expect(
      find.text('Junta de la clínica. Las citas que ya estaban se conservan.'),
      findsOneWidget,
    );
  });

  testWidgets('un día sin atención lo dice y lleva al horario', (tester) async {
    await _pump(tester);
    await _tap(tester, find.bySemanticsLabel(RegExp('^Domingo 29 de noviembre')));
    expect(find.text('No atiendes los domingos'), findsOneWidget);
    expect(find.text('Hoy'), findsOneWidget);
    await _tap(tester, find.text('Tu horario'));
    expect(find.text('Pantalla del horario'), findsOneWidget);
  });

  testWidgets('un día sin citas invita a agendar', (tester) async {
    await _pump(tester);
    await _tap(tester, find.bySemanticsLabel(RegExp('^Jueves 26 de noviembre')));
    expect(find.text('Sin citas este día'), findsOneWidget);
    expect(find.text('Jueves 26 de noviembre'), findsOneWidget);
  });

  testWidgets('las flechas cambian de semana', (tester) async {
    await _pump(tester);
    await _tap(tester, find.bySemanticsLabel('Semana siguiente'));
    verify(() => _repo.agenda('org', 'u-doc', '2026-11-30', '2026-12-06')).called(1);
    expect(find.text('Viernes 4 de diciembre'), findsOneWidget);
    await _tap(tester, find.text('Hoy'));
    expect(find.text('Hoy, viernes 27 de noviembre'), findsOneWidget);
  });

  testWidgets('en el teléfono la cita se abre en su subpantalla', (tester) async {
    await _pump(tester);
    await _tap(tester, find.text('Jorge Salinas Vega'));
    expect(find.text('Hoy, viernes 27 de noviembre · 15:00 – 15:30'), findsOneWidget);
    expect(find.widgetWithText(UiButton, 'Pasar a sala'), findsOneWidget);
    expect(find.text('Dolor de cabeza'), findsOneWidget);
    expect(find.text('Otras acciones'), findsOneWidget);
    // Todavía no es la hora de inicio.
    expect(find.text('No asistió'), findsNothing);
    expect(tester.takeException(), isNull);
    await _tap(tester, find.bySemanticsLabel(RegExp(r'Agenda$')));
    expect(find.text('Hoy, viernes 27 de noviembre'), findsOneWidget);
  });

  testWidgets('antes de tiempo el paso sale deshabilitado con el motivo', (tester) async {
    await _pump(tester, now: _at(13, 30));
    await _tap(tester, find.text('Jorge Salinas Vega'));
    expect(find.text('Desde las 14:00, una hora antes'), findsOneWidget);
  });

  testWidgets('en ventana ancha la cita se abre al lado', (tester) async {
    await _pump(tester, size: _wide);
    await _tap(tester, find.text('Ana Expediente'));
    expect(find.text('Elige una cita'), findsNothing);
    expect(find.bySemanticsLabel('Cerrar el detalle'), findsOneWidget);
    expect(find.text('Marcar atendida'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await _tap(tester, find.bySemanticsLabel('Cerrar el detalle'));
    expect(find.text('Elige una cita'), findsOneWidget);
  });

  testWidgets('no asistió pide confirmación con verbos completos', (tester) async {
    when(
      () => _repo.changeStatus(any(), any(), any()),
    ).thenAnswer((_) async => Success(_appt('d', '15:00', 'NO_SHOW', 'Jorge Salinas Vega')));
    await _pump(tester, size: _wide, now: _at(15, 10));
    await _tap(tester, find.text('Jorge Salinas Vega'));
    await _tap(tester, find.text('El paciente no llegó'));
    expect(find.text('¿Jorge Salinas Vega no asistió?'), findsOneWidget);
    expect(find.text('Volver a la cita'), findsOneWidget);
    await _tap(tester, find.text('Marcar que no asistió'));
    verify(() => _repo.changeStatus('org', 'd', 'NO_SHOW')).called(1);
    expect(find.text('Quedó como no asistida'), findsOneWidget);
  });

  testWidgets('cancelar pide el motivo en una hoja', (tester) async {
    when(
      () => _repo.cancel(any(), any(), any()),
    ).thenAnswer((_) async => Success(_appt('e', '16:30', 'CANCELLED', 'Mario Demo')));
    await _pump(tester);
    await _tap(tester, find.text('16:30'));
    expect(find.widgetWithText(UiButton, 'Confirmar la cita'), findsOneWidget);
    await _tap(tester, find.text('Cancelar la cita'));
    expect(find.text('Mantener la cita'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'El paciente pidió otra fecha');
    await _tap(tester, find.widgetWithText(UiButton, 'Cancelar la cita'));
    verify(() => _repo.cancel('org', 'e', 'El paciente pidió otra fecha')).called(1);
    expect(find.text('Cita cancelada'), findsOneWidget);
  });

  testWidgets('mantener la cita no la cancela', (tester) async {
    await _pump(tester);
    await _tap(tester, find.text('16:30'));
    await _tap(tester, find.text('Cancelar la cita'));
    await _tap(tester, find.text('Mantener la cita'));
    verifyNever(() => _repo.cancel(any(), any(), any()));
  });

  testWidgets('quien gestiona elige el médico', (tester) async {
    await _pump(tester, size: _wide, manages: true, role: 'RECEPTION');
    expect(find.text('Agenda de'), findsOneWidget);
    expect(find.text('Atiende 09:00 – 14:00 · 15:00 – 19:00'), findsOneWidget);
    expect(find.text('Horario'), findsOneWidget);
    // Recepción pasa a sala pero no marca atendida.
    expect(find.text('Marcar atendida'), findsNothing);
    expect(find.text('Pasar a sala'), findsOneWidget);
    await _tap(tester, find.text('QA Medico1'));
    await _tap(tester, find.text('Dra. Laura López'));
    verify(() => _repo.agenda('org', 'u-otro', '2026-11-23', '2026-11-29')).called(1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin agenda propia lo dice', (tester) async {
    await _pump(tester, role: 'NURSE');
    expect(find.text('Tu rol no opera agendas'), findsOneWidget);
    expect(find.text('Nueva cita'), findsNothing);
  });

  testWidgets('si falla la agenda ofrece reintentar', (tester) async {
    when(
      () => _repo.agenda(any(), any(), any(), any()),
    ).thenAnswer((_) async => const FailureResult(_Fail()));
    await _pump(tester);
    expect(find.text('No se pudo cargar la agenda'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });
}

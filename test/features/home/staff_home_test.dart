import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/administration/domain/administration_models.dart';
import 'package:medi_ops_frontend/features/clinical/domain/clinical_models.dart';
import 'package:medi_ops_frontend/features/home/presentation/components/staff_home.dart';
import 'package:medi_ops_frontend/features/home/presentation/components/staff_home_source.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/state/clinic_created.dart';
import 'package:medi_ops_frontend/features/panic/domain/panic_models.dart';
import 'package:medi_ops_frontend/features/scheduling/domain/scheduling_models.dart';
import 'package:medi_ops_frontend/features/telemedicine/domain/telemedicine_models.dart';

import '../../ui/design_system/helpers.dart';

const _phone = Size(412, 915);
const _wide = Size(1440, 900);

Appointment _appt(
  String time,
  String status, {
  String modality = 'PRESENCIAL',
  String doctor = 'u-doc',
  String patient = 'Ana Expediente QA-MANUAL',
}) => Appointment(
  appointmentId: 'a-$time',
  organizationId: 'org',
  patientId: 'p',
  patientName: patient,
  doctorUserId: doctor,
  doctorName: doctor == 'u-doc' ? 'QA Medico1' : 'QA Director',
  serviceId: 's',
  serviceName: modality == 'VIDEOCONSULTA' ? 'Videoconsulta' : 'Consulta presencial',
  date: '2026-11-27',
  time: time,
  durationMin: 30,
  modality: modality,
  status: status,
);

class _FakeSource implements StaffHomeSource {
  _FakeSource({this.failAppointments = 0, this.setup = const ClinicSetup(services: true)});

  int failAppointments;
  ClinicSetup setup;
  String? setupDoctor = 'sin-llamar';
  int appointmentCalls = 0;
  String? lastDoctor = 'sin-llamar';

  @override
  Future<AppResult<List<PanicAlert>>> openAlerts(String org) async => Success([
    PanicAlert(
      alertId: 'x',
      patientId: 'p',
      patientName: 'Ana Expediente QA-MANUAL',
      organizationId: org,
      organizationName: 'Clínica',
      status: 'OPEN',
      createdAt: DateTime.now().subtract(const Duration(minutes: 4)),
      requester: 'PATIENT',
      retries: 0,
      recipientsSummary: const {},
      message: 'Me siento mareada y con dolor de cabeza',
    ),
  ]);

  @override
  Future<AppResult<List<DoctorAccess>>> pendingAccess(String org) async => const Success([
    DoctorAccess(
      patientId: 'p',
      organizationId: 'org',
      doctorUserId: 'u-otro',
      doctorName: 'QA Medico2',
      status: 'PENDING',
      scope: 'COMPLETO',
      reason: 'Seguimiento',
      requestedDays: 7,
      patientName: 'Ana',
    ),
    // Mía: no cuenta, no la resuelvo yo.
    DoctorAccess(
      patientId: 'p2',
      organizationId: 'org',
      doctorUserId: 'u-doc',
      doctorName: 'Yo',
      status: 'PENDING',
      scope: 'COMPLETO',
      reason: 'Seguimiento',
      requestedDays: 7,
    ),
  ]);

  @override
  Future<AppResult<List<Referral>>> pendingReferrals(String org) async => const Success([
    Referral(
      referralId: 'r',
      patientId: 'p',
      patientName: 'Ana',
      organizationId: 'org',
      requesterUserId: 'u',
      requesterName: 'QA',
      receiverUserId: 'u-doc',
      receiverName: 'Yo',
      reason: 'Segunda opinión sobre control de presión',
      scope: 'NOTAS',
      days: 7,
      status: 'PENDING',
    ),
  ]);

  @override
  Future<AppResult<List<Appointment>>> todayAppointments(
    String org, {
    required DateTime day,
    String? doctorUserId,
  }) async {
    appointmentCalls++;
    lastDoctor = doctorUserId;
    if (failAppointments > 0) {
      failAppointments--;
      return const FailureResult(HomeFailure('sin red'));
    }
    return Success([
      _appt('14:30', 'ATTENDED'),
      _appt('15:00', 'CONFIRMED'),
      _appt('15:30', 'CONFIRMED', modality: 'VIDEOCONSULTA'),
      _appt('16:30', 'SCHEDULED', doctor: 'u-dir'),
    ]);
  }

  @override
  Future<AppResult<Dashboard>> last30Days(String org, DateTime today) async => const Success(
    Dashboard(
      granularity: 'DAY',
      from: '2026-10-29',
      to: '2026-11-27',
      timezone: 'America/Mexico_City',
      appointmentsByStatus: {'ATTENDED': 9, 'NO_SHOW': 2, 'CONFIRMED': 3},
      newPatients: 3,
      series: [],
      doctors: [],
    ),
  );

  @override
  Future<AppResult<RoomJoin>> joinRoom(String org, String appointmentId) async =>
      const FailureResult(HomeFailure('no se prueba'));

  @override
  Future<AppResult<ClinicSetup>> clinicSetup(String org, {String? doctorUserId}) async {
    setupDoctor = doctorUserId;
    return Success(setup);
  }
}

const _director = StaffHomeProfile(
  userId: 'u-dir',
  displayName: 'QA Director Clínica Norte',
  organizationId: 'org',
  organizationName: 'Clínica Norte',
  capabilities: [
    'panicAlerts.manage',
    'access.authorize',
    'dashboard.read',
    'appointments.manage',
    'members.manage',
    'patients.write',
  ],
  governs: true,
);

const _doctor = StaffHomeProfile(
  userId: 'u-doc',
  displayName: 'QA Medico1 81b624',
  organizationId: 'org',
  organizationName: 'Clínica Norte',
  capabilities: ['access.authorize', 'patients.write'],
  isDoctor: true,
);

Future<void> _pump(
  WidgetTester tester,
  StaffHomeProfile profile,
  Size size, {
  _FakeSource? source,
  List<String>? routes,
}) async {
  await pumpUi(
    tester,
    StaffHome(
      profile: profile,
      source: source ?? _FakeSource(),
      onGo: (r) => routes?.add(r),
      today: DateTime(2026, 11, 27),
    ),
    size: size,
    center: false,
  );
  await tester.pumpAndSettle();
}

void main() {
  test('fecha y nombre del saludo', () {
    expect(homeDateLabel(DateTime(2026, 11, 27)), 'Viernes 27 de noviembre');
    expect(homeFirstNames('QA Medico1 81b624'), 'QA Medico1');
  });

  for (final size in [_phone, _wide]) {
    testWidgets('director en ${size.width.toInt()} px muestra todo sin desbordar', (tester) async {
      await _pump(tester, _director, size);
      expect(find.text('Hola, QA Director'), findsOneWidget);
      expect(find.text('3 citas por atender hoy en Clínica Norte'), findsOneWidget);
      expect(find.text('Requiere atención'), findsOneWidget);
      expect(find.text('Atender alerta'), findsOneWidget);
      expect(find.text('Accesos por autorizar'), findsOneWidget);
      expect(find.text('Interconsultas por responder'), findsNothing);
      expect(find.text('Citas de hoy'), findsOneWidget);
      expect(find.text('Últimos 30 días'), findsOneWidget);
      expect(find.text('Invitar al equipo'), findsOneWidget);
      expect(find.text('Nota clínica'), findsNothing);
      expect(find.text('Entrar a la sala'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('médico en ${size.width.toInt()} px: sus citas, sin cifras', (tester) async {
      final source = _FakeSource();
      await _pump(tester, _doctor, size, source: source);
      expect(source.lastDoctor, 'u-doc');
      expect(find.text('Tus citas de hoy'), findsOneWidget);
      expect(find.text('Interconsultas por responder'), findsOneWidget);
      expect(find.text('Atender alerta'), findsNothing);
      expect(find.text('Últimos 30 días'), findsNothing);
      expect(find.text('Entrar a la sala'), findsOneWidget);
      expect(find.text('Nota clínica'), findsOneWidget);
      expect(find.text('Invitar al equipo'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('un error de citas se reintenta sin tocar las demás secciones', (tester) async {
    final source = _FakeSource(failAppointments: 1);
    await _pump(tester, _doctor, _phone, source: source);
    expect(find.text('No se pudieron cargar las citas de hoy.'), findsOneWidget);
    expect(find.text('Accesos por autorizar'), findsOneWidget);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(source.appointmentCalls, 2);
    expect(find.text('16:30'), findsOneWidget);
  });

  testWidgets('las acciones y los enlaces navegan', (tester) async {
    final routes = <String>[];
    await _pump(tester, _director, _wide, routes: routes);
    await tester.tap(find.text('Atender alerta'));
    await tester.tap(find.text('Indicadores'));
    await tester.tap(find.text('Ver agenda'));
    await tester.tap(find.text('Invitar al equipo'));
    expect(routes, ['/alertas', '/indicadores', '/agenda', '/memberships']);
  });

  testWidgets('sin médicos ni alertas: sin citas y sin sección de atención', (tester) async {
    const profile = StaffHomeProfile(
      userId: 'u',
      displayName: 'Recepción',
      organizationId: 'org',
      organizationName: 'Clínica Norte',
      capabilities: ['appointments.manage'],
    );
    await _pump(tester, profile, _phone);
    expect(find.text('Requiere atención'), findsNothing);
    expect(find.text('Citas de hoy'), findsOneWidget);
  });

  group('clínica nueva', () {
    const owner = StaffHomeProfile(
      userId: 'u-own',
      displayName: 'Lucía Ramos Prieto',
      organizationId: 'org',
      organizationName: 'Clínica del Valle',
      capabilities: ['appointments.manage', 'members.manage', 'patients.write'],
      governs: true,
      isDoctor: true,
    );
    const fresh = ClinicSetup(
      services: false,
      schedule: false,
      team: false,
      payments: false,
      inDirectory: true,
      city: 'Guadalajara',
    );

    for (final size in [_phone, _wide]) {
      testWidgets('en ${size.width.toInt()} px dice qué falta y el siguiente paso', (tester) async {
        final routes = <String>[];
        final source = _FakeSource(setup: fresh);
        await _pump(tester, owner, size, source: source, routes: routes);
        expect(source.setupDoctor, 'u-own');
        expect(
          find.text('Clínica del Valle ya existe. Te falta poco para recibir pacientes.'),
          findsOneWidget,
        );
        expect(find.text('Para recibir pacientes'), findsOneWidget);
        expect(find.text('1 de 5'), findsOneWidget);
        expect(find.text('Apareces en el directorio · Guadalajara'), findsOneWidget);
        expect(find.text('Opcional'), findsNWidgets(2));
        expect(find.text('Así te encuentran'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Agregar servicios'));
        await tester.ensureVisible(find.text('Define tu horario'));
        await tester.tap(find.text('Define tu horario'));
        await tester.ensureVisible(find.text('Cambiar'));
        await tester.tap(find.text('Cambiar'));
        expect(routes, [
          '/agenda/servicios',
          '/agenda/disponibilidad',
          '/memberships?tab=configuracion',
        ]);
      });
    }

    testWidgets('con servicios el siguiente es el horario', (tester) async {
      final source = _FakeSource(
        setup: const ClinicSetup(services: true, schedule: false, team: true),
      );
      await _pump(tester, owner, _phone, source: source);
      expect(find.text('3 de 5'), findsOneWidget);
      expect(find.text('Definir horario'), findsOneWidget);
      expect(find.text('Agregar servicios'), findsNothing);
    });

    testWidgets('lista para agendar: no aparece', (tester) async {
      final source = _FakeSource(setup: const ClinicSetup(services: true, schedule: true));
      await _pump(tester, owner, _phone, source: source);
      expect(find.text('Para recibir pacientes'), findsNothing);
      expect(find.text('Así te encuentran'), findsNothing);
    });

    testWidgets('quien no gobierna no lo ve ni lo pide', (tester) async {
      final source = _FakeSource(setup: fresh);
      await _pump(tester, _doctor, _phone, source: source);
      expect(source.setupDoctor, 'sin-llamar');
      expect(find.text('Para recibir pacientes'), findsNothing);
    });

    testWidgets('al llegar recién creada lo dice una vez', (tester) async {
      clinicJustCreated.value = 'Clínica del Valle';
      await _pump(tester, owner, _phone, source: _FakeSource(setup: fresh));
      expect(find.text('Creaste Clínica del Valle'), findsOneWidget);
      expect(clinicJustCreated.value, isNull);
    });
  });
}

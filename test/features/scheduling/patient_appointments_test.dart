import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/notifications/domain/notifications_models.dart';
import 'package:medi_ops_frontend/features/notifications/infrastructure/notifications_repository.dart';
import 'package:medi_ops_frontend/features/payments/domain/payments_models.dart';
import 'package:medi_ops_frontend/features/payments/infrastructure/payments_repository.dart';
import 'package:medi_ops_frontend/features/payments/presentation/pages/payment_result_page.dart';
import 'package:medi_ops_frontend/features/scheduling/domain/scheduling_models.dart';
import 'package:medi_ops_frontend/features/scheduling/infrastructure/scheduling_repository.dart';
import 'package:medi_ops_frontend/features/scheduling/presentation/components/appointment_widgets.dart';
import 'package:medi_ops_frontend/features/scheduling/presentation/components/booking_screen.dart';
import 'package:medi_ops_frontend/features/scheduling/presentation/pages/my_appointments_page.dart';
import 'package:medi_ops_frontend/features/scheduling/presentation/pages/subject_appointment_page.dart';
import 'package:medi_ops_frontend/features/scheduling/presentation/pages/subject_booking_page.dart';
import 'package:medi_ops_frontend/l10n/app_localizations.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Scheduling extends Mock implements SchedulingRepository {}

class _Payments extends Mock implements PaymentsRepository {}

class _Notifications extends Mock implements NotificationsRepository {}

const _phone = Size(412, 915);
const _wide = Size(1440, 1000);

/// Viernes 27 de noviembre.
final _now = DateTime(2026, 11, 27, 9);

late _Scheduling _repo;
late _Payments _payments;
late _Notifications _notifications;

Appointment _appt(
  String id, {
  String date = '2026-11-28',
  String time = '10:00',
  String status = 'PENDING_PAYMENT',
  String service = 'Consulta presencial',
  String serviceId = 's1',
  String modality = 'PRESENCIAL',
  String doctor = 'QA Medico1',
  bool requiresPayment = true,
  String patient = 'p1',
}) => Appointment(
  appointmentId: id,
  organizationId: 'o1',
  patientId: patient,
  patientName: '',
  doctorUserId: 'd1',
  doctorName: doctor,
  serviceId: serviceId,
  serviceName: service,
  date: date,
  time: time,
  durationMin: 30,
  modality: modality,
  status: status,
  organizationName: 'Clínica Sana',
  reason: 'Dolor de garganta desde hace tres días.',
  requiresPayment: requiresPayment,
);

final _a = _appt('a');
final _b = _appt(
  'b',
  date: '2026-12-02',
  time: '16:00',
  status: 'CONFIRMED',
  service: 'Videoconsulta',
  serviceId: 's2',
  modality: 'VIDEOCONSULTA',
  doctor: 'QA Director',
);
final _m = _appt(
  'm',
  date: '2026-12-07',
  time: '09:30',
  status: 'SCHEDULED',
  doctor: 'QA Medico2',
  requiresPayment: false,
  patient: 'p2',
);

const _catalog = SchedulingCatalog(
  organizationId: 'o1',
  organizationName: 'Clínica Sana',
  timezone: 'America/Mexico_City',
  confirmation: 'AUTOMATICA',
  services: [
    Service(
      serviceId: 's1',
      name: 'Consulta presencial',
      durationMin: 30,
      requiresPayment: true,
      price: '650.00',
    ),
    Service(
      serviceId: 's2',
      name: 'Videoconsulta',
      durationMin: 30,
      modalities: ['VIDEOCONSULTA'],
      requiresPayment: true,
      price: '500.00',
    ),
  ],
  doctors: [Doctor('d1', 'QA Medico1'), Doctor('d2', 'QA Director')],
);

List<FreeSlot> _slotsFor(String date) => switch (date) {
  '2026-11-27' || '2026-12-02' => const [],
  '2026-11-28' => [
    for (final t in ['09:00', '09:30', '10:00', '11:30', '16:00', '16:30', '17:00', '18:30'])
      FreeSlot(t, null),
  ],
  _ => const [FreeSlot('09:00', null), FreeSlot('17:00', null)],
};

void _stub({
  List<Appointment>? mine,
  List<(String, String)> orgs = const [('o1', 'Clínica Sana')],
  List<RepresentedAppointments>? represented,
  List<Appointment> past = const [],
}) {
  when(
    () => _repo.subjectAppointments(
      patientId: any(named: 'patientId'),
      past: any(named: 'past'),
      nextToken: any(named: 'nextToken'),
    ),
  ).thenAnswer((inv) async {
    final isPast = inv.namedArguments[#past] as bool? ?? false;
    final patient = inv.namedArguments[#patientId] as String?;
    if (patient != null) {
      return Success(
        SubjectAppointments(
          patientName: 'Mateo Expediente',
          appointments: isPast ? const [] : [_m],
          organizations: orgs,
        ),
      );
    }
    return Success(
      SubjectAppointments(
        patientName: 'Ana Expediente',
        appointments: isPast ? past : (mine ?? [_a, _b]),
        organizations: orgs,
      ),
    );
  });
  when(() => _repo.guardianAgenda()).thenAnswer(
    (_) async => Success(
      represented ??
          [
            RepresentedAppointments('p2', 'Mateo Expediente', true, [_m]),
          ],
    ),
  );
  when(
    () => _repo.subjectCatalog(any(), patientId: any(named: 'patientId')),
  ).thenAnswer((_) async => const Success(_catalog));
  when(
    () => _repo.subjectSlots(any(), any(), any(), any(), patientId: any(named: 'patientId')),
  ).thenAnswer((inv) async => Success(_slotsFor(inv.positionalArguments[2] as String)));
}

Future<GoRouter> _pump(
  WidgetTester tester, {
  Size size = _phone,
  String initial = '/citas',
  Object? extra,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: initial,
    initialExtra: extra,
    routes: [
      GoRoute(
        path: '/citas',
        builder: (_, _) => Scaffold(body: MyAppointmentsPage(now: _now)),
        routes: [
          GoRoute(
            path: 'agendar',
            builder: (_, state) => Scaffold(
              body: SubjectBookingPage(patientId: state.uri.queryParameters['para'], now: _now),
            ),
          ),
          GoRoute(
            path: 'agendada',
            builder: (_, state) => Scaffold(body: BookedPage(args: state.extra as BookedArgs?)),
          ),
          GoRoute(
            path: 'cita/:id',
            builder: (_, state) => Scaffold(
              body: SubjectAppointmentPage(
                appointmentId: state.pathParameters['id']!,
                patientId: state.uri.queryParameters['para'],
                args: state.extra as SubjectAppointmentArgs?,
                now: _now,
              ),
            ),
            routes: [
              GoRoute(
                path: 'cambiar',
                builder: (_, state) => Scaffold(
                  body: SubjectReschedulePage(
                    appointmentId: state.pathParameters['id']!,
                    args: state.extra as SubjectAppointmentArgs?,
                    now: _now,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/pagos/resultado',
        builder: (_, state) => Scaffold(
          body: PaymentResultPage(
            paymentId: state.uri.queryParameters['paymentId'],
            appointmentId: state.uri.queryParameters['appointmentId'],
            pollInterval: const Duration(milliseconds: 10),
          ),
        ),
      ),
      GoRoute(
        path: '/mis-pagos',
        builder: (_, _) => const Scaffold(body: Text('mis pagos')),
      ),
      GoRoute(
        path: '/directorio',
        builder: (_, _) => const Scaffold(body: Text('directorio')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(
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
  );
  await tester.pumpAndSettle();
  return router;
}

PaymentView _payment(String status) => PaymentView.fromJson({
  'paymentId': 'pay1',
  'appointmentId': 'a',
  'amountMinor': 65000,
  'currency': 'MXN',
  'status': status,
  'confirmedAt': '2026-11-27T10:04:00',
});

void main() {
  setUp(() {
    _repo = _Scheduling();
    _payments = _Payments();
    _notifications = _Notifications();
    serviceLocator
      ..registerSingleton<SchedulingRepository>(_repo)
      ..registerSingleton<PaymentsRepository>(_payments)
      ..registerSingleton<NotificationsRepository>(_notifications);
    when(
      () => _notifications.listSubjectAppointmentNotifications(
        any(),
        patientId: any(named: 'patientId'),
      ),
    ).thenAnswer(
      (_) async => const Success(AppointmentNotifications(appointmentId: 'a', notifications: [])),
    );
  });

  tearDown(() => serviceLocator.reset());

  group('Citas', () {
    testWidgets('cada cita con su fecha, su estado y una sola acción', (tester) async {
      _stub();
      await _pump(tester);
      expect(find.text('Citas'), findsOneWidget);
      expect(find.text('Las tuyas y las de quienes representas.'), findsOneWidget);
      expect(find.text('Próximas'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('Tuyas'), findsOneWidget);
      expect(find.text('Mateo Expediente'), findsOneWidget);
      expect(find.text('10:00 · Consulta presencial'), findsOneWidget);
      expect(find.text('Falta pagar'), findsOneWidget);
      // El precio sale del catálogo de la clínica.
      expect(find.text('Pagar \$650'), findsOneWidget);
      expect(find.text('Confirmada'), findsOneWidget);
      expect(find.text('Pagada'), findsOneWidget);
      expect(find.text('Por confirmar'), findsOneWidget);
      // La videoconsulta no es hoy: la sala no se ofrece todavía.
      expect(find.text('Entrar a la sala'), findsNothing);
      // Una sola clínica: no se repite su nombre en cada cita.
      expect(find.textContaining('Clínica Sana'), findsNothing);
    });

    testWidgets('el día de la videoconsulta ofrece entrar a la sala', (tester) async {
      _stub(
        mine: [
          _appt(
            'v',
            date: '2026-11-27',
            time: '16:00',
            status: 'CONFIRMED',
            modality: 'VIDEOCONSULTA',
            service: 'Videoconsulta',
          ),
        ],
        represented: const [],
      );
      await _pump(tester);
      expect(find.text('Entrar a la sala'), findsOneWidget);
      // Sin representados no hace falta separar «Tuyas».
      expect(find.text('Tuyas'), findsNothing);
      expect(find.text('Tus citas en cada clínica.'), findsOneWidget);
    });

    testWidgets('sin citas invita a agendar en su clínica', (tester) async {
      _stub(mine: const [], represented: const []);
      await _pump(tester);
      expect(find.text('No tienes citas próximas'), findsOneWidget);
      expect(find.text('Agenda con tu médico en Clínica Sana.'), findsOneWidget);
      expect(find.text('Agendar cita'), findsOneWidget);
    });

    testWidgets('sin clínica lleva a buscarla', (tester) async {
      _stub(mine: const [], orgs: const [], represented: const []);
      await _pump(tester);
      expect(find.text('Aún no te atiende ninguna clínica'), findsOneWidget);
      expect(find.text('Agendar'), findsNothing);
      await tester.tap(find.text('Buscar clínica'));
      await tester.pumpAndSettle();
      expect(find.text('directorio'), findsOneWidget);
    });

    testWidgets('el historial agrupa por mes y dice lo que pasó', (tester) async {
      _stub(
        past: [
          _appt('h1', date: '2026-11-20', status: 'ATTENDED', requiresPayment: false),
          _appt('h2', date: '2026-11-02', status: 'NO_SHOW', requiresPayment: false),
        ],
      );
      await _pump(tester);
      await tester.tap(find.text('Historial'));
      await tester.pumpAndSettle();
      expect(find.text('Noviembre 2026'), findsOneWidget);
      expect(find.text('Atendida'), findsOneWidget);
      expect(find.text('No asististe'), findsOneWidget);
      // En el historial no hay acciones en la lista.
      expect(find.textContaining('Pagar'), findsNothing);
    });

    testWidgets('en el teléfono la cita abre su detalle', (tester) async {
      _stub();
      await _pump(tester);
      await tester.tap(find.text('10:00 · Consulta presencial'));
      await tester.pumpAndSettle();
      expect(find.text('Sábado 28 de noviembre'), findsOneWidget);
      expect(find.text('10:00 a 10:30'), findsOneWidget);
      expect(find.text('Falta pagar \$650 para confirmarla'), findsOneWidget);
      expect(find.text('Médico'), findsOneWidget);
      expect(find.text('Costo'), findsOneWidget);
      expect(find.text('Dolor de garganta desde hace tres días.'), findsOneWidget);
      await tester.ensureVisible(find.text('Cancelar cita'));
      await tester.pumpAndSettle();
      expect(find.text('Avisos'), findsOneWidget);
      expect(find.text('Cambiar fecha u hora'), findsOneWidget);
    });

    testWidgets('cancelar pide el motivo y no deja confirmar sin él', (tester) async {
      _stub();
      when(
        () => _repo.cancelAsSubject(any(), any(), patientId: any(named: 'patientId')),
      ).thenAnswer((_) async => Success(_appt('a', status: 'CANCELLED')));
      await _pump(
        tester,
        initial: '/citas/cita/a',
        extra: SubjectAppointmentArgs(appointment: _a),
      );
      await tester.ensureVisible(find.text('Cancelar cita'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar cita'));
      await tester.pumpAndSettle();
      expect(find.text('¿Cancelar tu cita?'), findsOneWidget);
      expect(find.text('Mantener cita'), findsOneWidget);
      final confirm = find.widgetWithText(UiButton, 'Cancelar cita');
      expect(tester.widget<UiButton>(confirm).onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'Ya me siento mejor');
      await tester.pump();
      expect(tester.widget<UiButton>(confirm).onPressed, isNotNull);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      verify(() => _repo.cancelAsSubject('a', 'Ya me siento mejor', patientId: null)).called(1);
      expect(find.text('Cancelada'), findsOneWidget);
      // Ya cancelada no se puede cambiar.
      expect(find.text('Cambiar fecha u hora'), findsNothing);
    });

    testWidgets('en la ventana ancha el detalle va a la derecha', (tester) async {
      _stub();
      await _pump(tester, size: _wide);
      // La primera cita ya está abierta en el panel.
      expect(find.text('10:00 a 10:30'), findsOneWidget);
      await tester.tap(find.text('16:00 · Videoconsulta'));
      await tester.pumpAndSettle();
      expect(find.text('16:00 a 16:30'), findsOneWidget);
      expect(find.text('La sala se abre poco antes de la hora'), findsOneWidget);
      // La ruta no cambió: sigue la lista.
      expect(find.text('Historial'), findsOneWidget);
    });
  });

  group('Agendar', () {
    testWidgets('en orden, con precio, días con lugar y el resumen a la vista', (tester) async {
      _stub();
      Appointment? booked;
      when(
        () => _repo.bookAsSubject(
          any(),
          patientId: any(named: 'patientId'),
          doctorUserId: any(named: 'doctorUserId'),
          serviceId: any(named: 'serviceId'),
          date: any(named: 'date'),
          time: any(named: 'time'),
          reason: any(named: 'reason'),
          idempotencyKey: any(named: 'idempotencyKey'),
          modality: any(named: 'modality'),
          telemedicineConsent: any(named: 'telemedicineConsent'),
        ),
      ).thenAnswer((_) async => Success(booked = _appt('n', time: '11:30')));
      await _pump(tester, initial: '/citas/agendar');

      expect(find.text('Agendar cita'), findsWidgets);
      expect(find.text('En Clínica Sana'), findsOneWidget);
      expect(find.text('¿Para quién?'), findsOneWidget);
      expect(find.text('Para mí'), findsOneWidget);
      expect(find.text('Mateo'), findsOneWidget);
      expect(find.text('QA Director'), findsOneWidget);
      expect(find.text('\$650'), findsOneWidget);
      expect(find.text('30 min · en la clínica'), findsOneWidget);

      // Médico y servicio: aparecen los días.
      await tester.tap(find.text('QA Medico1'));
      await tester.tap(find.text('Consulta presencial'));
      await tester.pumpAndSettle();
      expect(find.text('Hoy'), findsOneWidget);
      expect(find.text('Lleno'), findsNWidgets(2));
      expect(find.text('8 libres'), findsOneWidget);
      expect(find.text('Horarios de Ciudad de México.'), findsOneWidget);
      // Se elige solo el primer día con lugar (mañana) y falta la hora.
      expect(find.text('Sáb 28 nov'), findsOneWidget);
      expect(find.text('Elige una hora'), findsOneWidget);
      expect(find.text('Mañana'), findsOneWidget);
      expect(find.text('Tarde'), findsOneWidget);

      await tester.ensureVisible(find.text('11:30'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('11:30'));
      await tester.pump();
      expect(find.text('Sáb 28 nov · 11:30'), findsOneWidget);
      expect(find.text('QA Medico1 · \$650, se paga en línea'), findsOneWidget);
      expect(find.text('Escribe el motivo de la consulta'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, 'Dolor de garganta');
      await tester.pump();
      await tester.tap(find.widgetWithText(UiButton, 'Agendar cita'));
      await tester.pumpAndSettle();

      verify(
        () => _repo.bookAsSubject(
          'o1',
          patientId: null,
          doctorUserId: 'd1',
          serviceId: 's1',
          date: '2026-11-28',
          time: '11:30',
          reason: 'Dolor de garganta',
          idempotencyKey: any(named: 'idempotencyKey'),
          modality: null,
          telemedicineConsent: false,
        ),
      ).called(1);
      expect(booked, isNotNull);
      // P12: dice qué sigue.
      expect(find.text('Cita agendada'), findsOneWidget);
      expect(
        find.text('Falta pagar para confirmarla. Tu horario queda apartado mientras tanto.'),
        findsOneWidget,
      );
      expect(find.text('Pagar \$650'), findsOneWidget);
      await tester.tap(find.text('Pagar después'));
      await tester.pumpAndSettle();
      expect(find.text('Historial'), findsOneWidget);
    });

    testWidgets('para un representado consulta su agenda', (tester) async {
      _stub();
      await _pump(tester, initial: '/citas/agendar?para=p2');
      expect(find.text('Mateo'), findsOneWidget);
      verify(() => _repo.subjectCatalog('o1', patientId: 'p2')).called(1);
    });

    testWidgets('sin clínica no deja agendar y lleva a buscarla', (tester) async {
      _stub(orgs: const [], represented: const []);
      await _pump(tester, initial: '/citas/agendar');
      expect(find.text('Aún no te atiende ninguna clínica'), findsOneWidget);
      expect(find.text('Buscar clínica'), findsOneWidget);
    });

    testWidgets('cambiar fecha u hora deja fijos médico y servicio', (tester) async {
      _stub();
      when(
        () => _repo.rescheduleAsSubject(
          any(),
          any(),
          any(),
          any(),
          patientId: any(named: 'patientId'),
        ),
      ).thenAnswer((_) async => Success(_appt('a', time: '11:30')));
      await _pump(
        tester,
        initial: '/citas/cita/a',
        extra: SubjectAppointmentArgs(appointment: _a),
      );
      await tester.ensureVisible(find.text('Cambiar fecha u hora'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cambiar fecha u hora'));
      await tester.pumpAndSettle();
      expect(find.text('Ahora: sábado 28 de noviembre a las 10:00'), findsOneWidget);
      expect(find.text('Médico'), findsNothing);
      expect(find.text('Motivo del cambio'), findsOneWidget);
      await tester.ensureVisible(find.text('11:30'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('11:30'));
      await tester.enterText(find.byType(TextField).last, 'Me surgió un compromiso');
      await tester.pump();
      await tester.tap(find.widgetWithText(UiButton, 'Cambiar cita'));
      await tester.pumpAndSettle();
      verify(
        () => _repo.rescheduleAsSubject(
          'a',
          '2026-11-28',
          '11:30',
          'Me surgió un compromiso',
          patientId: null,
        ),
      ).called(1);
      // De vuelta en el detalle, con el nuevo horario.
      expect(find.text('11:30 a 12:00'), findsOneWidget);
    });

    testWidgets('el personal busca al paciente antes que nada', (tester) async {
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildUiTheme(UiTheme.light),
          home: Scaffold(
            body: BookingScreen(
              catalog: _catalog,
              loadSlots: (_, date, _) async => Success(_slotsFor(date)),
              findPatients: (_) async => const [('p9', 'Rosa Pérez')],
              onSubmit: (_) async {},
              onBack: () {},
              now: _now,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Paciente'), findsOneWidget);
      expect(find.text('Elige al paciente'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Rosa');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rosa Pérez'));
      await tester.pumpAndSettle();
      expect(find.text('Cambiar'), findsOneWidget);
      expect(find.text('Elige un médico'), findsOneWidget);
      // El personal ve «por video», no «desde tu teléfono».
      expect(find.text('30 min · por video'), findsOneWidget);
    });
  });

  group('Resultado del pago', () {
    testWidgets('confirmado: el resultado primero, sin jerga técnica', (tester) async {
      _stub();
      when(
        () => _payments.subjectAppointmentPayments(any(), patientId: any(named: 'patientId')),
      ).thenAnswer((_) async => Success([_payment('SUCCEEDED')]));
      await _pump(tester, initial: '/pagos/resultado?appointmentId=a');
      expect(find.text('Pago confirmado'), findsOneWidget);
      expect(find.text('\$650.00 MXN'), findsOneWidget);
      expect(find.text('Tu cita quedó confirmada.'), findsOneWidget);
      expect(find.text('Pagado el 27 nov, 10:04'), findsOneWidget);
      expect(find.text('10:00 · Consulta presencial'), findsOneWidget);
      expect(find.textContaining('webhook'), findsNothing);
      expect(find.textContaining('pay1'), findsNothing);
      await tester.tap(find.text('Ver mi cita'));
      await tester.pumpAndSettle();
      expect(find.text('10:00 a 10:30'), findsOneWidget);
    });

    testWidgets('si tarda deja de esperar sin alarmar', (tester) async {
      _stub();
      when(
        () => _payments.subjectAppointmentPayments(any(), patientId: any(named: 'patientId')),
      ).thenAnswer((_) async => Success([_payment('PENDING')]));
      await _pump(tester, initial: '/pagos/resultado?appointmentId=a');
      expect(find.text('Tu pago sigue en proceso'), findsOneWidget);
      expect(find.text('Volver a verificar'), findsOneWidget);
      verify(() => _payments.subjectAppointmentPayments('a', patientId: null)).called(20);
    });

    testWidgets('mientras confirma lo dice y muestra la cita', (tester) async {
      _stub();
      when(
        () => _payments.subjectAppointmentPayments(any(), patientId: any(named: 'patientId')),
      ).thenAnswer((_) async => Success([_payment('PENDING')]));
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildUiTheme(UiTheme.light),
          home: const Scaffold(body: PaymentResultPage(appointmentId: 'a')),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Confirmando tu pago'), findsOneWidget);
      expect(find.text('Verificando…'), findsOneWidget);
      // Se desmonta antes de que siga consultando.
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('no se completó: permite intentar de nuevo', (tester) async {
      _stub();
      when(
        () => _payments.subjectAppointmentPayments(any(), patientId: any(named: 'patientId')),
      ).thenAnswer((_) async => Success([_payment('FAILED')]));
      await _pump(tester, initial: '/pagos/resultado?appointmentId=a');
      expect(find.text('El pago no se completó'), findsOneWidget);
      expect(find.text('Intentar de nuevo'), findsOneWidget);
      expect(find.text('Ir a mis citas'), findsOneWidget);
    });

    testWidgets('sin referencia lo explica', (tester) async {
      _stub();
      await _pump(tester, initial: '/pagos/resultado');
      expect(find.text('No encontramos el pago'), findsOneWidget);
    });
  });
}

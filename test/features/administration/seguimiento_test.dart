import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/core/errors/failure.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/administration/domain/administration_models.dart';
import 'package:medi_ops_frontend/features/administration/infrastructure/administration_repository.dart';
import 'package:medi_ops_frontend/features/administration/presentation/pages/audit_page.dart';
import 'package:medi_ops_frontend/features/administration/presentation/pages/indicators_page.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/auth_session.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/user.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_state.dart';
import 'package:medi_ops_frontend/features/memberships/domain/repositories/memberships_repository.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_cubit.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_state.dart';
import 'package:medi_ops_frontend/features/payments/domain/payments_models.dart';
import 'package:medi_ops_frontend/features/payments/infrastructure/payments_repository.dart';
import 'package:medi_ops_frontend/features/payments/presentation/components/org_payment_widgets.dart';
import 'package:medi_ops_frontend/features/payments/presentation/pages/org_payments_page.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/organization_context.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/user_profile.dart';
import 'package:medi_ops_frontend/features/scheduling/domain/scheduling_models.dart';
import 'package:medi_ops_frontend/features/scheduling/infrastructure/scheduling_repository.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Orgs extends MockCubit<OrganizationsState> implements OrganizationsCubit {}

class _Admin extends Mock implements AdministrationRepository {}

class _Payments extends Mock implements PaymentsRepository {}

class _Scheduling extends Mock implements SchedulingRepository {}

class _Members extends Mock implements MembershipsRepository {}

class _Fail extends Failure {
  const _Fail(super.message);
}

late _Admin _admin;
late _Payments _payments;
late _Scheduling _scheduling;
const _phone = Size(412, 915);
const _wide = Size(1440, 900);
final _now = DateTime(2026, 11, 27, 14, 30);

Widget _app(Widget home, {List<String> caps = const []}) {
  final auth = _Auth();
  whenListen(
    auth,
    const Stream<AuthState>.empty(),
    initialState: Authenticated(
      AuthSession(
        user: const User(id: 'u', email: 'e@example.com', status: 'ACTIVE', displayName: 'QA'),
        accessToken: 't',
        idToken: 'i',
        refreshToken: 'r',
        expiresAt: DateTime(2099),
      ),
      UserProfile(
        id: 'u',
        email: 'e@example.com',
        status: UserProfileStatus.active,
        displayName: 'QA',
        memberships: [
          OrganizationContext(
            organizationId: 'org',
            name: 'Clínica E3',
            type: 'CLINIC',
            status: 'ACTIVE',
            timeZone: 'America/Mexico_City',
            governanceRole: 'OWNER',
            operationalRole: 'ADMIN',
            effectiveCapabilities: caps,
          ),
        ],
      ),
    ),
  );
  final orgs = _Orgs();
  whenListen(
    orgs,
    const Stream<OrganizationsState>.empty(),
    initialState: const ActiveOrganizationLoaded('org'),
  );
  final router = GoRouter(
    initialLocation: '/start',
    routes: [
      GoRoute(
        path: '/start',
        builder: (_, _) => Scaffold(body: home),
      ),
      GoRoute(
        path: '/pagos/pago/:id',
        builder: (_, s) => Scaffold(
          body: OrgPaymentPage(
            paymentId: s.pathParameters['id']!,
            args: s.extra as OrgPaymentArgs?,
          ),
        ),
      ),
    ],
  );
  return MultiBlocProvider(
    providers: [
      BlocProvider<AuthCubit>.value(value: auth),
      BlocProvider<OrganizationsCubit>.value(value: orgs),
    ],
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: buildUiTheme(UiTheme.light),
      locale: const Locale('es'),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en'), Locale('es')],
      routerConfig: router,
    ),
  );
}

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  Size size = _phone,
  List<String> caps = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(home, caps: caps));
  await tester.pumpAndSettle();
}

Dashboard _dashboard({
  Map<String, int> byStatus = const {'CONFIRMED': 6, 'ATTENDED': 3, 'CANCELLED': 1},
  int newPatients = 4,
}) => Dashboard.fromJson({
  'granularity': 'DAY',
  'from': '2026-10-29',
  'to': '2026-11-27',
  'timezone': 'America/Mexico_City',
  'appointmentsByStatus': byStatus,
  'newPatients': newPatients,
  'series': [
    for (var i = 0; i < 30; i++)
      {
        'period': '2026-11-${(i % 27 + 1).toString().padLeft(2, '0')}',
        'appointmentsByStatus': {'CONFIRMED': i % 3},
        'newPatients': i % 2,
      },
  ],
  'doctors': [
    {
      'doctorUserId': 'd1',
      'name': 'QA Medico1',
      'bookedMinutes': 150,
      'appointments': 5,
      'availableMinutes': 600,
      'occupancy': 0.25,
    },
    {
      'doctorUserId': 'd2',
      'name': 'QA Medico2',
      'bookedMinutes': 30,
      'appointments': 1,
      'availableMinutes': 0,
    },
  ],
});

AuditRecord _record(
  String action, {
  String result = 'PERMITIDO',
  String actor = 'Ana Torres',
  int hour = 10,
  Map<String, dynamic> details = const {},
  String resource = 'pat_123',
}) => AuditRecord.fromJson({
  'eventId': 'evt_$action$hour',
  'occurredAt': '2026-11-27T${hour.toString().padLeft(2, '0')}:15:00',
  'action': action,
  'result': result,
  'actorId': 'usr_ana',
  'actorName': actor,
  'organizationId': 'org',
  'resource': resource,
  'correlationId': 'corr-1',
  'ipAddress': '10.0.0.1',
  'details': details,
});

PaymentView _payment(
  String id, {
  String status = 'SUCCEEDED',
  int amount = 65000,
  int refunded = 0,
}) => PaymentView.fromJson({
  'paymentId': id,
  'organizationId': 'org',
  'appointmentId': 'apt_$id',
  'patientId': 'pat_1',
  'provider': 'stripe',
  'amountMinor': amount,
  'currency': 'MXN',
  'status': status,
  'createdAt': '2026-11-27T10:05:00',
  'confirmedAt': '2026-11-27T10:06:00',
  'refundedAmountMinor': refunded,
});

Appointment _appointment(String id, String patient) => Appointment.fromJson({
  'appointmentId': id,
  'organizationId': 'org',
  'patientId': 'pat_1',
  'patientName': patient,
  'doctorUserId': 'd1',
  'doctorName': 'QA Medico1',
  'serviceId': 'srv_1',
  'serviceName': 'Consulta general',
  'date': '2026-11-28',
  'time': '10:00',
  'status': 'CONFIRMED',
});

void main() {
  setUpAll(() {
    registerFallbackValue(DateTime(2026));
    registerFallbackValue(const AuditFilters());
  });

  setUp(() async {
    await serviceLocator.reset();
    _admin = _Admin();
    _payments = _Payments();
    _scheduling = _Scheduling();
    final members = _Members();
    when(
      () => members.getMembers(
        organizationId: any(named: 'organizationId'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) async => const FailureResult(_Fail('sin equipo')));
    serviceLocator
      ..registerSingleton<AdministrationRepository>(_admin)
      ..registerSingleton<PaymentsRepository>(_payments)
      ..registerSingleton<SchedulingRepository>(_scheduling)
      ..registerSingleton<MembershipsRepository>(members);
    clearOrgPaymentAppointments();
  });

  group('Indicadores', () {
    void dashboard(Dashboard d) => when(
      () => _admin.dashboard(
        any(),
        granularity: any(named: 'granularity'),
        from: any(named: 'from'),
        to: any(named: 'to'),
      ),
    ).thenAnswer((_) async => Success(d));

    test('etiquetas de ocupación y rango', () {
      final d = _dashboard().doctors;
      expect(occupancyLabel(d[0]), '25 %');
      expect(occupancyLabel(d[1]), isNull);
      expect(
        occupancyLabel(
          DoctorOccupancy.fromJson({
            'doctorUserId': 'x',
            'bookedMinutes': 1,
            'availableMinutes': 600,
            'occupancy': 0.002,
          }),
        ),
        'Menos de 1 %',
      );
      expect(timezoneLabel('America/Mexico_City'), 'Ciudad de México');
    });

    testWidgets('muestra el total de citas, la composición y la ocupación', (tester) async {
      dashboard(_dashboard());
      await _pump(tester, IndicatorsPage(now: () => _now));
      expect(find.text('Indicadores'), findsOneWidget);
      expect(find.text('10'), findsWidgets);
      expect(find.text('Confirmadas'), findsOneWidget);
      expect(find.text('Atendidas'), findsOneWidget);
      expect(find.textContaining('Sin citas:'), findsOneWidget);
      expect(find.text('Pacientes nuevos'), findsWidgets);
      expect(find.text('Cobrado en línea'), findsNothing);
      await tester.scrollUntilVisible(find.text('QA Medico2'), 200);
      expect(find.text('25 %'), findsOneWidget);
      expect(find.textContaining('Sin horario en el periodo'), findsOneWidget);
    });

    testWidgets('sin citas ni pacientes muestra el vacío', (tester) async {
      dashboard(_dashboard(byStatus: const {}, newPatients: 0));
      await _pump(tester, IndicatorsPage(now: () => _now));
      expect(find.text('Sin citas en este periodo'), findsOneWidget);
    });

    testWidgets('cambiar a 12 meses pide por mes', (tester) async {
      dashboard(_dashboard());
      await _pump(tester, IndicatorsPage(now: () => _now), size: _wide);
      await tester.tap(find.text('12 meses'));
      await tester.pumpAndSettle();
      verify(
        () => _admin.dashboard(
          'org',
          granularity: 'MONTH',
          from: any(named: 'from'),
          to: any(named: 'to'),
        ),
      ).called(1);
    });
  });

  group('Auditoría', () {
    void day(List<AuditRecord> records) => when(
      () => _admin.byDay(
        any(),
        day: any(named: 'day'),
        filters: any(named: 'filters'),
        nextToken: any(named: 'nextToken'),
      ),
    ).thenAnswer((_) async => Success(AuditPage(records, null)));

    test('etiquetas en palabras', () {
      expect(auditDayLabel(DateTime(2026, 11, 27), _now), 'Hoy, 27 nov');
      expect(auditDayLabel(DateTime(2026, 11, 26), _now), 'Ayer, 26 nov');
      expect(auditResourceLabel('pat_1'), 'Ficha de un paciente');
      expect(auditResourceLabel('AUDIT#2026-11-27'), 'Registros del 27 nov');
      expect(auditResourceLabel('xyz'), isNull);
      expect(auditDenialLabel('SIN_CAPACIDAD'), 'Le falta el permiso para hacerlo');
    });

    testWidgets('agrupa por hora y sólo marca lo denegado', (tester) async {
      day([
        _record('PatientViewed', hour: 11),
        _record(
          'ClinicalHistoryViewed',
          result: 'DENEGADO',
          hour: 9,
          details: const {'motivo': 'SIN_ACCESO_VIGENTE'},
          resource: 'HISTORIAL',
        ),
      ]);
      await _pump(tester, AuditTrailPage(now: () => _now));
      expect(find.text('Hoy, 27 nov'), findsOneWidget);
      expect(find.text('11:00 – 12:00'), findsOneWidget);
      expect(find.text('09:00 – 10:00'), findsOneWidget);
      expect(find.text('Denegado'), findsOneWidget);
      expect(find.text('Permitido'), findsNothing);
      expect(find.text('No tenía un acceso vigente al expediente'), findsOneWidget);
    });

    testWidgets('el detalle lleva a la actividad de la persona', (tester) async {
      day([_record('PatientViewed')]);
      when(
        () => _admin.byActor(
          any(),
          any(),
          from: any(named: 'from'),
          to: any(named: 'to'),
          filters: any(named: 'filters'),
          nextToken: any(named: 'nextToken'),
        ),
      ).thenAnswer((_) async => Success(AuditPage([_record('PatientUpdated')], null)));
      await _pump(tester, AuditTrailPage(now: () => _now));
      await tester.tap(find.text(auditActionLabel('PatientViewed')));
      await tester.pumpAndSettle();
      expect(find.text('DATOS TÉCNICOS'), findsOneWidget);
      expect(find.text('10.0.0.1'), findsOneWidget);
      await tester.tap(find.text('Ver toda su actividad'));
      await tester.pumpAndSettle();
      expect(find.text(auditActionLabel('PatientUpdated')), findsOneWidget);
      verify(
        () => _admin.byActor(
          'org',
          'usr_ana',
          from: any(named: 'from'),
          to: any(named: 'to'),
          filters: any(named: 'filters'),
          nextToken: any(named: 'nextToken'),
        ),
      ).called(1);
    });

    testWidgets('por persona sin elegir muestra el vacío', (tester) async {
      day(const []);
      await _pump(tester, AuditTrailPage(now: () => _now));
      expect(find.text('Sin registros'), findsOneWidget);
      await tester.tap(find.text('Por persona'));
      await tester.pumpAndSettle();
      expect(find.text('Elige a una persona'), findsOneWidget);
    });

    testWidgets('filtrar denegados manda el filtro y muestra el chip', (tester) async {
      day([_record('PatientViewed')]);
      await _pump(tester, AuditTrailPage(now: () => _now));
      await tester.tap(find.text('Filtros'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Denegados'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicar'));
      await tester.pumpAndSettle();
      expect(find.text('Quitar filtros'), findsOneWidget);
      final filters = verify(
        () => _admin.byDay(
          'org',
          day: any(named: 'day'),
          filters: captureAny(named: 'filters'),
          nextToken: any(named: 'nextToken'),
        ),
      ).captured.cast<AuditFilters>();
      expect(filters.any((f) => f.result == 'DENEGADO'), isTrue);
    });
  });

  group('Pagos', () {
    const caps = [PaymentCaps.read, PaymentCaps.refund];

    void list(List<PaymentView> items) {
      when(
        () => _payments.orgPayments(
          any(),
          from: any(named: 'from'),
          to: any(named: 'to'),
          status: any(named: 'status'),
          limit: any(named: 'limit'),
          nextToken: any(named: 'nextToken'),
        ),
      ).thenAnswer((_) async => Success(PaymentsPageResult(payments: items, nextToken: null)));
      when(() => _scheduling.appointment(any(), any())).thenAnswer((i) async {
        final id = i.positionalArguments[1] as String;
        return id == 'apt_pay_1'
            ? Success(_appointment(id, 'Lucía Hernández Ruiz'))
            : const FailureResult(_Fail('no'));
      });
    }

    void detail(PaymentView p) =>
        when(() => _payments.orgPaymentDetail(any(), p.paymentId)).thenAnswer(
          (_) async => Success(
            PaymentDetail.fromJson({
              'payment': {
                'paymentId': p.paymentId,
                'appointmentId': p.appointmentId,
                'amountMinor': p.amountMinor,
                'currency': 'MXN',
                'status': p.status,
                'provider': 'stripe',
              },
              'events': [
                {'type': 'PAYMENT_CREATED', 'occurredAt': '2026-11-27T10:05:00'},
                {'type': 'PAYMENT_SUCCEEDED', 'occurredAt': '2026-11-27T10:06:00'},
              ],
              'refunds': <dynamic>[],
            }),
          ),
        );

    testWidgets('la fila trae al paciente y el servicio de la cita', (tester) async {
      list([_payment('pay_1'), _payment('pay_2', status: 'PENDING', amount: 30000)]);
      await _pump(tester, OrgPaymentsPage(now: () => _now), caps: caps);
      expect(find.text('Lucía Hernández Ruiz'), findsOneWidget);
      expect(find.text('Consulta general · QA Medico1'), findsOneWidget);
      expect(find.text('Pago de cita'), findsOneWidget);
      expect(find.text('Confirmado'), findsOneWidget);
      expect(find.textContaining('Esperando el pago'), findsOneWidget);
      expect(find.text('HOY · 27 NOV'), findsOneWidget);
      expect(find.text(r'$650.00'), findsWidgets);
    });

    testWidgets('el detalle abre a pantalla completa y valida el reembolso', (tester) async {
      final p = _payment('pay_1');
      list([p]);
      detail(p);
      await _pump(tester, OrgPaymentsPage(now: () => _now), caps: caps);
      await tester.tap(find.text('Lucía Hernández Ruiz'));
      await tester.pumpAndSettle();
      expect(find.text('Stripe confirmó el cobro'), findsOneWidget);
      await tester.tap(find.text('Reembolsar'));
      await tester.pumpAndSettle();
      expect(find.text('Reembolsar a Lucía Hernández'), findsOneWidget);
      await tester.tap(find.text('Una parte'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byWidgetPredicate((w) => w is UiField && w.label == 'Monto').first,
        '900',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Puedes devolver hasta'), findsOneWidget);
      expect(find.text(r'Reembolsar $900.00'), findsNothing);
      verifyNever(
        () => _payments.createRefund(
          any(),
          any(),
          amountMinor: any(named: 'amountMinor'),
          reason: any(named: 'reason'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      );
    });

    testWidgets('conciliación sin pendientes dice que todo cuadra', (tester) async {
      list(const []);
      when(
        () => _payments.orgReconciliation(
          any(),
          limit: any(named: 'limit'),
          nextToken: any(named: 'nextToken'),
        ),
      ).thenAnswer((_) async => Success(ReconciliationView.fromJson(const {})));
      await _pump(
        tester,
        OrgPaymentsPage(now: () => _now, initialTab: 'conciliacion'),
        caps: caps,
      );
      expect(find.text('Todo cuadra'), findsOneWidget);
    });

    testWidgets('conciliación explica la cita que no cuadra', (tester) async {
      list(const []);
      when(
        () => _payments.orgReconciliation(
          any(),
          limit: any(named: 'limit'),
          nextToken: any(named: 'nextToken'),
        ),
      ).thenAnswer(
        (_) async => Success(
          ReconciliationView.fromJson(const {
            'mismatchedAppointments': [
              {
                'paymentId': 'pay_1',
                'appointmentId': 'apt_pay_1',
                'paymentStatus': 'SUCCEEDED',
                'appointmentStatus': 'SCHEDULED',
              },
            ],
          }),
        ),
      );
      await _pump(
        tester,
        OrgPaymentsPage(now: () => _now, initialTab: 'conciliacion'),
        caps: caps,
      );
      expect(find.text('Citas que no cuadran'), findsOneWidget);
      expect(find.text('Lucía Hernández Ruiz'), findsOneWidget);
      expect(find.textContaining('la cita está por confirmar'), findsOneWidget);
      expect(find.text('Revisar'), findsWidgets);
    });

    testWidgets('en escritorio el detalle va al lado', (tester) async {
      final p = _payment('pay_1');
      list([p]);
      detail(p);
      await _pump(
        tester,
        OrgPaymentsPage(now: () => _now),
        size: _wide,
        caps: caps,
      );
      expect(find.text('Stripe confirmó el cobro'), findsOneWidget);
      expect(find.textContaining('Referencia pay_1'), findsOneWidget);
    });
  });
}

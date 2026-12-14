import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/clinical/domain/clinical_models.dart';
import 'package:medi_ops_frontend/features/clinical/infrastructure/clinical_repository.dart';
import 'package:medi_ops_frontend/features/clinical/presentation/components/subject_access_widgets.dart';
import 'package:medi_ops_frontend/features/patients/domain/patient_models.dart';
import 'package:medi_ops_frontend/features/patients/infrastructure/patients_repository.dart';
import 'package:medi_ops_frontend/features/patients/presentation/pages/my_data_page.dart';
import 'package:medi_ops_frontend/features/patients/presentation/pages/my_patient_page.dart';
import 'package:medi_ops_frontend/features/payments/domain/payments_models.dart';
import 'package:medi_ops_frontend/features/payments/infrastructure/payments_repository.dart';
import 'package:medi_ops_frontend/features/payments/presentation/components/patient_payment_widgets.dart';
import 'package:medi_ops_frontend/features/payments/presentation/pages/my_payments_page.dart';
import 'package:medi_ops_frontend/features/prescriptions/domain/prescription_models.dart';
import 'package:medi_ops_frontend/features/prescriptions/infrastructure/prescriptions_repository.dart';
import 'package:medi_ops_frontend/features/scheduling/domain/scheduling_models.dart';
import 'package:medi_ops_frontend/features/scheduling/infrastructure/scheduling_repository.dart';
import 'package:medi_ops_frontend/l10n/app_localizations.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Clinical extends Mock implements ClinicalRepository {}

class _Patients extends Mock implements PatientsRepository {}

class _Prescriptions extends Mock implements PrescriptionsRepository {}

class _Payments extends Mock implements PaymentsRepository {}

class _Scheduling extends Mock implements SchedulingRepository {}

const _phone = Size(412, 915);
const _wide = Size(1440, 1000);
final _now = DateTime(2026, 11, 28, 9);

late _Clinical _clinical;
late _Patients _patients;
late _Prescriptions _rx;
late _Payments _payments;
late _Scheduling _scheduling;

final _mine = MyPatient.fromJson({
  'patient': {
    'patientId': 'p1',
    'fullName': 'Ana Expediente',
    'birthDate': '1985-06-01',
    'phone': '5512345678',
    'email': 'ana@example.com',
    'emailVerified': true,
  },
  'guardians': [
    {
      'guardianUserId': 'g1',
      'guardianName': 'QA Tutor',
      'relationType': 'PADRE_MADRE',
      'status': 'ACTIVE',
      'since': '2026-01-01',
      'enabledActions': ['viewAppointments', 'manageAppointments', 'viewHistory'],
    },
  ],
});

DoctorAccess _access(String doctor, String status, {String id = 'd2'}) => DoctorAccess.fromJson({
  'patientId': 'p1',
  'organizationId': 'o1',
  'organizationName': 'Clínica Sana',
  'doctorUserId': id,
  'doctorName': doctor,
  'status': status,
  'scope': 'COMPLETO',
  'reason': 'Valoración de seguimiento.',
  'requestedDays': 90,
  'requestedAt': '2026-11-27T10:00:00',
  'expiresAt': status == 'ACTIVE' ? '2027-02-25T10:00:00' : null,
  'resolvedAt': status == 'REVOKED' ? '2026-11-20T10:00:00' : null,
});

final _history = [
  HistoryOrganization.fromJson({
    'organizationId': 'o1',
    'organizationName': 'Clínica Sana',
    'notes': [
      {
        'noteId': 'n1',
        'version': 2,
        'title': 'Consulta de seguimiento',
        'content': 'Dolor torácico leve al esfuerzo.',
        'authorName': 'QA Medico2',
        'noteDate': '2026-11-27T12:31:00',
        'editReason': 'Se agrega el ECG',
        'attachments': [
          {'attachmentId': 'at1', 'fileName': 'ecg.pdf', 'sizeBytes': 2048},
        ],
      },
    ],
  }),
];

Appointment _appt(String id, String service, String doctor) => Appointment(
  appointmentId: id,
  organizationId: 'o1',
  patientId: 'p1',
  patientName: '',
  doctorUserId: 'd1',
  doctorName: doctor,
  serviceId: 's1',
  serviceName: service,
  date: '2026-11-28',
  time: '10:00',
  durationMin: 30,
  modality: 'PRESENCIAL',
  status: 'CONFIRMED',
  organizationName: 'Clínica Sana',
  requiresPayment: true,
);

PaymentView _pay(String id, String status, {int refunded = 0, String appt = 'a1'}) =>
    PaymentView.fromJson({
      'paymentId': id,
      'appointmentId': appt,
      'amountMinor': 65000,
      'currency': 'MXN',
      'status': status,
      'createdAt': '2026-11-26T18:41:00',
      'confirmedAt': '2026-11-26T18:44:00',
      'refundedAmountMinor': refunded,
    });

Future<void> _pump(WidgetTester tester, String initial, {Size size = _phone}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
        path: '/profile/patient',
        builder: (_, state) => Scaffold(
          body: MyPatientPage(
            initialTab: RecordTab.parse(state.uri.queryParameters['ver']),
            now: _now,
          ),
        ),
        routes: [
          GoRoute(
            path: 'datos',
            builder: (_, _) => const Scaffold(body: MyDataPage()),
          ),
        ],
      ),
      GoRoute(
        path: '/mis-pagos',
        builder: (_, _) => Scaffold(body: MyPaymentsPage(now: _now)),
        routes: [
          GoRoute(
            path: 'pago/:id',
            builder: (_, state) => Scaffold(
              body: PaymentReceiptPage(
                paymentId: state.pathParameters['id']!,
                args: state.extra as PaymentReceiptArgs?,
              ),
            ),
          ),
        ],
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
}

void main() {
  setUp(() {
    _clinical = _Clinical();
    _patients = _Patients();
    _rx = _Prescriptions();
    _payments = _Payments();
    _scheduling = _Scheduling();
    serviceLocator
      ..registerSingleton<ClinicalRepository>(_clinical)
      ..registerSingleton<PatientsRepository>(_patients)
      ..registerSingleton<PrescriptionsRepository>(_rx)
      ..registerSingleton<PaymentsRepository>(_payments)
      ..registerSingleton<SchedulingRepository>(_scheduling);
    when(() => _patients.me()).thenAnswer((_) async => Success(_mine));
    when(
      () => _clinical.history(patientId: any(named: 'patientId')),
    ).thenAnswer((_) async => Success(_history));
    when(() => _clinical.subjectAccesses(patientId: any(named: 'patientId'))).thenAnswer(
      (_) async =>
          Success([_access('QA Medico2', 'PENDING'), _access('QA Medico1', 'REVOKED', id: 'd1')]),
    );
    when(
      () => _clinical.subjectVitals(
        patientId: any(named: 'patientId'),
        from: any(named: 'from'),
      ),
    ).thenAnswer((_) async => const Success((<VitalTypeInfo>[], <OrganizationVitals>[])));
    when(() => _rx.forSubject(patientId: any(named: 'patientId'))).thenAnswer(
      (_) async => Success([
        SubjectPrescriptionGroup(
          organizationId: 'o1',
          organizationName: 'Clínica Sana',
          prescriptions: [
            Prescription.fromJson({
              'prescriptionId': 'rx1',
              'doctorName': 'QA Medico1',
              'code': 'KPT8-JJKR-GJZK',
              'issuedAt': '2026-11-27T16:43:00',
              'medications': [
                {'name': 'Losartán', 'presentation': 'Tabletas 50 mg', 'dose': '1 tableta'},
              ],
              'instructions': 'Tomar por la mañana.',
            }),
          ],
        ),
      ]),
    );
  });

  tearDown(() => serviceLocator.reset());

  test('la vigencia nunca pasa de lo que pide el médico', () {
    expect(grantOptions(90), [7, 30, 90]);
    expect(grantOptions(60), [7, 30, 60]);
    expect(grantOptions(7), [7]);
    expect(grantOptions(365), [7, 30, 90, 180, 365]);
  });

  group('Mi expediente', () {
    testWidgets('la solicitud arriba y las notas que comparte el médico', (tester) async {
      await _pump(tester, '/profile/patient');
      expect(find.text('Mi expediente'), findsOneWidget);
      expect(find.text('Mis datos'), findsOneWidget);
      expect(find.text('QA Medico2 pide ver tu expediente'), findsOneWidget);
      expect(find.text('Consulta de seguimiento'), findsOneWidget);
      expect(find.textContaining('corregida'), findsWidgets);
      expect(find.textContaining('versión'), findsNothing);
      expect(find.text('Corregida: Se agrega el ECG'), findsOneWidget);
      expect(find.text('ecg.pdf'), findsOneWidget);
      expect(find.textContaining('La ve el paciente'), findsNothing);
    });

    testWidgets('revisar: dar acceso por menos tiempo del que pide', (tester) async {
      when(
        () => _clinical.decideAsSubject(
          any(),
          any(),
          grant: any(named: 'grant'),
          reason: any(named: 'reason'),
          days: any(named: 'days'),
          patientId: any(named: 'patientId'),
        ),
      ).thenAnswer((_) async => Success(_access('QA Medico2', 'ACTIVE')));
      await _pump(tester, '/profile/patient');
      await tester.tap(find.text('Revisar'));
      await tester.pumpAndSettle();
      expect(find.text('¿Dar acceso a QA Medico2?'), findsOneWidget);
      expect(find.text('Dar acceso por 90 días'), findsOneWidget);
      await tester.tap(find.text('30 días'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dar acceso por 30 días'));
      await tester.pumpAndSettle();
      verify(
        () => _clinical.decideAsSubject(
          'o1',
          'd2',
          grant: true,
          reason: '',
          days: 30,
          patientId: null,
        ),
      ).called(1);
      expect(find.textContaining('Le diste acceso a QA Medico2'), findsOneWidget);
    });

    testWidgets('rechazar pide el motivo en su propio paso', (tester) async {
      when(
        () => _clinical.decideAsSubject(
          any(),
          any(),
          grant: any(named: 'grant'),
          reason: any(named: 'reason'),
          days: any(named: 'days'),
          patientId: any(named: 'patientId'),
        ),
      ).thenAnswer((_) async => Success(_access('QA Medico2', 'REJECTED')));
      await _pump(tester, '/profile/patient?ver=acceso');
      expect(find.text('Por decidir'), findsOneWidget);
      expect(find.text('Ningún médico tiene acceso ahora.'), findsOneWidget);
      expect(find.text('Acceso quitado el 20 nov'), findsOneWidget);
      await tester.tap(find.text('Revisar solicitud'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rechazar'));
      await tester.pumpAndSettle();
      expect(find.text('Rechazar la solicitud'), findsOneWidget);
      await tester.tap(find.text('Rechazar solicitud'));
      await tester.pumpAndSettle();
      verifyNever(
        () => _clinical.decideAsSubject(
          any(),
          any(),
          grant: any(named: 'grant'),
          reason: any(named: 'reason'),
          days: any(named: 'days'),
          patientId: any(named: 'patientId'),
        ),
      );
      await tester.enterText(find.byType(TextField), 'Prefiero a mi médico.');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rechazar solicitud'));
      await tester.pumpAndSettle();
      verify(
        () => _clinical.decideAsSubject(
          'o1',
          'd2',
          grant: false,
          reason: 'Prefiero a mi médico.',
          days: null,
          patientId: null,
        ),
      ).called(1);
    });

    testWidgets('quitar un acceso vigente con su motivo', (tester) async {
      when(() => _clinical.subjectAccesses(patientId: any(named: 'patientId'))).thenAnswer(
        (_) async => Success([_access('QA Medico2', 'ACTIVE'), _access('QA Medico2', 'REVOKED')]),
      );
      when(
        () => _clinical.revokeAsSubject(any(), any(), any(), patientId: any(named: 'patientId')),
      ).thenAnswer((_) async => Success(_access('QA Medico2', 'REVOKED')));
      await _pump(tester, '/profile/patient?ver=acceso');
      expect(find.text('Expediente completo · hasta el 25 feb 2027'), findsOneWidget);
      // Ya tiene acceso: su revocación anterior no se repite abajo.
      expect(find.text('Ya no pueden verlo'), findsNothing);
      await tester.tap(find.text('Quitar acceso'));
      await tester.pumpAndSettle();
      expect(find.text('¿Quitar el acceso a QA Medico2?'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Terminó mi tratamiento');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quitar acceso').last);
      await tester.pumpAndSettle();
      verify(
        () => _clinical.revokeAsSubject('o1', 'd2', 'Terminó mi tratamiento', patientId: null),
      ).called(1);
    });

    testWidgets('recetas con su código y su PDF', (tester) async {
      await _pump(tester, '/profile/patient?ver=recetas');
      expect(find.text('Losartán Tabletas 50 mg'), findsOneWidget);
      expect(find.text('Vigente'), findsOneWidget);
      expect(find.text('Ver PDF'), findsOneWidget);
      expect(find.textContaining('Código KPT8'), findsOneWidget);
    });

    testWidgets('mis datos: contacto, quién me representa y ajustes', (tester) async {
      await _pump(tester, '/profile/patient/datos');
      expect(find.text('1 jun 1985'), findsOneWidget);
      expect(find.text('Verificado'), findsOneWidget);
      expect(find.text('Verificar'), findsOneWidget);
      expect(find.textContaining('Ve y gestiona tus citas y ve tu historial.'), findsOneWidget);
      expect(find.text('Avisos y recordatorios'), findsOneWidget);
      expect(find.text('Botón de pánico'), findsOneWidget);
    });
  });

  group('Mis pagos', () {
    setUp(() {
      when(() => _payments.myPayments(nextToken: any(named: 'nextToken'))).thenAnswer(
        (_) async => Success(
          PaymentsPageResult(
            payments: [
              _pay('pay1', 'SUCCEEDED', refunded: 15000),
              _pay('pay2', 'FAILED'),
              _pay('pay3', 'SUCCEEDED', appt: 'desconocida'),
            ],
          ),
        ),
      );
      when(() => _payments.myPaymentDetail(any())).thenAnswer(
        (_) async => Success(
          PaymentDetail.fromJson({
            'payment': _payJson,
            'events': [
              {'type': 'PAYMENT_CREATED', 'occurredAt': '2026-11-26T18:41:00'},
              {'type': 'CHECKOUT_CREATED', 'occurredAt': '2026-11-26T18:41:00'},
              {'type': 'PAYMENT_SUCCEEDED', 'occurredAt': '2026-11-26T18:44:00'},
              {'type': 'APPOINTMENT_CONFIRMED', 'occurredAt': '2026-11-26T18:44:00'},
              {'type': 'RECONCILIATION_FLAGGED', 'occurredAt': '2026-11-26T18:45:00'},
            ],
            'refunds': [
              {
                'amountMinor': 15000,
                'status': 'SUCCEEDED',
                'createdAt': '2026-11-27T10:00:00',
                'updatedAt': '2026-11-27T11:00:00',
              },
            ],
          }),
        ),
      );
      when(
        () => _scheduling.subjectAppointments(
          patientId: any(named: 'patientId'),
          past: any(named: 'past'),
        ),
      ).thenAnswer(
        (_) async => Success(
          SubjectAppointments(
            patientName: 'Ana',
            appointments: [_appt('a1', 'Consulta presencial', 'QA Medico1')],
            organizations: const [],
          ),
        ),
      );
      when(() => _scheduling.guardianAgenda()).thenAnswer((_) async => const Success([]));
    });

    testWidgets('cada pago dice de qué fue y cómo quedó', (tester) async {
      await _pump(tester, '/mis-pagos');
      expect(find.text('Noviembre 2026'), findsOneWidget);
      expect(find.text('Consulta presencial · QA Medico1'), findsNWidgets(2));
      expect(find.text('Pago de cita'), findsOneWidget);
      expect(find.text('Pagado'), findsNWidgets(2));
      expect(find.text('No se completó'), findsOneWidget);
      expect(find.textContaining('Te devolvieron \$150.00'), findsOneWidget);
      expect(find.textContaining('pay1'), findsNothing);
    });

    testWidgets('el recibo cuenta qué pasó sin jerga', (tester) async {
      await _pump(tester, '/mis-pagos');
      await tester.tap(find.text('No se completó'));
      await tester.pumpAndSettle();
      expect(find.text('Pago'), findsOneWidget);
      expect(find.text('Iniciaste el pago'), findsOneWidget);
      expect(find.text('El banco aprobó el cobro'), findsOneWidget);
      expect(find.text('Tu cita quedó confirmada'), findsOneWidget);
      expect(find.textContaining('PAYMENT'), findsNothing);
      expect(find.textContaining('Te lo devolvieron'), findsOneWidget);
      expect(find.textContaining('Referencia para soporte'), findsOneWidget);
    });

    testWidgets('en la ventana ancha el recibo va a la derecha', (tester) async {
      await _pump(tester, '/mis-pagos', size: _wide);
      expect(find.text('\$650.00 MXN'), findsOneWidget);
      expect(find.text('Qué pasó'), findsOneWidget);
      expect(find.text('Cita'), findsOneWidget);
    });

    test('el estado en palabras del paciente', () {
      expect(patientPaymentStatus(_pay('x', 'SUCCEEDED')).$1, 'Pagado');
      expect(patientPaymentStatus(_pay('x', 'PENDING')).$1, 'Pendiente');
      expect(patientPaymentStatus(_pay('x', 'REFUNDED')).$1, 'Reembolsado');
    });
  });
}

final _payJson = {
  'paymentId': 'pay2',
  'appointmentId': 'a1',
  'amountMinor': 65000,
  'currency': 'MXN',
  'status': 'SUCCEEDED',
  'createdAt': '2026-11-26T18:41:00',
  'confirmedAt': '2026-11-26T18:44:00',
};

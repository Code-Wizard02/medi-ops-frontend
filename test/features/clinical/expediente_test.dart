import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/core/domain/entities/paginated_list.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/auth_session.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/user.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_state.dart';
import 'package:medi_ops_frontend/features/clinical/domain/clinical_models.dart';
import 'package:medi_ops_frontend/features/clinical/infrastructure/clinical_repository.dart';
import 'package:medi_ops_frontend/features/clinical/presentation/pages/my_patients_page.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_cubit.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_state.dart';
import 'package:medi_ops_frontend/features/patients/domain/patient_models.dart';
import 'package:medi_ops_frontend/features/patients/infrastructure/patients_repository.dart';
import 'package:medi_ops_frontend/features/patients/presentation/cubits/patient_record_cubit.dart';
import 'package:medi_ops_frontend/features/patients/presentation/pages/patient_detail_page.dart';
import 'package:medi_ops_frontend/features/prescriptions/domain/prescription_models.dart';
import 'package:medi_ops_frontend/features/prescriptions/infrastructure/prescriptions_repository.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/organization_context.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/user_profile.dart';
import 'package:medi_ops_frontend/features/scheduling/domain/scheduling_models.dart';
import 'package:medi_ops_frontend/features/scheduling/infrastructure/scheduling_repository.dart';
import 'package:medi_ops_frontend/features/telemedicine/domain/telemedicine_models.dart';
import 'package:medi_ops_frontend/features/telemedicine/infrastructure/telemedicine_repository.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme, ShadThemeData, ShadSlateColorScheme;

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Orgs extends MockCubit<OrganizationsState> implements OrganizationsCubit {}

class _Patients extends Mock implements PatientsRepository {}

class _Clinical extends Mock implements ClinicalRepository {}

class _Scheduling extends Mock implements SchedulingRepository {}

class _Prescriptions extends Mock implements PrescriptionsRepository {}

class _Telemedicine extends Mock implements TelemedicineRepository {}

class _Denied extends ClinicalFailure {
  const _Denied() : super('Sin acceso', code: 'SIN_ACCESO_CLINICO');
}

const _phone = Size(412, 915);
const _small = Size(360, 780);
const _wide = Size(1440, 900);

/// Sábado 12 de diciembre de 2026, 12:40.
final _now = DateTime(2026, 12, 12, 12, 40);

const _me = 'u-doc';

DoctorAccess _access(
  String status, {
  String scope = 'COMPLETO',
  String? source = 'CONSENTIMIENTO_PACIENTE',
  DateTime? expiresAt,
  String patientId = 'p-ana',
  String patientName = 'Ana Expediente',
  String doctor = _me,
  String? decisionReason,
}) => DoctorAccess(
  patientId: patientId,
  organizationId: 'org',
  doctorUserId: doctor,
  doctorName: doctor == _me ? 'QA Medico1' : 'Dra. Laura López',
  status: status,
  scope: scope,
  reason: 'Valoración de seguimiento por dolor torácico',
  requestedDays: 90,
  patientName: patientName,
  requestedAt: DateTime(2026, 12, 12, 12, 29),
  source: status == 'ACTIVE' ? source : null,
  expiresAt: expiresAt ?? DateTime(2027, 2, 25, 18),
  resolvedAt: DateTime(2026, 11, 27, 10),
  decisionReason: decisionReason,
);

ClinicalNote _note(String id, int version, {String author = _me, bool visible = true}) =>
    ClinicalNote(
      noteId: id,
      organizationId: 'org',
      version: version,
      title: 'Consulta de seguimiento $id',
      content: 'Paciente refiere dolor torácico leve al esfuerzo. TA 128/82.',
      authorUserId: author,
      authorName: 'QA Medico1',
      createdBy: author,
      visibleToPatient: visible,
      noteDate: DateTime(2026, 11, 27, 12, 31),
      createdAt: DateTime(2026, 11, 27, 12, 31),
      editReason: version > 1 ? 'Se agrega el resultado del ECG' : null,
    );

final _notes = [_note('n1', 2), _note('n2', 1, visible: false)];

const _attachment = NoteAttachment(
  attachmentId: 'at1',
  noteId: 'n1',
  fileName: 'resultado-laboratorio.pdf',
  contentType: 'application/pdf',
  sizeBytes: 1024,
);

PatientRecord _record({bool active = true, Set<String> caps = const {PatientCaps.read}}) =>
    PatientRecord(
      patient: Patient(
        patientId: 'p-ana',
        fullName: 'Ana Expediente',
        birthDate: DateTime(1985, 6, 1),
        version: 1,
        hasLinkedAccount: true,
        document: const PatientDocument('CURP', 'EXAA850601MDFXXX01'),
      ),
      enrollment: EnrollmentInfo(
        status: active ? 'ACTIVE' : 'INACTIVE',
        createdAt: DateTime(2026, 11, 20),
      ),
      guardians: const [],
      capabilities: caps,
    );

Authenticated _session({String role = 'DOCTOR', List<String> caps = const []}) {
  final id = role == 'DOCTOR' ? _me : 'u-otro';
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
          effectiveCapabilities: caps,
        ),
      ],
    ),
  );
}

const _doctorCaps = [
  PatientCaps.read,
  PatientCaps.write,
  ClinicalCaps.notesRead,
  ClinicalCaps.notesWrite,
  ClinicalCaps.vitalsCreate,
];

late _Patients _patients;
late _Clinical _clinical;
late _Scheduling _scheduling;
late _Prescriptions _prescriptions;
late _Telemedicine _telemedicine;

Prescription _rx(String code, {String doctor = _me, bool cancelled = false}) => Prescription(
  prescriptionId: 'rx-$code',
  patientId: 'p-ana',
  patientName: 'Ana Expediente',
  organizationId: 'org',
  organizationName: 'Clínica E3',
  doctorUserId: doctor,
  doctorName: doctor == _me ? 'QA Medico1' : 'Dra. Laura López',
  doctorLicense: '123',
  code: code,
  issuedAt: DateTime(2026, 11, 27, 16, 43),
  status: cancelled ? 'CANCELLED' : 'ACTIVE',
  medications: const [
    MedicationLine(
      name: 'Losartán',
      presentation: 'Tabletas 50 mg',
      dose: '1 tableta',
      route: 'Oral',
      frequency: 'Cada 24 horas',
      duration: '30 días',
    ),
  ],
  instructions: 'Tomar por la mañana.',
  legend: '',
  cancelledAt: cancelled ? DateTime(2026, 11, 27, 16, 49) : null,
  cancelReason: cancelled ? 'Se cambia la dosis' : null,
);

Referral _ic(String status, {String reason = 'Segunda opinión sobre la presión arterial'}) =>
    Referral(
      referralId: 'ic-$status',
      patientId: 'p-ana',
      patientName: 'Ana Expediente',
      organizationId: 'org',
      requesterUserId: _me,
      requesterName: 'QA Medico1',
      receiverUserId: 'u-doc2',
      receiverName: 'QA Medico2',
      reason: reason,
      scope: 'NOTAS',
      days: 7,
      status: status,
      createdAt: DateTime(2026, 12, 11, 15, 31),
      expiresAt: DateTime(2026, 12, 18, 15, 31),
      responseReason: status == 'REJECTED' ? 'No es de mi especialidad' : null,
      conclusion: status == 'CLOSED' ? 'Soplo funcional; sin seguimiento.' : null,
    );

/// El acceso que devuelve el servidor; se cambia dentro de una prueba para simular la
/// recarga tras una acción.
PatientAccessView _view = const PatientAccessView(isDoctor: true, canAuthorize: false);

void _stubClinical({required bool notes}) {
  when(() => _clinical.accessView(any(), any())).thenAnswer((_) async => Success(_view));
  when(() => _clinical.notes(any(), any(), nextToken: any(named: 'nextToken'))).thenAnswer(
    (_) async => notes
        ? Success(PaginatedList(items: _notes))
        : const FailureResult<PaginatedList<ClinicalNote>>(_Denied()),
  );
}

Future<GoRouter> _pump(
  WidgetTester tester, {
  Size size = _phone,
  bool dark = false,
  String role = 'DOCTOR',
  List<String> caps = _doctorCaps,
  String initial = '/patients/p-ana',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = _Auth();
  whenListen(
    auth,
    const Stream<AuthState>.empty(),
    initialState: _session(role: role, caps: caps),
  );
  final orgs = _Orgs();
  whenListen(
    orgs,
    const Stream<OrganizationsState>.empty(),
    initialState: const ActiveOrganizationLoaded('org'),
  );
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
        path: '/patients',
        builder: (context, state) => const Scaffold(body: Text('Lista de pacientes')),
        routes: [
          GoRoute(
            path: ':patientId',
            builder: (context, state) => Scaffold(
              body: PatientDetailPage(
                patientId: state.pathParameters['patientId']!,
                backLabel: state.extra as String?,
                now: () => _now,
              ),
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/clinical/my-patients',
        builder: (context, state) => Scaffold(body: MyPatientsPage(now: () => _now)),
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
        // Las secciones que aún no pasan al sistema de diseño usan shadcn.
        builder: (context, child) => ShadTheme(
          data: ShadThemeData(
            brightness: dark ? Brightness.dark : Brightness.light,
            colorScheme: dark
                ? const ShadSlateColorScheme.dark()
                : const ShadSlateColorScheme.light(),
          ),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Un campo por su etiqueta; los obligatorios la llevan con « *».
Finder _field(String label) => find.ancestor(
  of: find.textContaining(RegExp('^${RegExp.escape(label)}( \\*)?\$'), findRichText: true),
  matching: find.byType(UiField),
);

/// El botón de una hoja o del encabezado por su texto.
Finder _button(String label) => find.widgetWithText(UiButton, label);

void main() {
  setUpAll(() => registerFallbackValue(DateTime(2026)));

  setUp(() {
    _patients = _Patients();
    _clinical = _Clinical();
    _scheduling = _Scheduling();
    final prescriptions = _prescriptions = _Prescriptions();
    final telemedicine = _telemedicine = _Telemedicine();
    serviceLocator
      ..registerSingleton<PatientsRepository>(_patients)
      ..registerSingleton<ClinicalRepository>(_clinical)
      ..registerSingleton<SchedulingRepository>(_scheduling)
      ..registerSingleton<PrescriptionsRepository>(prescriptions)
      ..registerSingleton<TelemedicineRepository>(telemedicine)
      ..registerFactory(() => PatientRecordCubit(_patients));
    when(() => _patients.record(any(), any())).thenAnswer((_) async => Success(_record()));
    when(() => _clinical.note(any(), any(), any())).thenAnswer(
      (i) async => Success(_note(i.positionalArguments[2] as String, 2).copyWithAttachments()),
    );
    when(
      () => _clinical.latestVitals(any(), any()),
    ).thenAnswer((_) async => const Success((null, [])));
    when(
      () => _clinical.vitalsSeries(any(), any(), from: any(named: 'from')),
    ).thenAnswer((_) async => const Success([]));
    when(
      () => _scheduling.patientAppointments(any(), any()),
    ).thenAnswer((_) async => const Success([]));
    when(() => _scheduling.catalog(any())).thenAnswer(
      (_) async => const Success(
        SchedulingCatalog(
          organizationId: 'org',
          organizationName: 'Clínica E3',
          timezone: 'America/Mexico_City',
          confirmation: 'AUTOMATICA',
          services: [],
          doctors: [],
        ),
      ),
    );
    when(
      () => prescriptions.forPatient(any(), any()),
    ).thenAnswer((_) async => const Success(PrescriptionPage([], null)));
    when(
      () => telemedicine.forPatient(any(), any()),
    ).thenAnswer((_) async => const Success(ReferralPage([], null)));
  });

  tearDown(() => serviceLocator.reset());

  group('Ficha · médico con acceso', () {
    setUp(() {
      _view = PatientAccessView(isDoctor: true, canAuthorize: false, mine: _access('ACTIVE'));
      _stubClinical(notes: true);
    });

    testWidgets('encabezado, acciones y pestañas del médico; sin «Mi acceso»', (tester) async {
      await _pump(tester);
      expect(find.text('Ana Expediente'), findsOneWidget);
      expect(find.text('41 años · CURP EXAA850601MDFXXX01'), findsOneWidget);
      expect(find.text('Asociación activa'), findsOneWidget);
      expect(find.text('Usa la app'), findsOneWidget);
      expect(find.text('Acceso vigente hasta el 25 feb'), findsOneWidget);
      for (final a in ['Nota', 'Signos', 'Receta', 'Cita', '2ª opinión']) {
        expect(
          find.bySemanticsLabel(
            a == 'Nota'
                ? 'Nueva nota'
                : a == '2ª opinión'
                ? 'Interconsulta'
                : a,
          ),
          findsWidgets,
        );
      }
      for (final t in ['Resumen', 'Expediente', 'Citas', 'Tratamiento']) {
        expect(find.text(t), findsWidgets);
      }
      expect(find.text('Mi acceso'), findsNothing);
      expect(find.text('Última nota'), findsOneWidget);
      expect(find.text('Próxima cita'), findsOneWidget);
      expect(find.text('Sin citas próximas.'), findsOneWidget);
      expect(find.text('Datos administrativos'), findsOneWidget);
    });

    testWidgets('el expediente abre la primera nota con su visibilidad, adjunto y acciones', (
      tester,
    ) async {
      await _pump(tester);
      await _tap(tester, find.text('Expediente').first);
      expect(find.text('Corregida: Se agrega el resultado del ECG'), findsOneWidget);
      expect(find.text('La ve el paciente'), findsOneWidget);
      expect(find.text('resultado-laboratorio.pdf'), findsOneWidget);
      expect(_button('Corregir'), findsOneWidget);
      expect(_button('Adjuntar'), findsOneWidget);
      expect(_button('Versiones'), findsOneWidget);
      // La segunda, plegada: título, una línea y la fecha; se despliega al tocarla.
      expect(find.text('Interna · sólo personal'), findsNothing);
      await _tap(tester, find.text('Consulta de seguimiento n2'));
      expect(find.text('Interna · sólo personal'), findsOneWidget);
    });

    testWidgets('«Nota» abre la hoja; sin título no guarda y dice por qué', (tester) async {
      when(
        () => _clinical.createNote(
          any(),
          any(),
          title: any(named: 'title'),
          content: any(named: 'content'),
          visibleToPatient: any(named: 'visibleToPatient'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer((_) async => Success(_note('n3', 1)));
      await _pump(tester);
      await _tap(tester, find.bySemanticsLabel('Nueva nota'));
      expect(find.text('Nueva nota clínica'), findsOneWidget);
      expect(find.text('Escribe el título de la nota'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), 'Control de presión');
      await tester.enterText(find.byType(TextField).at(1), 'TA 130/85, sin cambios.');
      await tester.pumpAndSettle();
      expect(find.text('Escribe el título de la nota'), findsNothing);
      await _tap(tester, find.byType(UiSwitch));
      await _tap(tester, _button('Guardar nota'));
      verify(
        () => _clinical.createNote(
          'org',
          'p-ana',
          title: 'Control de presión',
          content: 'TA 130/85, sin cambios.',
          visibleToPatient: false,
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).called(1);
      expect(find.text('Nota guardada en el expediente'), findsOneWidget);
      // Queda en la pestaña del expediente, con la nota abierta.
      expect(_button('Corregir'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('corregir pide el motivo; versiones marca la vigente', (tester) async {
      when(
        () => _clinical.versions(any(), any(), any()),
      ).thenAnswer((_) async => Success([_note('n1', 1), _note('n1', 2)]));
      await _pump(tester);
      await _tap(tester, find.text('Expediente').first);
      await _tap(tester, _button('Corregir'));
      expect(find.text('Corregir nota'), findsOneWidget);
      expect(find.text('Escribe el motivo de la corrección'), findsOneWidget);
      await _tap(tester, _button('Descartar'));
      await _tap(tester, _button('Versiones'));
      expect(find.text('Versiones de la nota'), findsOneWidget);
      expect(find.text('Vigente'), findsOneWidget);
      expect(find.text('Anterior'), findsOneWidget);
    });

    testWidgets('ventana ancha: acciones junto al nombre, sin la tira del teléfono', (
      tester,
    ) async {
      await _pump(tester, size: _wide);
      expect(_button('Nueva nota'), findsOneWidget);
      expect(_button('Interconsulta'), findsOneWidget);
      expect(find.text('2ª opinión'), findsNothing);
      expect(find.text('Pacientes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('360 en oscuro no se desborda', (tester) async {
      await _pump(tester, size: _small, dark: true);
      await _tap(tester, find.text('Expediente').first);
      expect(tester.takeException(), isNull);
    });
  });

  group('Ficha · tratamiento', () {
    setUp(() {
      _view = PatientAccessView(isDoctor: true, canAuthorize: false, mine: _access('ACTIVE'));
      _stubClinical(notes: true);
      when(() => _prescriptions.forPatient(any(), any())).thenAnswer(
        (_) async => Success(
          PrescriptionPage([
            _rx('KPT8-JJKR-GJZK'),
            _rx('QH4M-7RTA-PL2D', cancelled: true),
            _rx('NXND-3ZXE-WSCP', doctor: 'u-otra'),
          ], null),
        ),
      );
      when(() => _telemedicine.forPatient(any(), any())).thenAnswer(
        (_) async => Success(
          ReferralPage([
            _ic('PENDING'),
            _ic('REJECTED', reason: 'Valoración de un segundo caso'),
            _ic('CLOSED', reason: 'Valoración de soplo sistólico'),
          ], null),
        ),
      );
    });

    testWidgets('en el teléfono, segmentos con su cuenta y una lista a la vez', (tester) async {
      await _pump(tester);
      await _tap(tester, find.text('Tratamiento').first);
      expect(find.text('Recetas · 3'), findsOneWidget);
      expect(find.text('Interconsultas · 3'), findsOneWidget);
      // Receta: nombre con presentación, pauta, indicaciones y código sin partir.
      expect(find.text('Losartán Tabletas 50 mg'), findsNWidgets(3));
      expect(find.text('1 tableta · Oral · Cada 24 horas · 30 días'), findsNWidgets(3));
      expect(find.textContaining('Código KPT8‑JJKR‑GJZK'), findsOneWidget);
      expect(find.textContaining('27 nov a las 16:43'), findsNWidgets(3));
      expect(find.text('Cancelada · «Se cambia la dosis»'), findsNothing);
      expect(find.textContaining('Cancelada 27 nov a las 16:49'), findsOneWidget);
      // Sólo la propia y vigente se cancela; todas tienen PDF salvo la cancelada.
      expect(_button('Cancelar receta'), findsOneWidget);
      expect(_button('Ver PDF'), findsNWidgets(3));
      expect(_button('Emitir receta'), findsOneWidget);
      // La otra lista no se pinta hasta elegirla.
      expect(find.text('Segunda opinión sobre la presión arterial'), findsNothing);
      await _tap(tester, find.text('Interconsultas · 3'));
      expect(find.text('Segunda opinión sobre la presión arterial'), findsOneWidget);
      expect(find.text('Para QA Medico2 · Notas clínicas · 7 días'), findsNWidgets(3));
      expect(find.text('Pedida por QA Medico1 ayer a las 15:31 · vence el 18 dic'), findsOneWidget);
      expect(find.text('Rechazada · «No es de mi especialidad»'), findsOneWidget);
      expect(find.text('Soplo funcional; sin seguimiento.'), findsOneWidget);
      expect(_button('Solicitar'), findsOneWidget);
    });

    testWidgets('en la ventana ancha, recetas e interconsultas en dos columnas', (tester) async {
      await _pump(tester, size: _wide);
      await _tap(tester, find.text('Tratamiento').first);
      expect(find.text('Recetas · 3'), findsNothing);
      expect(find.text('Recetas'), findsOneWidget);
      expect(find.text('Interconsultas'), findsOneWidget);
      expect(find.text('Segunda opinión sobre la presión arterial'), findsOneWidget);
      expect(find.textContaining('Código KPT8'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('emitir receta: campos con etiqueta, dice qué falta y avisa el código', (
      tester,
    ) async {
      when(
        () => _prescriptions.issue(
          any(),
          any(),
          medications: any(named: 'medications'),
          instructions: any(named: 'instructions'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer((_) async => Success(_rx('ZZZZ-1111-2222')));
      await _pump(tester);
      await _tap(tester, find.bySemanticsLabel('Receta').first);
      expect(find.text('Emitir receta'), findsWidgets);
      for (final l in ['Medicamento', 'Presentación', 'Dosis', 'Vía', 'Frecuencia', 'Duración']) {
        expect(_field(l), findsOneWidget);
      }
      expect(_field('Indicaciones generales'), findsOneWidget);
      final emit = find.widgetWithText(UiButton, 'Emitir receta').last;
      expect(tester.widget<UiButton>(emit).reason, 'Escribe al menos un medicamento');
      await tester.enterText(_field('Medicamento'), 'Losartán');
      await tester.pump();
      expect(tester.widget<UiButton>(emit).reason, 'Escribe la dosis');
      await tester.enterText(_field('Dosis'), '1 tableta');
      await tester.enterText(_field('Frecuencia'), 'Cada 24 horas');
      await tester.pump();
      expect(tester.widget<UiButton>(emit).reason, isNull);
      // Un segundo medicamento vacío no estorba; se puede quitar.
      await _tap(tester, _button('Agregar otro medicamento'));
      expect(find.text('Medicamento 2'), findsOneWidget);
      await _tap(tester, find.byTooltip('Quitar medicamento 2'));
      expect(find.text('Medicamento 2'), findsNothing);
      await _tap(tester, emit);
      final lines =
          verify(
                () => _prescriptions.issue(
                  'org',
                  'p-ana',
                  medications: captureAny(named: 'medications'),
                  instructions: '',
                  idempotencyKey: any(named: 'idempotencyKey'),
                ),
              ).captured.single
              as List<MedicationLine>;
      expect(lines.single.summary, 'Losartán · 1 tableta · Cada 24 horas');
      expect(find.text('Receta emitida'), findsOneWidget);
      expect(find.text('Código ZZZZ-1111-2222'), findsOneWidget);
      expect(find.text('Recetas · 3'), findsOneWidget);
    });

    testWidgets('cancelar una receta pide el motivo', (tester) async {
      when(
        () => _prescriptions.cancel(any(), any(), any(), any()),
      ).thenAnswer((_) async => Success(_rx('KPT8-JJKR-GJZK', cancelled: true)));
      await _pump(tester);
      await _tap(tester, find.text('Tratamiento').first);
      await _tap(tester, _button('Cancelar receta'));
      expect(find.text('¿Cancelar la receta de Losartán?'), findsOneWidget);
      final confirm = find.widgetWithText(UiButton, 'Cancelar receta').last;
      expect(tester.widget<UiButton>(confirm).reason, 'Escribe el motivo');
      await tester.enterText(_field('Motivo'), 'Se cambia la dosis');
      await tester.pump();
      await _tap(tester, confirm);
      verify(
        () => _prescriptions.cancel('org', 'p-ana', 'rx-KPT8-JJKR-GJZK', 'Se cambia la dosis'),
      ).called(1);
      expect(find.text('Receta cancelada'), findsOneWidget);
    });

    testWidgets('solicitar interconsulta: mismos controles que el acceso y abre su lista', (
      tester,
    ) async {
      when(() => _scheduling.catalog(any())).thenAnswer(
        (_) async => const Success(
          SchedulingCatalog(
            organizationId: 'org',
            organizationName: 'Clínica E3',
            timezone: 'America/Mexico_City',
            confirmation: 'AUTOMATICA',
            services: [],
            doctors: [
              Doctor(_me, 'QA Medico1'),
              Doctor('u-doc2', 'QA Medico2'),
              Doctor('u-dir', 'QA Director'),
            ],
          ),
        ),
      );
      when(
        () => _telemedicine.create(
          any(),
          any(),
          receiverUserId: any(named: 'receiverUserId'),
          reason: any(named: 'reason'),
          scope: any(named: 'scope'),
          days: any(named: 'days'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer((_) async => Success(_ic('PENDING')));
      await _pump(tester);
      await _tap(tester, find.bySemanticsLabel('Interconsulta').first);
      expect(find.text('Solicitar interconsulta'), findsOneWidget);
      // No se ofrece a sí mismo.
      expect(find.text('QA Medico1'), findsNothing);
      expect(find.text('Sólo notas clínicas'), findsOneWidget);
      expect(find.text('7 días'), findsOneWidget);
      expect(find.textContaining('por WhatsApp, fuera de MediOps'), findsOneWidget);
      final send = find.widgetWithText(UiButton, 'Enviar solicitud');
      expect(tester.widget<UiButton>(send).reason, 'Elige a quién se la pides');
      await _tap(tester, find.text('QA Medico2'));
      expect(find.textContaining('Lo lee QA Medico2 para decidir'), findsOneWidget);
      await tester.enterText(_field('Motivo'), 'Corto');
      await tester.pump();
      expect(tester.widget<UiButton>(send).reason, 'Escribe el motivo (10 caracteres o más)');
      await tester.enterText(_field('Motivo'), 'Segunda opinión sobre la presión arterial');
      await _tap(tester, find.text('14 días'));
      await _tap(tester, send);
      verify(
        () => _telemedicine.create(
          'org',
          'p-ana',
          receiverUserId: 'u-doc2',
          reason: 'Segunda opinión sobre la presión arterial',
          scope: 'NOTAS',
          days: 14,
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).called(1);
      expect(find.text('Interconsulta enviada a QA Medico2'), findsOneWidget);
      // Queda en «Tratamiento» con las interconsultas a la vista.
      expect(find.text('Segunda opinión sobre la presión arterial'), findsOneWidget);
    });

    testWidgets('con acceso de sólo lectura no se emite ni se pide nada', (tester) async {
      _view = PatientAccessView(
        isDoctor: true,
        canAuthorize: false,
        mine: _access('ACTIVE', scope: 'NOTAS', source: 'INTERCONSULTA'),
      );
      await _pump(tester);
      await _tap(tester, find.text('Tratamiento').first);
      expect(_button('Emitir receta'), findsNothing);
      expect(_button('Cancelar receta'), findsOneWidget);
      await _tap(tester, find.text('Interconsultas · 3'));
      expect(_button('Solicitar'), findsNothing);
    });
  });

  group('Ficha · médico sin acceso vigente', () {
    testWidgets('nunca lo pidió: aviso, sólo Datos y Citas, y la hoja para pedirlo', (
      tester,
    ) async {
      _view = const PatientAccessView(isDoctor: true, canAuthorize: false);
      _stubClinical(notes: false);
      when(
        () => _clinical.requestAccess(
          any(),
          any(),
          reason: any(named: 'reason'),
          scope: any(named: 'scope'),
          days: any(named: 'days'),
        ),
      ).thenAnswer((_) async {
        _view = PatientAccessView(isDoctor: true, canAuthorize: false, mine: _access('PENDING'));
        return Success(_access('PENDING'));
      });
      await _pump(tester);
      expect(find.text('No tienes acceso al expediente'), findsOneWidget);
      expect(find.text('Sin acceso al expediente'), findsOneWidget);
      expect(find.text('Datos'), findsOneWidget);
      expect(find.text('Resumen'), findsNothing);
      expect(find.bySemanticsLabel('Nueva nota'), findsNothing);

      await _tap(tester, _button('Solicitar acceso'));
      expect(find.text('Solicitar acceso al expediente'), findsOneWidget);
      expect(find.text('Escribe el motivo'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Seguimiento de hipertensión');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Sólo notas clínicas'));
      await _tap(tester, find.text('30 días'));
      await _tap(tester, _button('Enviar solicitud'));
      verify(
        () => _clinical.requestAccess(
          'org',
          'p-ana',
          reason: 'Seguimiento de hipertensión',
          scope: 'NOTAS',
          days: 30,
        ),
      ).called(1);
      expect(find.text('Solicitud enviada'), findsOneWidget);
      expect(find.text('Esperando aprobación'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('pendiente: dice qué pidió, cuándo y con qué motivo', (tester) async {
      _view = PatientAccessView(isDoctor: true, canAuthorize: false, mine: _access('PENDING'));
      _stubClinical(notes: false);
      await _pump(tester);
      expect(
        find.text(
          'Pediste el expediente completo por 90 días hoy a las 12:29. Motivo: «Valoración de '
          'seguimiento por dolor torácico». Te avisaremos cuando se resuelva.',
        ),
        findsOneWidget,
      );
      expect(find.text('Acceso pendiente'), findsOneWidget);
      expect(_button('Solicitar acceso'), findsNothing);
    });

    testWidgets('revocado: quién, cuándo y por qué; se puede pedir de nuevo', (tester) async {
      _view = PatientAccessView(
        isDoctor: true,
        canAuthorize: false,
        mine: _access('REVOKED', decisionReason: 'Ya terminé el seguimiento'),
      );
      _stubClinical(notes: false);
      await _pump(tester);
      expect(find.text('Tu acceso al expediente fue revocado'), findsOneWidget);
      expect(
        find.text(
          'Lo retiraron el 27 nov 2026. Motivo: «Ya terminé el seguimiento». Puedes pedirlo de '
          'nuevo con un motivo.',
        ),
        findsOneWidget,
      );
      expect(find.text('Acceso revocado'), findsOneWidget);
      expect(_button('Solicitar acceso'), findsOneWidget);
    });

    testWidgets('sólo lectura por interconsulta: lo explica y no ofrece escribir', (tester) async {
      _view = PatientAccessView(
        isDoctor: true,
        canAuthorize: false,
        mine: _access('ACTIVE', source: 'INTERCONSULTA'),
      );
      _stubClinical(notes: true);
      await _pump(tester);
      expect(find.text('Acceso de sólo lectura'), findsOneWidget);
      expect(find.text('Sólo lectura · interconsulta'), findsOneWidget);
      expect(find.bySemanticsLabel('Nueva nota'), findsNothing);
      expect(find.bySemanticsLabel('Receta'), findsNothing);
      await _tap(tester, find.text('Expediente').first);
      expect(_button('Corregir'), findsNothing);
    });
  });

  group('Ficha · otros roles', () {
    testWidgets('enfermería: Signos, Citas y Datos, con «Registrar signos»', (tester) async {
      _view = const PatientAccessView(isDoctor: false, canAuthorize: false);
      _stubClinical(notes: false);
      await _pump(tester, role: 'NURSE', caps: const [PatientCaps.read, ClinicalCaps.vitalsCreate]);
      expect(find.text('Signos'), findsWidgets);
      expect(find.text('Datos'), findsOneWidget);
      expect(find.text('Resumen'), findsNothing);
      // En el encabezado y, sin tomas aún, también en el estado vacío de la pestaña.
      expect(find.bySemanticsLabel('Registrar signos'), findsNWidgets(2));
      expect(find.text('Aún no hay signos registrados'), findsOneWidget);
      expect(find.text('Sin acceso al expediente'), findsNothing);
    });

    testWidgets('recepción: aviso de que lo clínico no se ve aquí y acciones de gestión', (
      tester,
    ) async {
      _view = const PatientAccessView(isDoctor: false, canAuthorize: false);
      _stubClinical(notes: false);
      when(
        () => _patients.record(any(), any()),
      ).thenAnswer((_) async => Success(_record(caps: {PatientCaps.read, PatientCaps.write})));
      await _pump(
        tester,
        role: 'RECEPTIONIST',
        caps: const [PatientCaps.read, PatientCaps.write, SchedulingCaps.manage],
      );
      expect(
        find.textContaining('El expediente clínico sólo lo ve el personal médico'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Editar datos'), findsOneWidget);
      expect(find.bySemanticsLabel('Agendar cita'), findsOneWidget);
      expect(find.text('Datos'), findsOneWidget);
      expect(find.text('Citas'), findsWidgets);
    });

    testWidgets('autoridad: «Accesos» con la solicitud por resolver', (tester) async {
      _view = PatientAccessView(
        isDoctor: false,
        canAuthorize: true,
        accesses: [_access('PENDING', doctor: 'u-otro')],
      );
      _stubClinical(notes: false);
      await _pump(tester, role: 'ADMIN', caps: const [PatientCaps.read]);
      await _tap(tester, find.text('Accesos'));
      expect(find.text('Accesos de médicos'), findsOneWidget);
      expect(find.text('Dra. Laura López'), findsOneWidget);
      expect(_button('Resolver'), findsOneWidget);
    });
  });

  group('Mis pacientes', () {
    void stubMine({List<DoctorAccess>? active, List<DoctorAccess>? pending}) {
      when(() => _clinical.myPatients(any(), status: 'ACTIVE')).thenAnswer(
        (_) async => Success(
          active ??
              [
                _access('ACTIVE'),
                _access(
                  'ACTIVE',
                  scope: 'SIGNOS_VITALES',
                  source: 'CONSENTIMIENTO_TUTOR',
                  patientId: 'p-mario',
                  patientName: 'Mario Demo',
                  expiresAt: DateTime(2026, 12, 16, 9),
                ),
              ],
        ),
      );
      when(() => _clinical.myPatients(any(), status: 'PENDING')).thenAnswer(
        (_) async => Success(
          pending ?? [_access('PENDING', patientId: 'p-jorge', patientName: 'Jorge Salinas Vega')],
        ),
      );
    }

    testWidgets('con acceso: cuentas, alcance, vigencia, origen y aviso de vencimiento', (
      tester,
    ) async {
      stubMine();
      await _pump(tester, initial: '/clinical/my-patients');
      expect(find.text('Con acceso · 2'), findsOneWidget);
      expect(find.text('Solicitudes · 1'), findsOneWidget);
      expect(find.text('Hasta el 25 feb 2027 · Aprobado por el paciente'), findsOneWidget);
      expect(find.text('Hasta el 16 dic 2026 · Aprobado por el tutor'), findsOneWidget);
      expect(find.text('Vence en 4 días'), findsOneWidget);
    });

    testWidgets('solicitudes: cuándo y con qué motivo, y quién las aprueba', (tester) async {
      stubMine();
      await _pump(tester, initial: '/clinical/my-patients');
      await _tap(tester, find.text('Solicitudes · 1'));
      expect(
        find.text('Pediste hoy a las 12:29 · «Valoración de seguimiento por dolor torácico»'),
        findsOneWidget,
      );
      expect(find.text('Pendiente'), findsOneWidget);
      expect(find.textContaining('Las solicitudes las aprueba'), findsOneWidget);
    });

    testWidgets('vacío: lleva a Pacientes', (tester) async {
      stubMine(active: const [], pending: const []);
      await _pump(tester, initial: '/clinical/my-patients');
      expect(find.text('Todavía no tienes expedientes'), findsOneWidget);
      await _tap(tester, _button('Ir a Pacientes'));
      expect(find.text('Lista de pacientes'), findsOneWidget);
    });

    testWidgets('abre la ficha y regresa a Mis pacientes', (tester) async {
      stubMine();
      _view = PatientAccessView(isDoctor: true, canAuthorize: false, mine: _access('ACTIVE'));
      _stubClinical(notes: true);
      await _pump(tester, initial: '/clinical/my-patients');
      await _tap(tester, find.text('Ana Expediente'));
      expect(find.text('Acceso vigente hasta el 25 feb'), findsOneWidget);
      await _tap(tester, find.bySemanticsLabel(RegExp(r'Mis pacientes$')));
      expect(find.text('Con acceso · 2'), findsOneWidget);
    });
  });
}

extension on ClinicalNote {
  ClinicalNote copyWithAttachments() => ClinicalNote(
    noteId: noteId,
    organizationId: organizationId,
    version: version,
    title: title,
    content: content,
    authorUserId: authorUserId,
    authorName: authorName,
    createdBy: createdBy,
    visibleToPatient: visibleToPatient,
    noteDate: noteDate,
    createdAt: createdAt,
    editReason: editReason,
    attachments: noteId == 'n1' ? const [_attachment] : const [],
  );
}

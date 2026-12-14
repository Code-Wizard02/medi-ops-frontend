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
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_cubit.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_state.dart';
import 'package:medi_ops_frontend/features/patients/domain/directory_models.dart';
import 'package:medi_ops_frontend/features/patients/domain/patient_models.dart';
import 'package:medi_ops_frontend/features/patients/infrastructure/directory_repository.dart';
import 'package:medi_ops_frontend/features/patients/infrastructure/patients_repository.dart';
import 'package:medi_ops_frontend/features/patients/presentation/components/edit_patient_sheet.dart';
import 'package:medi_ops_frontend/features/patients/presentation/components/guardian_sheets.dart';
import 'package:medi_ops_frontend/features/patients/presentation/components/patient_dialogs.dart';
import 'package:medi_ops_frontend/features/patients/presentation/components/register_patient_sheet.dart';
import 'package:medi_ops_frontend/features/patients/presentation/cubits/patients_list_cubit.dart';
import 'package:medi_ops_frontend/features/patients/presentation/pages/patient_join_requests_page.dart';
import 'package:medi_ops_frontend/features/patients/presentation/pages/patients_page.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/organization_context.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/user_profile.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Orgs extends MockCubit<OrganizationsState> implements OrganizationsCubit {}

class _Repo extends Mock implements PatientsRepository {}

class _Directory extends Mock implements DirectoryRepository {}

class _NewPatientFake extends Fake implements NewPatient {}

class _ApproveFake extends Fake implements ApproveJoinRequestInput {}

late _Repo _repo;
late _Directory _directory;
const _phone = Size(412, 915);
const _wide = Size(1440, 900);

PatientSummary _p(String id, String name, DateTime birth) =>
    PatientSummary(patientId: id, fullName: name, birthDate: birth, status: 'ACTIVE');

PatientRecord _record(String id, String name, DateTime birth) => PatientRecord.fromJson({
  'patient': {
    'patientId': id,
    'fullName': name,
    'birthDate': birth.toIso8601String().substring(0, 10),
    'version': 1,
    'hasLinkedAccount': false,
  },
  'enrollment': {'status': 'ACTIVE'},
  'guardians': <dynamic>[],
  'capabilities': <dynamic>[],
});

PatientJoinRequest _request(String user, String name, {String? doc, String? reason}) =>
    PatientJoinRequest(
      organizationId: 'org',
      userId: user,
      fullName: name,
      birthDate: '1997-02-14',
      phone: '+52 55 3344 1122',
      email: doc == null ? null : 'lucia@correo.com',
      documentType: doc == null ? null : 'CURP',
      documentNumber: doc,
      reason: reason,
      status: 'PENDING',
      createdAt: DateTime(2026, 12, 14, 9, 12),
    );

Widget _app(Widget home, {List<String> caps = const [PatientCaps.read, PatientCaps.write]}) {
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
        path: '/patients/join-requests',
        builder: (_, _) => const Scaffold(body: Text('Bandeja')),
      ),
      GoRoute(
        path: '/patients/:id',
        builder: (_, s) => Scaffold(body: Text('Ficha ${s.pathParameters['id']}')),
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
  List<String> caps = const [PatientCaps.read, PatientCaps.write],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(home, caps: caps));
  await tester.pumpAndSettle();
}

/// Un botón que abre la hoja y guarda lo que devuelve.
class _Launcher<T> extends StatelessWidget {
  const _Launcher(this.open, this.onResult);

  final Future<T?> Function(BuildContext) open;
  final void Function(T?) onResult;

  @override
  Widget build(BuildContext context) => Center(
    child: ElevatedButton(
      onPressed: () async => onResult(await open(context)),
      child: const Text('Abrir'),
    ),
  );
}

Future<void> _tapText(WidgetTester tester, String text) async {
  final f = find.text(text).last;
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _field(WidgetTester tester, String label, String text) async {
  final field = find.byWidgetPredicate((w) => w is UiField && w.label == label).first;
  final editable = find.descendant(of: field, matching: find.byType(EditableText));
  await tester.ensureVisible(editable);
  await tester.enterText(editable, text);
  await tester.pumpAndSettle();
}

/// Elige el 15 de enero del año que abre el calendario (hoy menos 30 años).
Future<DateTime> _pickBirth(WidgetTester tester) async {
  final year = DateTime.now().year - 30;
  await _tapText(tester, 'Elige la fecha');
  await tester.tap(find.text('$year').last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('15').last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('ACEPTAR').last);
  await tester.pumpAndSettle();
  return DateTime(year, 1, 15);
}

void main() {
  setUpAll(() {
    registerFallbackValue(_NewPatientFake());
    registerFallbackValue(_ApproveFake());
  });

  setUp(() {
    _repo = _Repo();
    _directory = _Directory();
    serviceLocator
      ..registerSingleton<PatientsRepository>(_repo)
      ..registerSingleton<DirectoryRepository>(_directory)
      ..registerFactory(() => PatientsListCubit(_repo));
    when(
      () => _repo.list(
        any(),
        query: any(named: 'query'),
        status: any(named: 'status'),
        nextToken: any(named: 'nextToken'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer(
      (_) async => Success(
        PaginatedList(items: [_p('p-ana', 'Ana Expediente QA-MANUAL', DateTime(1985, 6, 1))]),
      ),
    );
    when(
      () => _directory.listOrganizationJoinRequests(
        any(),
        limit: any(named: 'limit'),
        nextToken: any(named: 'nextToken'),
      ),
    ).thenAnswer(
      (_) async => Success(
        PaginatedList(
          items: [
            _request('u-lucia', 'Lucía Ramos Prieto', doc: 'RAPL970214MDFMRC04', reason: 'Control'),
            _request('u-jorge', 'Jorge Salinas Vega'),
          ],
        ),
      ),
    );
  });

  tearDown(serviceLocator.reset);

  group('Pacientes de la dueña', () {
    testWidgets('en el teléfono: Registrar junto al título y la fila de solicitudes', (
      tester,
    ) async {
      await _pump(tester, const PatientsPage());
      expect(find.text('Registrar'), findsOneWidget);
      expect(find.text('Solicitudes de alta'), findsOneWidget);
      expect(find.text('2 esperan respuesta'), findsOneWidget);
      await tester.tap(find.text('Solicitudes de alta'));
      await tester.pumpAndSettle();
      expect(find.text('Bandeja'), findsOneWidget);
    });

    testWidgets('en ventana ancha: Solicitudes con su número y Registrar paciente', (tester) async {
      await _pump(tester, const PatientsPage(), size: _wide);
      expect(find.text('Solicitudes · 2'), findsOneWidget);
      expect(find.text('Registrar paciente'), findsOneWidget);
      expect(find.text('Solicitudes de alta'), findsNothing);
    });

    testWidgets('sin patients.write no hay Registrar ni solicitudes', (tester) async {
      await _pump(tester, const PatientsPage(), caps: const [PatientCaps.read]);
      expect(find.text('Solicitudes de alta'), findsNothing);
      verifyNever(
        () => _directory.listOrganizationJoinRequests(
          any(),
          limit: any(named: 'limit'),
          nextToken: any(named: 'nextToken'),
        ),
      );
    });
  });

  group('Registrar paciente', () {
    RegisterOutcome? outcome;

    Future<void> open(WidgetTester tester) async {
      outcome = null;
      await _pump(
        tester,
        _Launcher<RegisterOutcome>(
          (c) => RegisterPatientSheet.show(c, 'org', _repo),
          (r) => outcome = r,
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
    }

    testWidgets('marca lo que falta y no envía', (tester) async {
      await open(tester);
      await _tapText(tester, 'Registrar');
      expect(find.text('Escribe el nombre completo.'), findsOneWidget);
      expect(find.text('Elige la fecha de nacimiento.'), findsOneWidget);
      expect(find.text('Revisa los campos marcados'), findsOneWidget);
      verifyNever(
        () => _repo.register(any(), any(), any(), allowDuplicate: any(named: 'allowDuplicate')),
      );
    });

    testWidgets('registra con la fecha ISO y dice la edad', (tester) async {
      when(
        () => _repo.register(any(), any(), any(), allowDuplicate: any(named: 'allowDuplicate')),
      ).thenAnswer((_) async => const Success('p-nuevo'));
      await open(tester);
      await _field(tester, 'Nombre completo', 'Mario Demo Ruiz');
      final birth = await _pickBirth(tester);
      expect(find.text('${ageOf(birth)} años'), findsOneWidget);
      await _tapText(tester, 'Registrar');
      final data =
          verify(
                () => _repo.register('org', captureAny(), any(), allowDuplicate: false),
              ).captured.single
              as NewPatient;
      expect(data.birthDate, isoDate(birth));
      expect(data.documentType, isNull);
      expect(outcome, (patientId: 'p-nuevo', name: 'Mario Demo Ruiz', created: true));
    });

    testWidgets('fichas parecidas: paso propio y «Es otra persona» registra igual', (tester) async {
      when(() => _repo.register(any(), any(), any(), allowDuplicate: false)).thenAnswer(
        (_) async => const FailureResult(
          PatientsFailure(
            'Posible duplicado',
            code: 'POSIBLE_DUPLICADO',
            extra: {
              'candidatePatientIds': ['p-1'],
            },
          ),
        ),
      );
      when(() => _repo.record('org', 'p-1')).thenAnswer(
        (_) async => Success(_record('p-1', 'Mario Demo 1127113311', DateTime(1996, 1, 15))),
      );
      when(
        () => _repo.register(any(), any(), any(), allowDuplicate: true),
      ).thenAnswer((_) async => const Success('p-otro'));
      await open(tester);
      await _field(tester, 'Nombre completo', 'Mario Demo');
      await _pickBirth(tester);
      await _tapText(tester, 'Registrar');
      expect(find.text('¿Ya está registrado?'), findsOneWidget);
      expect(find.text('Encontramos una ficha parecida'), findsOneWidget);
      expect(find.text('Mario Demo 1127113311'), findsOneWidget);
      expect(find.text('Mismo nombre'), findsOneWidget);
      expect(find.text('Misma fecha de nacimiento'), findsOneWidget);
      await _tapText(tester, 'Es otra persona');
      verify(() => _repo.register('org', any(), any(), allowDuplicate: true)).called(1);
      expect(outcome?.patientId, 'p-otro');
    });

    testWidgets('fichas parecidas: «Abrir su ficha» devuelve la existente', (tester) async {
      when(() => _repo.register(any(), any(), any(), allowDuplicate: false)).thenAnswer(
        (_) async => const FailureResult(
          PatientsFailure(
            'Posible duplicado',
            code: 'POSIBLE_DUPLICADO',
            extra: {
              'candidatePatientIds': ['p-1'],
            },
          ),
        ),
      );
      when(() => _repo.record('org', 'p-1')).thenAnswer(
        (_) async => Success(_record('p-1', 'Mario Demo 1127113311', DateTime(1996, 1, 15))),
      );
      await open(tester);
      await _field(tester, 'Nombre completo', 'Mario Demo');
      await _pickBirth(tester);
      await _tapText(tester, 'Registrar');
      await _tapText(tester, 'Abrir su ficha');
      expect(outcome, (patientId: 'p-1', name: 'Mario Demo 1127113311', created: false));
    });

    testWidgets('documento repetido: error en el campo y su ficha debajo', (tester) async {
      when(() => _repo.register(any(), any(), any(), allowDuplicate: false)).thenAnswer(
        (_) async => const FailureResult(
          PatientsFailure(
            'Ya hay un paciente con ese documento.',
            code: 'DOCUMENTO_YA_REGISTRADO',
            extra: {'patientId': 'p-ana'},
          ),
        ),
      );
      when(() => _repo.record('org', 'p-ana')).thenAnswer(
        (_) async => Success(_record('p-ana', 'Ana Expediente QA-MANUAL', DateTime(1985, 6, 1))),
      );
      await open(tester);
      await _field(tester, 'Nombre completo', 'Ana Expediente');
      await _pickBirth(tester);
      await _field(tester, 'Número', 'exaa850601mdfxnn09');
      expect(find.text('EXAA850601MDFXNN09'), findsOneWidget);
      await _tapText(tester, 'Registrar');
      expect(find.text('Este documento ya está en otra ficha de la clínica.'), findsOneWidget);
      expect(find.text('Ana Expediente QA-MANUAL'), findsOneWidget);
      expect(find.text('Cambia el documento o abre su ficha'), findsOneWidget);
      await _field(tester, 'Número', 'EXAA850601MDFXNN08');
      expect(find.text('Este documento ya está en otra ficha de la clínica.'), findsNothing);
    });
  });

  group('Solicitudes de alta', () {
    testWidgets('tarjetas con sus datos y motivo, sin «Sin registrar»', (tester) async {
      await _pump(tester, PatientJoinRequestsPage(now: () => DateTime(2026, 12, 14, 12)));
      expect(find.text('Solicitudes de alta'), findsOneWidget);
      expect(find.textContaining('2 por revisar'), findsOneWidget);
      expect(find.text('Pidió el alta hoy a las 09:12'), findsNWidgets(2));
      expect(find.text('CURP RAPL970214MDFMRC04'), findsOneWidget);
      expect(find.text('«Control»'), findsOneWidget);
      expect(find.text('Sin registrar'), findsNothing);
      expect(find.text('Aprobar'), findsNWidgets(2));
    });

    testWidgets('rechazar pide de 5 a 500 letras y quita la tarjeta', (tester) async {
      when(
        () => _directory.rejectJoinRequest('org', 'u-jorge', reason: any(named: 'reason')),
      ).thenAnswer((_) async => Success(_request('u-jorge', 'Jorge Salinas Vega')));
      await _pump(tester, PatientJoinRequestsPage(now: () => DateTime(2026, 12, 14, 12)));
      await tester.tap(find.text('Rechazar').last);
      await tester.pumpAndSettle();
      expect(find.text('Rechazar a Jorge Salinas Vega'), findsOneWidget);
      expect(find.text('Escribe el motivo'), findsOneWidget);
      await _field(tester, 'Motivo', 'Por ahora no recibimos pacientes nuevos');
      await tester.tap(find.widgetWithText(UiButton, 'Rechazar').last);
      await tester.pumpAndSettle();
      verify(
        () => _directory.rejectJoinRequest(
          'org',
          'u-jorge',
          reason: 'Por ahora no recibimos pacientes nuevos',
        ),
      ).called(1);
      expect(find.text('Jorge Salinas Vega'), findsNothing);
    });

    testWidgets('aprobar con una ficha que ya existe, buscándola', (tester) async {
      when(
        () => _directory.approveJoinRequest(
          any(),
          any(),
          input: any(named: 'input'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer(
        (_) async => Success(
          ApproveJoinRequestResult(
            request: _request('u-lucia', 'Lucía Ramos Prieto'),
            patientId: 'p-lucia',
            duplicateCandidates: const [],
          ),
        ),
      );
      when(() => _repo.list('org', query: 'Lucía', limit: 6)).thenAnswer(
        (_) async => Success(
          PaginatedList(items: [_p('p-lucia', 'Lucía Ramos Prieto', DateTime(1997, 2, 14))]),
        ),
      );
      await _pump(tester, PatientJoinRequestsPage(now: () => DateTime(2026, 12, 14, 12)));
      await tester.tap(find.text('Aprobar').first);
      await tester.pumpAndSettle();
      expect(find.text('Aprobar a Lucía Ramos Prieto'), findsOneWidget);
      await _tapText(tester, 'Ya tiene ficha en la clínica');
      expect(find.text('Elige su ficha'), findsOneWidget);
      await _field(tester, 'Buscar su ficha', 'Lucía');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await _tapText(tester, 'Lucía Ramos Prieto');
      expect(find.text('Elegida'), findsOneWidget);
      await tester.tap(find.widgetWithText(UiButton, 'Aprobar').last);
      await tester.pumpAndSettle();
      final input =
          verify(
                () => _directory.approveJoinRequest(
                  'org',
                  'u-lucia',
                  input: captureAny(named: 'input'),
                  idempotencyKey: any(named: 'idempotencyKey'),
                ),
              ).captured.single
              as ApproveJoinRequestInput;
      expect(input.existingPatientId, 'p-lucia');
      expect(find.text('Aprobaste a Lucía Ramos Prieto'), findsOneWidget);
    });

    testWidgets('sin permiso lo dice en palabras', (tester) async {
      await _pump(tester, const PatientJoinRequestsPage(), caps: const [PatientCaps.read]);
      expect(find.text('No puedes revisar solicitudes de alta'), findsOneWidget);
      expect(find.textContaining('patients.write'), findsNothing);
    });
  });

  group('Ficha de la dueña', () {
    testWidgets('agregar representante: permisos agrupados y cuerpo para la API', (tester) async {
      Map<String, dynamic>? body;
      await _pump(
        tester,
        _Launcher<Map<String, dynamic>>(
          (c) => GuardianSheet.show(c, patientName: 'Mario Demo'),
          (r) => body = r,
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Agregar representante'), findsOneWidget);
      expect(find.text('CITAS'), findsOneWidget);
      expect(find.textContaining('0 de 8', findRichText: true), findsOneWidget);
      expect(
        find.text('Sin permisos queda registrada, pero no le deja hacer nada.'),
        findsOneWidget,
      );
      await _field(tester, 'Correo de su cuenta', 'tutor@correo.com');
      await _tapText(tester, 'Tutor legal');
      await _tapText(tester, 'Ver sus citas');
      expect(find.textContaining('1 de 8', findRichText: true), findsOneWidget);
      await _tapText(tester, 'Agregar');
      expect(body?['guardianEmail'], 'tutor@correo.com');
      expect(body?['relationType'], 'TUTOR_LEGAL');
      expect(body?['status'], 'ACTIVE');
      expect((body?['permissions'] as Map)['viewAppointments'], isTrue);
      expect((body?['permissions'] as Map)['viewHistory'], isFalse);
    });

    testWidgets('ajustar pide el motivo del cambio', (tester) async {
      Map<String, dynamic>? body;
      final g = Guardian.fromJson({
        'guardianUserId': 'g1',
        'guardianName': 'QA Tutor',
        'guardianEmail': 'tutor@correo.com',
        'relationType': 'PADRE_MADRE',
        'status': 'ACTIVE',
        'permissions': {'viewAppointments': true},
        'since': '2026-11-27',
      });
      await _pump(
        tester,
        _Launcher<Map<String, dynamic>>((c) => GuardianSheet.show(c, current: g), (r) => body = r),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Ajustar a QA Tutor'), findsOneWidget);
      expect(find.text('Escribe el motivo del cambio'), findsOneWidget);
      await _tapText(tester, 'Ver sus recetas');
      await _field(tester, 'Motivo del cambio', 'La madre lo pidió');
      await _tapText(tester, 'Guardar');
      expect(body?['reason'], 'La madre lo pidió');
      expect((body?['permissions'] as Map)['viewPrescriptions'], isTrue);
      expect(body!.containsKey('guardianEmail'), isFalse);
    });

    testWidgets('editar: cambiar el nombre pide motivo; el contacto no', (tester) async {
      PatientChanges? result;
      final p = _record('p-1', 'Mario Demo', DateTime(1990, 3, 15)).patient;
      await _pump(
        tester,
        _Launcher<PatientChanges>(
          (c) => EditPatientSheet.show(c, p, canEditLegal: true),
          (r) => result = r,
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Sin cambios'), findsOneWidget);
      await _field(tester, 'Nombre completo', 'Mario Demo Ruiz');
      expect(
        find.byWidgetPredicate((w) => w is UiField && w.label == 'Motivo del cambio'),
        findsOneWidget,
      );
      await _tapText(tester, 'Guardar cambios');
      expect(find.text('Escribe el motivo: cambiar el nombre lo requiere.'), findsOneWidget);
      await _field(tester, 'Motivo del cambio', 'Error de captura');
      await _tapText(tester, 'Guardar cambios');
      expect(result?.$1, {'fullName': 'Mario Demo Ruiz'});
      expect(result?.$2, 'Error de captura');
    });

    testWidgets('el motivo se confirma con el verbo completo', (tester) async {
      String? reason;
      await _pump(
        tester,
        _Launcher<String>(
          (c) => askReason(
            c,
            title: '¿Desactivar la asociación?',
            confirm: 'Desactivar asociación',
            keep: 'Mantener activa',
            danger: true,
          ),
          (r) => reason = r,
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      final confirm = find.widgetWithText(UiButton, 'Desactivar asociación');
      expect(tester.widget<UiButton>(confirm).onPressed, isNull);
      await tester.enterText(find.byType(EditableText), 'Se mudó');
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(reason, 'Se mudó');
    });
  });
}

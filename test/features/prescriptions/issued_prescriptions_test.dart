import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/auth_session.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/user.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_state.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_cubit.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_state.dart';
import 'package:medi_ops_frontend/features/prescriptions/domain/prescription_models.dart';
import 'package:medi_ops_frontend/features/prescriptions/infrastructure/prescriptions_repository.dart';
import 'package:medi_ops_frontend/features/prescriptions/presentation/pages/issued_prescriptions_page.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/organization_context.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/user_profile.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Orgs extends MockCubit<OrganizationsState> implements OrganizationsCubit {}

class _Repo extends Mock implements PrescriptionsRepository {}

/// Sábado 12 de diciembre de 2026, 12:40.
final _now = DateTime(2026, 12, 12, 12, 40);

const _phone = Size(412, 915);
const _wide = Size(1440, 900);

late _Repo _repo;

Prescription _rx(
  String code,
  String patient,
  DateTime at, {
  List<String> meds = const ['Losartán'],
  DateTime? cancelledAt,
  String? reason,
}) => Prescription(
  prescriptionId: 'rx-$code',
  patientId: 'p-${patient.split(' ').first.toLowerCase()}',
  patientName: patient,
  organizationId: 'org',
  organizationName: 'Clínica E3',
  doctorUserId: 'u-doc',
  doctorName: 'QA Medico1',
  doctorLicense: '123',
  code: code,
  issuedAt: at,
  status: cancelledAt == null ? 'EMITTED' : 'CANCELLED',
  medications: [
    for (final m in meds)
      MedicationLine(name: m, presentation: 'Tabletas 50 mg', dose: '1', frequency: 'c/24 h'),
  ],
  instructions: '',
  legend: '',
  cancelledAt: cancelledAt,
  cancelReason: reason,
);

final _page = [
  _rx(
    '9QXT-4MNB-H2KD',
    'Mario Demo',
    DateTime(2026, 12, 12, 10, 15),
    meds: ['Paracetamol', 'Loratadina'],
  ),
  _rx(
    '2J88-P4WS-2TVD',
    'Lucía Ramos',
    DateTime(2026, 12, 10, 17, 2),
    cancelledAt: DateTime(2026, 12, 10, 17, 15),
    reason: 'Ya cumplió su dosis',
  ),
  _rx('LM3K-8RTV-QW2P', 'Ana Expediente', DateTime(2026, 12, 10, 12, 40)),
];

void _stub(List<Prescription> items, {String? next}) {
  when(
    () => _repo.issued(
      any(),
      from: any(named: 'from'),
      to: any(named: 'to'),
      status: any(named: 'status'),
      nextToken: any(named: 'nextToken'),
    ),
  ).thenAnswer((_) async => Success(PrescriptionPage(items, next)));
}

Future<GoRouter> _pump(WidgetTester tester, {Size size = _phone}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = _Auth();
  whenListen(
    auth,
    const Stream<AuthState>.empty(),
    initialState: Authenticated(
      AuthSession(
        user: const User(id: 'u-doc', email: 'm@example.com', status: 'ACTIVE', displayName: 'QA'),
        accessToken: 't',
        idToken: 'i',
        refreshToken: 'r',
        expiresAt: DateTime(2099),
      ),
      const UserProfile(
        id: 'u-doc',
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
            operationalRole: 'DOCTOR',
            effectiveCapabilities: [],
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
    initialLocation: '/recetas',
    routes: [
      GoRoute(
        path: '/recetas',
        builder: (context, state) => Scaffold(body: IssuedPrescriptionsPage(now: () => _now)),
      ),
      GoRoute(
        path: '/patients/:id',
        builder: (context, state) =>
            Scaffold(body: Text('Ficha ${state.pathParameters['id']} desde ${state.extra}')),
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
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

/// El botón de periodo; el encabezado lo lee junto con el título.
Finder _period(String label) => find.bySemanticsLabel(RegExp('Periodo: ${RegExp.escape(label)}'));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Lo que se pidió al servidor en la última llamada: (días del periodo, estado, token).
(int, String?, String?) _lastCall() {
  final c = verify(
    () => _repo.issued(
      'org',
      from: captureAny(named: 'from'),
      to: captureAny(named: 'to'),
      status: captureAny(named: 'status'),
      nextToken: captureAny(named: 'nextToken'),
    ),
  ).captured;
  final n = c.length;
  final from = c[n - 4] as DateTime;
  final to = c[n - 3] as DateTime;
  return (to.difference(from).inDays, c[n - 2] as String?, c[n - 1] as String?);
}

void main() {
  setUp(() {
    _repo = _Repo();
    serviceLocator.registerSingleton<PrescriptionsRepository>(_repo);
    _stub(_page);
  });

  tearDown(() => serviceLocator.reset());

  testWidgets('agrupadas por día, con el paciente como título y el código sin partir', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('Recetas emitidas'), findsOneWidget);
    expect(find.text('Las que firmaste en Clínica E3'), findsOneWidget);
    expect(_period('30 días'), findsOneWidget);
    for (final s in ['Todas', 'Vigentes', 'Canceladas']) {
      expect(find.text(s), findsOneWidget);
    }
    expect(_lastCall(), (30, null, null));
    expect(find.text('HOY · SÁBADO 12 DIC'), findsOneWidget);
    expect(find.text('JUEVES 10 DIC'), findsOneWidget);
    expect(find.text('Mario Demo'), findsOneWidget);
    expect(find.text('Paracetamol Tabletas 50 mg, Loratadina Tabletas 50 mg'), findsOneWidget);
    expect(find.text('10:15 · Código 9QXT‑4MNB‑H2KD'), findsOneWidget);
    expect(find.text('Cancelada a las 17:15 · «Ya cumplió su dosis»'), findsOneWidget);
    // El médico no se repite: siempre es quien mira.
    expect(find.textContaining('QA Medico1'), findsNothing);
    expect(find.widgetWithText(UiButton, 'Ver PDF'), findsNWidgets(3));
    expect(find.text('Son informativas, sin validez oficial.'), findsOneWidget);
  });

  testWidgets('el estado se pide al servidor desde los segmentos', (tester) async {
    await _pump(tester);
    _stub([_page[1]]);
    await _tap(tester, find.text('Canceladas'));
    expect(_lastCall(), (30, 'CANCELLED', null));
    expect(find.text('Mario Demo'), findsNothing);
    expect(find.text('Lucía Ramos'), findsOneWidget);
    await _tap(tester, find.text('Vigentes'));
    expect(_lastCall(), (30, 'EMITTED', null));
  });

  testWidgets('el periodo se elige en una hoja junto al título', (tester) async {
    await _pump(tester);
    await _tap(tester, find.text('30 días'));
    expect(find.text('Últimos 90 días'), findsOneWidget);
    await _tap(tester, find.text('Último año'));
    expect(_lastCall(), (365, null, null));
    expect(_period('1 año'), findsOneWidget);
  });

  testWidgets('vacío: lo dice con el periodo y ofrece ampliarlo', (tester) async {
    _stub(const []);
    await _pump(tester);
    expect(find.text('Sin recetas en los últimos 30 días'), findsOneWidget);
    expect(find.textContaining('en «Tratamiento»'), findsOneWidget);
    await _tap(tester, find.widgetWithText(UiButton, 'Ver los últimos 90 días'));
    expect(_lastCall(), (90, null, null));
    expect(find.text('Sin recetas en los últimos 90 días'), findsOneWidget);
  });

  testWidgets('«Cargar más» agrega la siguiente página', (tester) async {
    _stub(_page.take(2).toList(), next: 'tok');
    await _pump(tester);
    _stub([_page[2]]);
    await _tap(tester, find.widgetWithText(UiButton, 'Cargar más'));
    expect(_lastCall(), (30, null, 'tok'));
    expect(find.text('Mario Demo'), findsOneWidget);
    expect(find.text('Ana Expediente'), findsOneWidget);
    expect(find.widgetWithText(UiButton, 'Cargar más'), findsNothing);
  });

  testWidgets('«Ver paciente» abre la ficha y regresa a Recetas', (tester) async {
    await _pump(tester);
    await _tap(tester, find.widgetWithText(UiButton, 'Ver paciente').first);
    expect(find.text('Ficha p-mario desde Recetas'), findsOneWidget);
  });

  testWidgets('en la ventana ancha el periodo se lee completo y nada se desborda', (tester) async {
    await _pump(tester, size: _wide);
    expect(_period('Últimos 30 días'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

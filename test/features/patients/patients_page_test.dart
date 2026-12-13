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
import 'package:medi_ops_frontend/features/patients/domain/patient_models.dart';
import 'package:medi_ops_frontend/features/patients/infrastructure/patients_repository.dart';
import 'package:medi_ops_frontend/features/patients/presentation/cubits/patients_list_cubit.dart';
import 'package:medi_ops_frontend/features/patients/presentation/pages/patients_page.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/organization_context.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/user_profile.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Orgs extends MockCubit<OrganizationsState> implements OrganizationsCubit {}

class _Repo extends Mock implements PatientsRepository {}

late _Repo _repo;
const _phone = Size(412, 915);
const _wide = Size(1440, 900);
const _curp = 'EXAA850601MDFXNN09';

PatientSummary _p(String id, String name, DateTime birth, {String status = 'ACTIVE'}) =>
    PatientSummary(patientId: id, fullName: name, birthDate: birth, status: status);

final _ana = _p('p-ana', 'Ana Expediente QA-MANUAL', DateTime(1985, 6, 1));
final _list = [
  _ana,
  _p('p-lucia', 'Lucía Ramos Prieto', DateTime(1997, 2, 14)),
  _p('p-sofia', 'Sofía Ortega Lima', DateTime(2019, 1, 30)),
];

Future<void> _pump(WidgetTester tester, {Size size = _phone, String role = 'NURSE'}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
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
            governanceRole: 'MEMBER',
            operationalRole: role,
            effectiveCapabilities: const [PatientCaps.read],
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
    initialLocation: '/patients',
    routes: [
      GoRoute(
        path: '/patients',
        builder: (_, _) => const Scaffold(body: PatientsPage()),
      ),
      GoRoute(
        path: '/patients/:id',
        builder: (_, s) => Scaffold(body: Text('Ficha ${s.pathParameters['id']}')),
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
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(EditableText).first, text);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

void main() {
  group('reconocer la búsqueda', () {
    test('correo, teléfono, CURP, RFC, documento sin tipo y nombre', () {
      expect(PatientQuery.parse('ana@correo.mx'), isA<ExactQuery>());
      expect((PatientQuery.parse('Ana@Correo.mx') as ExactQuery).criteria, {
        'email': 'ana@correo.mx',
      });
      expect(PatientQuery.parse('ana@'), isA<IncompleteQuery>());
      expect((PatientQuery.parse('55 1234 5678') as ExactQuery).criteria, {'phone': '5512345678'});
      expect((PatientQuery.parse('+52 55 1234 5678') as ExactQuery).kind, 'teléfono');
      expect((PatientQuery.parse(_curp.toLowerCase()) as ExactQuery).criteria, {
        'documentType': 'CURP',
        'documentNumber': _curp,
      });
      expect((PatientQuery.parse('EXAA850601AB1') as ExactQuery).kind, 'RFC');
      expect(PatientQuery.parse('G1234567'), isA<DocumentQuery>());
      expect(PatientQuery.parse('1234567890123'), isA<DocumentQuery>());
      expect((PatientQuery.parse('  José Pérez ') as NameQuery).text, 'José Pérez');
      expect(PatientQuery.parse('Mario Demo 1127'), isA<NameQuery>());
    });
  });

  group('lista de pacientes', () {
    setUp(() {
      _repo = _Repo();
      serviceLocator
        ..registerSingleton<PatientsRepository>(_repo)
        ..registerFactory(() => PatientsListCubit(_repo));
      when(
        () => _repo.list(
          any(),
          query: any(named: 'query'),
          status: any(named: 'status'),
          nextToken: any(named: 'nextToken'),
        ),
      ).thenAnswer((_) async => Success(PaginatedList(items: _list)));
      when(() => _repo.search(any(), any())).thenAnswer((_) async => Success([_ana]));
    });

    tearDown(() => serviceLocator.reset());

    testWidgets('renglones con edad y nacimiento; sin repetir «Activo»', (tester) async {
      await _pump(tester);
      expect(find.text('Pacientes'), findsOneWidget);
      expect(find.text('Activos en Clínica E3'), findsOneWidget);
      expect(find.text('41 años · nació el 1 jun 1985'), findsOneWidget);
      expect(find.text('7 años · nació el 30 ene 2019 · menor de edad'), findsOneWidget);
      expect(find.text('Activo'), findsNothing);
      expect(find.text('3 pacientes activos'), findsOneWidget);
      // La enfermera no registra pacientes.
      expect(find.text('Registrar'), findsNothing);
      expect(find.text('Solicitudes'), findsNothing);
      await tester.tap(find.text('Lucía Ramos Prieto'));
      await tester.pumpAndSettle();
      expect(find.text('Ficha p-lucia'), findsOneWidget);
    });

    testWidgets('un nombre busca por prefijo y lo dice', (tester) async {
      await _pump(tester);
      await _type(tester, 'ana');
      expect(find.text('Buscando por nombre, sin importar acentos'), findsOneWidget);
      verify(
        () => _repo.list(
          'org',
          query: 'ana',
          status: 'ACTIVE',
          nextToken: any(named: 'nextToken'),
        ),
      ).called(1);
    });

    testWidgets('una CURP busca exacta sin elegir modo', (tester) async {
      await _pump(tester);
      await _type(tester, _curp);
      expect(find.text('Buscando por CURP exacta'), findsOneWidget);
      verify(
        () => _repo.search('org', {'documentType': 'CURP', 'documentNumber': _curp}),
      ).called(1);
      expect(find.text('Ana Expediente QA-MANUAL'), findsOneWidget);
      expect(find.text('Lucía Ramos Prieto'), findsNothing);
    });

    testWidgets('un documento sin reconocer pregunta cuál es', (tester) async {
      await _pump(tester);
      await _type(tester, 'G1234567');
      expect(find.text('¿Qué documento es?'), findsOneWidget);
      expect(find.text('Elige qué documento es'), findsOneWidget);
      verifyNever(() => _repo.search(any(), any()));
      await tester.tap(find.text('Pasaporte'));
      await tester.pumpAndSettle();
      verify(
        () => _repo.search('org', {'documentType': 'PASAPORTE', 'documentNumber': 'G1234567'}),
      ).called(1);
      expect(find.text('Buscando Pasaporte con ese número exacto'), findsOneWidget);
    });

    testWidgets('la búsqueda exacta respeta Activos / Inactivos', (tester) async {
      when(() => _repo.search(any(), any())).thenAnswer(
        (_) async => Success([_p('p-x', 'Rosa Baja', DateTime(1970), status: 'INACTIVE')]),
      );
      await _pump(tester);
      await _type(tester, _curp);
      expect(find.text('Está entre los inactivos'), findsOneWidget);
      await tester.tap(find.text('Ver inactivos'));
      await tester.pumpAndSettle();
      expect(find.text('Rosa Baja'), findsOneWidget);
    });

    testWidgets('sin resultados: dice qué se buscó y deja borrarlo', (tester) async {
      when(
        () => _repo.list(
          any(),
          query: any(named: 'query'),
          status: any(named: 'status'),
          nextToken: any(named: 'nextToken'),
        ),
      ).thenAnswer((i) async {
        final q = i.namedArguments[#query] as String;
        return Success(PaginatedList(items: q.isEmpty ? _list : const <PatientSummary>[]));
      });
      await _pump(tester);
      await _type(tester, 'Rodrigo');
      expect(find.text('Nadie con «Rodrigo» entre los activos'), findsOneWidget);
      await tester.tap(find.text('Borrar búsqueda').last);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('3 pacientes activos'), findsOneWidget);
    });

    testWidgets('ventana ancha: buscador y segmentos en un renglón', (tester) async {
      await _pump(tester, size: _wide);
      final search = tester.getCenter(find.byType(UiSearchField));
      final segments = tester.getCenter(find.text('Activos'));
      expect((search.dy - segments.dy).abs(), lessThan(20));
    });
  });
}

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/core/domain/entities/paginated_list.dart';
import 'package:medi_ops_frontend/core/errors/backend_error_code.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/auth_session.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/user.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_state.dart';
import 'package:medi_ops_frontend/features/home/presentation/components/subject_home.dart';
import 'package:medi_ops_frontend/features/panic/domain/panic_models.dart';
import 'package:medi_ops_frontend/features/panic/infrastructure/panic_repository.dart';
import 'package:medi_ops_frontend/features/patients/domain/directory_models.dart';
import 'package:medi_ops_frontend/features/patients/domain/patient_models.dart';
import 'package:medi_ops_frontend/features/patients/infrastructure/directory_repository.dart';
import 'package:medi_ops_frontend/features/patients/presentation/pages/org_directory_page.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/user_profile.dart';
import 'package:medi_ops_frontend/features/scheduling/domain/scheduling_models.dart';
import 'package:medi_ops_frontend/l10n/app_localizations.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Directory extends Mock implements DirectoryRepository {}

class _Panic extends Mock implements PanicRepository {}

class _Input extends Fake implements CreateJoinRequestInput {}

const _phone = Size(412, 915);
const _wide = Size(1440, 900);
final _now = DateTime(2026, 11, 27, 10);

late _Auth _auth;
late _Directory _dir;
late _Panic _panic;

Authenticated _patient() {
  const user = User(id: 'u1', email: 'lucia@correo.com', status: 'ACTIVE');
  return Authenticated(
    AuthSession(
      user: user,
      accessToken: 't',
      idToken: 'i',
      refreshToken: 'r',
      expiresAt: DateTime(2099),
    ),
    const UserProfile(
      id: 'u1',
      email: 'lucia@correo.com',
      status: UserProfileStatus.active,
      displayName: 'Lucía Hernández Ruiz',
      phoneNumber: '5512345678',
    ),
  );
}

DirectoryOrganization _org(String id, String name, {String type = 'CLINIC', String? city}) =>
    DirectoryOrganization.fromJson({
      'organizationId': id,
      'name': name,
      'type': type,
      'city': ?city,
    });

PatientJoinRequest _req(
  String org,
  String name,
  String status, {
  String? reason,
  String created = '2026-11-25T15:00:00Z',
  String? resolved,
}) => PatientJoinRequest.fromJson({
  'organizationId': org,
  'organizationName': name,
  'userId': 'u1',
  'fullName': 'Lucía Hernández Ruiz',
  'birthDate': '1985-06-01',
  'status': status,
  'resolutionReason': ?reason,
  'createdAt': created,
  'resolvedAt': ?resolved,
});

Appointment _appointment({String modality = 'PRESENCIAL', String date = '2026-12-03'}) =>
    Appointment(
      appointmentId: 'a1',
      organizationId: 'o1',
      patientId: 'p1',
      patientName: 'Lucía Hernández Ruiz',
      doctorUserId: 'd1',
      doctorName: 'Dra. Mariana Ortiz',
      serviceId: 's1',
      serviceName: 'Consulta general',
      date: date,
      time: '15:30',
      durationMin: 30,
      modality: modality,
      status: 'CONFIRMED',
      organizationName: 'Clínica Sana',
    );

SubjectPanic _panicData({List<PanicAlert> alerts = const []}) => SubjectPanic(
  patientId: 'p1',
  patientName: 'Lucía Hernández Ruiz',
  canRaise: true,
  organizations: const [('o1', 'Clínica Sana')],
  alerts: alerts,
  windowMinutes: 10,
  disclaimer: panicDisclaimer,
);

Future<void> _pump(WidgetTester tester, Widget child, {Size size = _phone}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  when(() => _auth.state).thenReturn(_patient());
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(body: child),
      ),
      GoRoute(
        path: '/directorio',
        builder: (_, state) => Scaffold(body: Text('directorio ${state.uri.query}')),
      ),
      GoRoute(
        path: '/citas',
        builder: (_, _) => const Scaffold(body: Text('citas')),
        routes: [
          GoRoute(
            path: 'agendar',
            builder: (_, _) => const Scaffold(body: Text('agendar')),
          ),
        ],
      ),
      GoRoute(
        path: '/profile/patient',
        builder: (_, _) => const Scaffold(body: Text('expediente')),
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

Widget _home(SubjectHomeData data) => SubjectHome(load: () async => data, now: () => _now);

void main() {
  setUpAll(() => registerFallbackValue(_Input()));

  setUp(() {
    _auth = _Auth();
    _dir = _Directory();
    _panic = _Panic();
    serviceLocator
      ..registerSingleton<DirectoryRepository>(_dir)
      ..registerSingleton<PanicRepository>(_panic);
    when(
      () => _panic.forSubject(patientId: any(named: 'patientId')),
    ).thenAnswer((_) async => Success(_panicData()));
    when(
      () => _dir.listMyJoinRequests(nextToken: any(named: 'nextToken')),
    ).thenAnswer((_) async => const Success(PaginatedList(items: [])));
  });

  tearDown(() => serviceLocator.reset());

  group('Inicio del paciente', () {
    SubjectHomeData withClinic({List<Appointment>? appointments, List<PatientJoinRequest>? req}) =>
        SubjectHomeData(
          mine: SubjectAppointments(
            patientName: 'Lucía Hernández Ruiz',
            appointments: appointments ?? [_appointment()],
            organizations: const [('o1', 'Clínica Sana')],
          ),
          requests: req ?? const [],
        );

    testWidgets('saluda, pide ayuda arriba y muestra la próxima cita', (tester) async {
      await _pump(tester, _home(withClinic()));
      expect(find.text('Hola, Lucía Hernández'), findsOneWidget);
      expect(find.text('Te atienden en Clínica Sana'), findsOneWidget);
      expect(find.text('¿Necesitas ayuda ahora?'), findsOneWidget);
      expect(find.text('Pedir ayuda'), findsOneWidget);
      expect(find.text('15:30 · Consulta general'), findsOneWidget);
      expect(find.text('Dra. Mariana Ortiz · Clínica Sana'), findsOneWidget);
      expect(find.text('Confirmada'), findsOneWidget);
      // Ayuda antes que la cita.
      final help = tester.getTopLeft(find.text('¿Necesitas ayuda ahora?')).dy;
      final next = tester.getTopLeft(find.text('Tu próxima cita')).dy;
      expect(help, lessThan(next));
      // No hay accesos directos duplicados de la barra.
      expect(find.text('Mis pagos'), findsNothing);
    });

    testWidgets('la sala sólo se ofrece el día de una videoconsulta confirmada', (tester) async {
      await _pump(
        tester,
        _home(withClinic(appointments: [_appointment(modality: 'VIDEOCONSULTA')])),
      );
      expect(find.text('Entrar a la sala'), findsNothing);
      await _pump(
        tester,
        _home(
          withClinic(
            appointments: [_appointment(modality: 'VIDEOCONSULTA', date: '2026-11-27')],
          ),
        ),
      );
      expect(find.text('Entrar a la sala'), findsOneWidget);
      expect(find.textContaining('Hoy, 15:30'), findsOneWidget);
    });

    testWidgets('sin citas lleva directo a agendar', (tester) async {
      await _pump(tester, _home(withClinic(appointments: const [])));
      expect(find.text('No tienes citas próximas'), findsOneWidget);
      await tester.tap(find.text('Agendar cita'));
      await tester.pumpAndSettle();
      expect(find.text('agendar'), findsOneWidget);
    });

    testWidgets('el expediente y las clínicas llevan a su lugar', (tester) async {
      await _pump(tester, _home(withClinic(req: [_req('o2', 'Consultorio Dr. Ramos', 'PENDING')])));
      expect(find.text('Notas de consulta'), findsOneWidget);
      expect(find.text('Quién puede verlo'), findsOneWidget);
      await tester.ensureVisible(find.text('Consultorio Dr. Ramos'));
      await tester.pumpAndSettle();
      expect(find.text('En revisión'), findsOneWidget);
      await tester.tap(find.text('Consultorio Dr. Ramos'));
      await tester.pumpAndSettle();
      expect(find.text('directorio tab=mis'), findsOneWidget);
    });

    testWidgets('la última alerta se ve junto a «Pedir ayuda»', (tester) async {
      when(() => _panic.forSubject(patientId: any(named: 'patientId'))).thenAnswer(
        (_) async => Success(
          _panicData(
            alerts: [
              PanicAlert.fromJson({
                'alertId': 'x',
                'patientId': 'p1',
                'organizationId': 'o1',
                'status': 'CLOSED',
                'createdAt': DateTime(2026, 11, 27, 16, 24).toUtc().toIso8601String(),
              }),
            ],
          ),
        ),
      );
      await _pump(tester, _home(withClinic()));
      expect(find.text('Última: 27 nov, 16:24 ·'), findsOneWidget);
      expect(find.text('Cerrada'), findsOneWidget);
    });

    testWidgets('en escritorio la ayuda va en la columna derecha', (tester) async {
      await _pump(tester, _home(withClinic()), size: _wide);
      final help = tester.getTopLeft(find.text('¿Necesitas ayuda ahora?'));
      final next = tester.getTopLeft(find.text('Tu próxima cita'));
      expect(help.dx, greaterThan(next.dx));
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin clínica: tres pasos y «Buscar mi clínica»', (tester) async {
      await _pump(tester, _home(const SubjectHomeData()));
      expect(find.text('Tu cuenta está lista.'), findsOneWidget);
      expect(find.text('Para empezar, únete a tu clínica'), findsOneWidget);
      expect(find.text('Busca tu clínica'), findsOneWidget);
      expect(find.text('La clínica te da de alta'), findsOneWidget);
      expect(find.text('¿Necesitas ayuda ahora?'), findsNothing);
      await tester.tap(find.text('Buscar mi clínica'));
      await tester.pumpAndSettle();
      expect(find.text('directorio '), findsOneWidget);
    });

    testWidgets('con solicitud enviada: dice que va en camino', (tester) async {
      await _pump(
        tester,
        _home(SubjectHomeData(requests: [_req('o1', 'Clínica Sana', 'PENDING')])),
      );
      expect(find.text('Tu solicitud va en camino'), findsOneWidget);
      expect(find.text('Enviada el 25 nov · en revisión'), findsOneWidget);
      expect(find.text('Buscar mi clínica'), findsNothing);
      expect(find.text('Buscar otra'), findsOneWidget);
    });
  });

  group('Directorio', () {
    Widget page({DirectoryTab tab = DirectoryTab.search}) =>
        OrgDirectoryPage(initialTab: tab, now: () => _now);

    testWidgets('sin escribir explica qué buscar; busca al escribir', (tester) async {
      when(() => _dir.searchDirectory('sana', nextToken: any(named: 'nextToken'))).thenAnswer(
        (_) async => Success(
          PaginatedList(
            items: [
              _org('o1', 'Clínica Sana', city: 'Querétaro'),
              _org('o2', 'Consultorio Dr. Ramos', type: 'SOLO_PRACTICE', city: 'León'),
              _org('o3', 'Centro Médico Sana', type: 'MEDICAL_CENTER'),
            ],
          ),
        ),
      );
      when(() => _dir.listMyJoinRequests(nextToken: any(named: 'nextToken'))).thenAnswer(
        (_) async => Success(
          PaginatedList(
            items: [
              _req('o1', 'Clínica Sana', 'APPROVED', resolved: '2026-11-20T10:00:00Z'),
              _req('o2', 'Consultorio Dr. Ramos', 'PENDING'),
            ],
          ),
        ),
      );
      await _pump(tester, page());
      expect(find.text('Clínicas'), findsOneWidget);
      expect(find.text('Busca por nombre o ciudad'), findsOneWidget);
      expect(find.text('Buscar'), findsOneWidget); // la pestaña, no un botón
      // El vacío no se suma a la etiqueta del buscador para el lector de pantalla.
      final handle = tester.ensureSemantics();
      final field = tester.getSemantics(find.byType(TextField));
      expect(field.label, isNot(contains('Aparecen')));
      handle.dispose();
      await tester.enterText(find.byType(TextField), 'sana');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('3 resultados'), findsOneWidget);
      expect(find.text('Clínica · Querétaro'), findsOneWidget);
      expect(find.text('Consultorio independiente · León'), findsOneWidget);
      expect(find.text('Te atiende'), findsOneWidget);
      expect(find.text('En revisión'), findsOneWidget);
      expect(find.text('Solicitar'), findsOneWidget);
    });

    testWidgets('una letra no busca; sin resultados lo dice', (tester) async {
      when(
        () => _dir.searchDirectory('zzz', nextToken: any(named: 'nextToken')),
      ).thenAnswer((_) async => const Success(PaginatedList(items: [])));
      await _pump(tester, page());
      await tester.enterText(find.byType(TextField), 'z');
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Escribe al menos 2 letras.'), findsOneWidget);
      verifyNever(() => _dir.searchDirectory(any(), nextToken: any(named: 'nextToken')));
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('No encontramos «zzz»'), findsOneWidget);
    });

    group('Solicitar alta', () {
      setUp(() {
        when(() => _dir.searchDirectory('sana', nextToken: any(named: 'nextToken'))).thenAnswer(
          (_) async =>
              Success(PaginatedList(items: [_org('o1', 'Clínica Sana', city: 'Querétaro')])),
        );
      });

      Future<void> openSheet(WidgetTester tester, {Size size = _phone}) async {
        await _pump(tester, page(), size: size);
        await tester.enterText(find.byType(TextField), 'sana');
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Solicitar'));
        await tester.pumpAndSettle();
      }

      testWidgets('prellena la cuenta y pide la fecha', (tester) async {
        await openSheet(tester);
        expect(find.text('Solicitar alta'), findsOneWidget);
        expect(find.text('Clínica Sana · Querétaro'), findsOneWidget);
        expect(find.text('Lucía Hernández Ruiz'), findsOneWidget);
        expect(find.text('lucia@correo.com'), findsOneWidget);
        expect(find.text('Teléfono (opcional)'), findsOneWidget);
        await tester.tap(find.text('Enviar solicitud'));
        await tester.pumpAndSettle();
        expect(find.text('Elige tu fecha de nacimiento.'), findsOneWidget);
        verifyNever(
          () => _dir.submitJoinRequest(any(), idempotencyKey: any(named: 'idempotencyKey')),
        );
      });

      testWidgets('envía con fecha ISO y pasa a «Mis solicitudes»', (tester) async {
        CreateJoinRequestInput? sent;
        when(
          () => _dir.submitJoinRequest(any(), idempotencyKey: any(named: 'idempotencyKey')),
        ).thenAnswer((i) async {
          sent = i.positionalArguments.first as CreateJoinRequestInput;
          return Success(_req('o1', 'Clínica Sana', 'PENDING'));
        });
        await openSheet(tester);
        await tester.tap(find.text('Elige la fecha'));
        await tester.pumpAndSettle();
        // Selector en modo año: elige 1996 y luego el día 1.
        await tester.tap(find.text('1996'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('1').first);
        await tester.tap(find.text('ACEPTAR'));
        await tester.pumpAndSettle();
        expect(find.text('1 ene 1996'), findsOneWidget);
        when(() => _dir.listMyJoinRequests(nextToken: any(named: 'nextToken'))).thenAnswer(
          (_) async => Success(PaginatedList(items: [_req('o1', 'Clínica Sana', 'PENDING')])),
        );
        await tester.tap(find.text('Enviar solicitud'));
        await tester.pumpAndSettle();
        expect(sent?.birthDate, '1996-01-01');
        expect(sent?.organizationId, 'o1');
        expect(sent?.documentType, isNull);
        expect(find.text('Solicitud enviada a Clínica Sana'), findsOneWidget);
        expect(find.text('Enviada el 25 nov · aún sin respuesta'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
      });

      testWidgets('si ya es paciente lo dice en la hoja', (tester) async {
        when(
          () => _dir.submitJoinRequest(any(), idempotencyKey: any(named: 'idempotencyKey')),
        ).thenAnswer(
          (_) async => const FailureResult(
            PatientsFailure('Ya existe', code: BackendErrorCode.patientAlreadyEnrolled),
          ),
        );
        await openSheet(tester, size: _wide);
        await tester.tap(find.text('Elige la fecha'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('1996'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('1').first);
        await tester.tap(find.text('ACEPTAR'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Enviar solicitud'));
        await tester.pumpAndSettle();
        expect(find.text('Ya eres paciente de esta clínica'), findsOneWidget);
        expect(find.text('Solicitar alta'), findsOneWidget);
      });
    });

    testWidgets('Mis solicitudes: en revisión y resueltas', (tester) async {
      when(() => _dir.listMyJoinRequests(nextToken: any(named: 'nextToken'))).thenAnswer(
        (_) async => Success(
          PaginatedList(
            items: [
              _req('o1', 'Clínica Sana', 'PENDING'),
              _req('o2', 'Hospital Ángeles', 'APPROVED', resolved: '2026-11-20T10:00:00Z'),
              _req(
                'o3',
                'Consultorio Dr. Ramos',
                'REJECTED',
                reason: 'No atendemos nuevos pacientes',
                resolved: '2026-11-18T10:00:00Z',
              ),
            ],
          ),
        ),
      );
      await _pump(tester, page(tab: DirectoryTab.mine));
      expect(find.text('En revisión'), findsOneWidget);
      expect(find.text('Resueltas'), findsOneWidget);
      expect(find.text('Nacimiento'), findsOneWidget);
      expect(find.text('1 jun 1985'), findsOneWidget);
      expect(find.text('Aprobada el 20 nov'), findsOneWidget);
      expect(find.text('Ya eres paciente'), findsOneWidget);
      expect(find.text('Respondida el 18 nov'), findsOneWidget);
      expect(find.text('Buscar otra clínica'), findsOneWidget);
      expect(find.text('3'), findsOneWidget); // contador de la pestaña
    });

    testWidgets('cancelar pide confirmación y refresca', (tester) async {
      when(() => _dir.listMyJoinRequests(nextToken: any(named: 'nextToken'))).thenAnswer(
        (_) async => Success(PaginatedList(items: [_req('o1', 'Clínica Sana', 'PENDING')])),
      );
      when(
        () => _dir.cancelMyJoinRequest('o1'),
      ).thenAnswer((_) async => Success(_req('o1', 'Clínica Sana', 'CANCELLED')));
      await _pump(tester, page(tab: DirectoryTab.mine));
      await tester.tap(find.text('Cancelar solicitud'));
      await tester.pumpAndSettle();
      expect(find.text('¿Cancelar tu solicitud?'), findsOneWidget);
      await tester.tap(find.text('Mantener solicitud'));
      await tester.pumpAndSettle();
      verifyNever(() => _dir.cancelMyJoinRequest(any()));
      await tester.tap(find.text('Cancelar solicitud'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar solicitud').last);
      await tester.pumpAndSettle();
      verify(() => _dir.cancelMyJoinRequest('o1')).called(1);
      expect(find.text('Solicitud cancelada'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('cambiar el parámetro de pestaña cambia de pestaña', (tester) async {
      final tab = ValueNotifier(DirectoryTab.search);
      addTearDown(tab.dispose);
      await _pump(
        tester,
        ValueListenableBuilder(
          valueListenable: tab,
          builder: (_, t, _) => page(tab: t),
        ),
      );
      expect(find.text('Busca por nombre o ciudad'), findsOneWidget);
      tab.value = DirectoryTab.mine;
      await tester.pumpAndSettle();
      expect(find.text('Aún no envías solicitudes'), findsOneWidget);
    });

    testWidgets('sin solicitudes invita a buscar', (tester) async {
      await _pump(tester, page(tab: DirectoryTab.mine));
      expect(find.text('Aún no envías solicitudes'), findsOneWidget);
      await tester.tap(find.text('Buscar clínica'));
      await tester.pumpAndSettle();
      expect(find.text('Busca por nombre o ciudad'), findsOneWidget);
    });
  });
}

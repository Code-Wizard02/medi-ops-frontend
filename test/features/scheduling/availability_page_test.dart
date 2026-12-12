import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/core/errors/failure.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/auth_session.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/user.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_state.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_cubit.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_state.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/organization_context.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/user_profile.dart';
import 'package:medi_ops_frontend/features/scheduling/domain/scheduling_models.dart';
import 'package:medi_ops_frontend/features/scheduling/infrastructure/scheduling_repository.dart';
import 'package:medi_ops_frontend/features/scheduling/presentation/components/availability_sheets.dart';
import 'package:medi_ops_frontend/features/scheduling/presentation/pages/availability_page.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Orgs extends MockCubit<OrganizationsState> implements OrganizationsCubit {}

class _Repo extends Mock implements SchedulingRepository {}

const _phone = Size(412, 915);
const _small = Size(360, 780);
const _wide = Size(1440, 900);

AvailabilityRule _rule(String id, String kind, List<int> days, String start, String end) =>
    AvailabilityRule(ruleId: id, kind: kind, weekdays: days, start: start, end: end);

final _rules = [
  _rule('r1', 'DISPONIBLE', [1, 2, 3, 4, 5], '09:00', '14:00'),
  _rule('r2', 'DISPONIBLE', [1, 2, 3, 4], '16:00', '19:00'),
  _rule('r3', 'DESCANSO', [1, 2, 3, 4, 5], '12:00', '12:30'),
];

const _exceptions = [
  AvailabilityException(blockId: 'b1', date: '2026-12-24', kind: 'BLOQUEO', reason: 'Vacaciones'),
  AvailabilityException(
    blockId: 'b2',
    date: '2026-12-29',
    kind: 'BLOQUEO',
    start: '16:00',
    end: '19:00',
  ),
  AvailabilityException(
    blockId: 'b3',
    date: '2027-01-09',
    kind: 'DISPONIBLE',
    start: '10:00',
    end: '13:00',
    reason: 'Campaña',
  ),
];

Appointment _appt(String date, String time, String status) => Appointment(
  appointmentId: 'a-$time',
  organizationId: 'org',
  patientId: 'p',
  patientName: 'Ana',
  doctorUserId: 'u-doc',
  doctorName: 'QA Medico1',
  serviceId: 's',
  serviceName: 'Consulta',
  date: date,
  time: time,
  durationMin: 30,
  modality: 'PRESENCIAL',
  status: status,
);

Authenticated _session() {
  const user = User(id: 'u-doc', email: 'm@example.com', status: 'ACTIVE', displayName: 'QA');
  return Authenticated(
    AuthSession(
      user: user,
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
  );
}

late _Repo _repo;

void _stub({List<AvailabilityRule>? rules, List<AvailabilityException>? exceptions}) {
  when(() => _repo.availability(any(), any())).thenAnswer(
    (_) async =>
        Success(Availability('America/Mexico_City', rules ?? _rules, exceptions ?? _exceptions)),
  );
}

Future<void> _pump(
  WidgetTester tester, {
  Size size = _phone,
  bool dark = false,
  String doctor = '',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = _Auth();
  whenListen(auth, const Stream<AuthState>.empty(), initialState: _session());
  final orgs = _Orgs();
  whenListen(
    orgs,
    const Stream<OrganizationsState>.empty(),
    initialState: const ActiveOrganizationLoaded('org'),
  );
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<AuthCubit>.value(value: auth),
        BlocProvider<OrganizationsCubit>.value(value: orgs),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildUiTheme(dark ? UiTheme.dark : UiTheme.light),
        locale: const Locale('es'),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en'), Locale('es')],
        home: Scaffold(body: AvailabilityPage(doctorUserId: doctor)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Lleva a la vista lo que se va a tocar (la lista es más alta que la pantalla).
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
}

void main() {
  setUp(() {
    _repo = _Repo();
    serviceLocator.registerSingleton<SchedulingRepository>(_repo);
    when(() => _repo.catalog(any())).thenAnswer(
      (_) async => const Success(
        SchedulingCatalog(
          organizationId: 'org',
          organizationName: 'Clínica E3',
          timezone: 'America/Mexico_City',
          confirmation: 'AUTOMATICA',
          services: [],
          doctors: [Doctor('u-otro', 'Dra. Laura López')],
        ),
      ),
    );
    _stub();
  });

  tearDown(() => serviceLocator.reset());

  group('textos del horario', () {
    test('nombra los días como se dicen', () {
      expect(nombraDias([1, 2, 3, 4, 5]), 'lunes a viernes');
      expect(nombraDias([1, 2, 3, 4, 5, 6, 7]), 'todos los días');
      expect(nombraDias([5]), 'viernes');
      expect(nombraDias([1, 3, 5]), 'lunes, miércoles y viernes');
      expect(nombraDias([6, 7]), 'sábado y domingo');
      expect(nombraDiasEnFrase([5]), 'los viernes');
      expect(nombraDiasEnFrase([1, 2, 3, 4]), 'de lunes a jueves');
      expect(nombraDiasEnFrase([6, 7]), 'los sábados y domingos');
    });

    test('los tramos del día restan los descansos y unen lo que se toca', () {
      expect(tramosDelDia(1, _rules), [(540, 720), (750, 840), (960, 1140)]);
      expect(tramosDelDia(5, _rules), [(540, 720), (750, 840)]);
      expect(tramosDelDia(6, _rules), isEmpty);
      final unidos = [
        _rule('a', 'DISPONIBLE', [1], '09:00', '12:00'),
        _rule('b', 'DISPONIBLE', [1], '11:00', '14:00'),
      ];
      expect(tramosDelDia(1, unidos), [(540, 840)]);
      expect(duracion(450), '7 h 30 min');
      expect(duracion(240), '4 h');
      expect(duracion(45), '45 min');
    });

    test('cuenta sólo las citas vigentes que caen en el tramo', () {
      final agenda = Success(
        Agenda('America/Mexico_City', [
          AgendaDay('2026-12-29', const [], const [], [
            _appt('2026-12-29', '09:00', 'CONFIRMED'),
            _appt('2026-12-29', '16:30', 'SCHEDULED'),
            _appt('2026-12-29', '17:00', 'CANCELLED'),
          ]),
        ]),
      );
      expect(countAppointments(agenda), 2);
      expect(countAppointments(agenda, start: '16:00', end: '19:00'), 1);
      expect(countAppointments(agenda, start: '10:00', end: '16:00'), 0);
      expect(countAppointments(const FailureResult(_Fail())), isNull);
    });

    test('nombra la zona horaria', () {
      expect(nombreZona('America/Mexico_City'), 'hora de Ciudad de México');
      expect(nombreZona('America/New_York'), 'hora de Nueva York');
      expect(nombreZona('Asia/Tokyo'), 'hora de Tokyo');
    });
  });

  for (final size in [_phone, _small, _wide]) {
    for (final dark in [false, true]) {
      final name = '${size.width.toInt()} ${dark ? 'oscuro' : 'claro'}';

      testWidgets('tu horario $name sin desbordes', (tester) async {
        await _pump(tester, size: size, dark: dark);
        expect(tester.takeException(), isNull);
        expect(find.text('Tu horario'), findsOneWidget);
        expect(
          find.text('Lo que se puede agendar en Clínica E3 · hora de Ciudad de México'),
          findsOneWidget,
        );
        expect(find.text('Tu semana'), findsOneWidget);
        expect(find.text('09:00–12:00 · 12:30–14:00 · 16:00–19:00'), findsNWidgets(4));
        expect(find.text('09:00–12:00 · 12:30–14:00'), findsOneWidget);
        expect(find.text('No atiendes'), findsNWidgets(2));
        expect(find.text('Atiendes · lunes a viernes'), findsOneWidget);
        expect(find.text('Descanso · lunes a viernes'), findsOneWidget);
        expect(find.text('No atiendes todo el día'), findsOneWidget);
        expect(find.text('Jueves · Vacaciones'), findsOneWidget);
        expect(find.text('Atiendes 10:00 – 13:00'), findsOneWidget);
        expect(find.text('DIC'), findsNWidgets(2));
        // Las acciones van arriba en ventana ancha y en cada sección en el teléfono.
        final wide = size == _wide;
        expect(find.text('Agregar horario'), wide ? findsOneWidget : findsNothing);
        expect(find.text('Agregar'), wide ? findsNothing : findsOneWidget);
        // Total del día sólo en ventana ancha.
        expect(find.text('7 h 30 min'), wide ? findsNWidgets(4) : findsNothing);
      });

      testWidgets('sin horario $name', (tester) async {
        _stub(rules: const [], exceptions: const []);
        await _pump(tester, size: size, dark: dark);
        expect(tester.takeException(), isNull);
        expect(find.text('Todavía no tienes horario'), findsOneWidget);
        expect(find.text('Sin días especiales'), findsOneWidget);
        expect(find.text('Horarios y descansos'), findsNothing);
      });
    }
  }

  testWidgets('quien gestiona ve el horario de otro médico con su nombre', (tester) async {
    await _pump(tester, doctor: 'u-otro');
    expect(find.text('Horario de atención'), findsOneWidget);
    expect(find.text('Su semana'), findsOneWidget);
    expect(find.textContaining('Dra. Laura López · Lo que se puede agendar'), findsOneWidget);
    expect(find.text('Atiende · lunes a viernes'), findsOneWidget);
    expect(find.text('No atiende'), findsNWidgets(2));
    verify(() => _repo.availability('org', 'u-otro')).called(1);
  });

  testWidgets('un horario de madrugada abre la escala', (tester) async {
    _stub(
      rules: [
        _rule('r', 'DISPONIBLE', [6], '00:00', '24:00'),
      ],
      exceptions: const [],
    );
    await _pump(tester, size: _wide);
    expect(tester.takeException(), isNull);
    expect(find.text('00:00–24:00'), findsOneWidget);
    expect(find.text('24 h'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('24'), findsOneWidget);
    expect(find.text('5'), findsNothing);
  });

  testWidgets('quitar un horario pide confirmación', (tester) async {
    when(() => _repo.deleteRule(any(), any(), any())).thenAnswer((_) async => const Success(null));
    await _pump(tester);
    await _tap(tester, find.bySemanticsLabel('Quitar 16:00 – 19:00, lunes a jueves'));
    await tester.pumpAndSettle();
    expect(find.text('¿Quitar 16:00 – 19:00 de lunes a jueves?'), findsOneWidget);
    expect(find.text('Mantener en el horario'), findsOneWidget);
    await _tap(tester, find.text('Quitar del horario'));
    await tester.pumpAndSettle();
    verify(() => _repo.deleteRule('org', 'u-doc', 'r2')).called(1);
  });

  testWidgets('el título de quitar se lee como frase', (tester) async {
    _stub(
      rules: [
        _rule('t', 'DISPONIBLE', [1, 2, 3, 4, 5, 6, 7], '00:00', '24:00'),
        _rule('v', 'DISPONIBLE', [5], '16:00', '19:00'),
        _rule('d', 'DESCANSO', [1, 2, 3, 4, 5], '12:00', '12:30'),
      ],
    );
    await _pump(tester);
    for (final (label, title) in const [
      ('Quitar 00:00 – 24:00, todos los días', '¿Quitar 00:00 – 24:00 todos los días?'),
      ('Quitar 16:00 – 19:00, viernes', '¿Quitar 16:00 – 19:00 los viernes?'),
      (
        'Quitar 12:00 – 12:30, lunes a viernes',
        '¿Quitar el descanso de lunes a viernes de 12:00 a 12:30?',
      ),
    ]) {
      await _tap(tester, find.bySemanticsLabel(label));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      await _tap(tester, find.text('Mantener en el horario'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('mantener no quita nada', (tester) async {
    await _pump(tester);
    await _tap(tester, find.bySemanticsLabel('Quitar el bloqueo del jueves 24 de diciembre'));
    await tester.pumpAndSettle();
    expect(find.text('¿Quitar el bloqueo del jueves 24 de diciembre?'), findsOneWidget);
    await _tap(tester, find.text('Mantener'));
    await tester.pumpAndSettle();
    verifyNever(() => _repo.deleteException(any(), any(), any(), any()));
  });

  for (final size in [_small, _wide]) {
    testWidgets('agregar al horario ${size.width.toInt()}', (tester) async {
      when(
        () => _repo.addRule(
          any(),
          any(),
          kind: any(named: 'kind'),
          weekdays: any(named: 'weekdays'),
          start: any(named: 'start'),
          end: any(named: 'end'),
        ),
      ).thenAnswer((_) async => const Success(null));
      await _pump(tester, size: size);
      await _tap(tester, find.text(size == _wide ? 'Agregar horario' : 'Agregar'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Se repite cada semana.'), findsOneWidget);
      expect(
        find.text('Atenderás de lunes a viernes de 09:00 a 14:00: 5 h cada día.'),
        findsOneWidget,
      );
      // Sólo los sábados.
      for (final d in ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado']) {
        await _tap(tester, find.bySemanticsLabel(d));
      }
      await tester.pump();
      expect(find.text('Atenderás los sábados de 09:00 a 14:00: 5 h cada día.'), findsOneWidget);
      await _tap(tester, find.text('Agregar al horario').last);
      await tester.pumpAndSettle();
      verify(
        () => _repo.addRule(
          'org',
          'u-doc',
          kind: 'DISPONIBLE',
          weekdays: [6],
          start: '09:00',
          end: '14:00',
        ),
      ).called(1);
      expect(find.text('Horario agregado: sábado, 09:00 – 14:00'), findsOneWidget);
    });
  }

  testWidgets('sin días no se puede agregar y dice por qué', (tester) async {
    await _pump(tester);
    await _tap(tester, find.text('Agregar'));
    await tester.pumpAndSettle();
    for (final d in ['lunes', 'martes', 'miércoles', 'jueves', 'viernes']) {
      await _tap(tester, find.bySemanticsLabel(d));
    }
    await tester.pump();
    expect(find.text('Elige al menos un día'), findsOneWidget);
    await _tap(tester, find.text('Lun a Vie'));
    await tester.pump();
    expect(find.text('Elige al menos un día'), findsNothing);
  });

  testWidgets('bloquear un día avisa de las citas que ya tiene', (tester) async {
    final today = DateTime.now();
    final iso = isoDay(today);
    when(() => _repo.agenda(any(), any(), any(), any())).thenAnswer(
      (_) async => Success(
        Agenda('America/Mexico_City', [
          AgendaDay(iso, const [], const [], [
            _appt(iso, '09:00', 'CONFIRMED'),
            _appt(iso, '10:00', 'SCHEDULED'),
          ]),
        ]),
      ),
    );
    when(
      () => _repo.addException(
        any(),
        any(),
        date: any(named: 'date'),
        kind: any(named: 'kind'),
        start: any(named: 'start'),
        end: any(named: 'end'),
        reason: any(named: 'reason'),
      ),
    ).thenAnswer((_) async => const Success(null));
    await _pump(tester, size: _small);
    await _tap(tester, find.text('Bloquear un día'));
    await tester.pumpAndSettle();
    expect(find.text('Cambia sólo esa fecha; tu semana sigue igual.'), findsOneWidget);
    expect(find.text('Elige la fecha'), findsWidgets);
    // Abrir extra pide horas: el interruptor «Todo el día» desaparece.
    await _tap(tester, find.text('Abro extra'));
    await tester.pump();
    expect(find.text('Todo el día'), findsNothing);
    expect(find.text('Desde'), findsOneWidget);
    await _tap(tester, find.text('No atiendo'));
    await tester.pump();
    expect(find.text('Desde'), findsNothing);

    await _tap(tester, find.text('Elige la fecha').first);
    await tester.pumpAndSettle();
    await _tap(tester, find.textContaining(RegExp(r'^(ACEPTAR|Aceptar)$')));
    await tester.pumpAndSettle();
    expect(find.text('Ese día tienes 2 citas'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.enterText(find.byType(TextField).last, 'Congreso');
    await _tap(tester, find.text('Bloquear el día'));
    await tester.pumpAndSettle();
    verify(
      () => _repo.addException(
        'org',
        'u-doc',
        date: iso,
        kind: 'BLOQUEO',
        start: null,
        end: null,
        reason: 'Congreso',
      ),
    ).called(1);
  });
}

class _Fail extends Failure {
  const _Fail() : super('sin agenda');
}

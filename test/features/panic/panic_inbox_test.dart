import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/auth_session.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/user.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_state.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_cubit.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_state.dart';
import 'package:medi_ops_frontend/features/panic/domain/panic_models.dart';
import 'package:medi_ops_frontend/features/panic/infrastructure/panic_repository.dart';
import 'package:medi_ops_frontend/features/panic/presentation/pages/panic_inbox_page.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/organization_context.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/user_profile.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Orgs extends MockCubit<OrganizationsState> implements OrganizationsCubit {}

class _Panic extends Mock implements PanicRepository {}

late _Panic _repo;
const _phone = Size(412, 1400);
const _wide = Size(1440, 1100);

PanicAlert _alert(
  String id,
  String name, {
  String status = 'OPEN',
  String? message,
  String? phone = '+52 951 123 4567',
  int retries = 0,
  String requester = 'PATIENT',
  String? ackBy,
  String? ackNote,
  String? closedBy,
  List<PanicRecipient> recipients = const [],
}) => PanicAlert(
  alertId: id,
  patientId: 'p-$id',
  patientName: name,
  organizationId: 'org',
  organizationName: 'Clínica E3',
  status: status,
  createdAt: DateTime.now().subtract(const Duration(minutes: 3)),
  requester: requester,
  retries: retries,
  recipientsSummary: const {},
  requestedByName: requester == 'GUARDIAN' ? 'Rosa Pérez' : null,
  message: message,
  contactPhone: phone,
  acknowledgedAt: ackBy == null ? null : DateTime.now().subtract(const Duration(minutes: 1)),
  acknowledgedByName: ackBy,
  acknowledgeNote: ackNote,
  closedByName: closedBy,
  recipients: recipients,
);

Widget _app(Widget home, {bool admin = true}) {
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
            governanceRole: admin ? 'ADMIN' : 'MEMBER',
            operationalRole: 'DOCTOR',
            effectiveCapabilities: [if (admin) 'org.admin', 'panicAlerts.manage'],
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
    initialLocation: '/alertas',
    routes: [
      GoRoute(
        path: '/alertas',
        builder: (_, _) => Scaffold(body: home),
      ),
      GoRoute(
        path: '/alertas/avisos',
        builder: (_, _) => const Scaffold(body: Text('AVISOS')),
      ),
      GoRoute(
        path: '/alertas/:id',
        builder: (_, s) => Scaffold(
          body: PanicAlertPage(
            alertId: s.pathParameters['id']!,
            args: s.extra as PanicAlertArgs?,
            repository: _repo,
          ),
        ),
      ),
      GoRoute(
        path: '/patients/:id',
        builder: (_, _) => const Scaffold(body: Text('FICHA')),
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

Future<void> _pump(WidgetTester tester, {Size size = _phone, bool admin = true}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(PanicInboxPage(repository: _repo), admin: admin));
  await tester.pumpAndSettle();
}

void _inbox(List<PanicAlert> items) =>
    when(() => _repo.inbox(any())).thenAnswer((_) async => Success(PanicPage(items, null)));

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

final _ana = _alert('a1', 'Ana Expediente', message: 'Me falta el aire', retries: 2);
final _mario = _alert(
  'a2',
  'Mario Demo',
  status: 'ACKNOWLEDGED',
  ackBy: 'QA Director',
  ackNote: 'La llamo a su celular',
  requester: 'GUARDIAN',
);

void main() {
  setUpAll(() => registerFallbackValue(_ana));

  setUp(() => _repo = _Panic());

  testWidgets('separa «Sin atender» y «En atención» con acciones en la fila', (tester) async {
    _inbox([_ana, _mario]);
    await _pump(tester);
    expect(find.text('Alertas de pánico'), findsOneWidget);
    expect(find.textContaining('1 sin atender'), findsOneWidget);
    expect(find.text('Sin atender · 1'), findsOneWidget);
    expect(find.text('En atención · 1'), findsOneWidget);
    expect(find.text('«Me falta el aire»'), findsOneWidget);
    expect(find.textContaining('insistió 2 veces'), findsOneWidget);
    expect(find.text('QA Director se encarga'), findsOneWidget);
    expect(find.textContaining('la pidió su tutor'), findsOneWidget);
    expect(find.text('Me encargo'), findsOneWidget);
    expect(find.text('Llamar'), findsOneWidget);
    expect(find.text('Avisos de alertas'), findsOneWidget);
    expect(find.textContaining('no sustituye al 911'), findsOneWidget);
  });

  testWidgets('sin permiso de administrar no ofrece «Avisos de alertas»', (tester) async {
    _inbox([_ana]);
    await _pump(tester, admin: false);
    expect(find.text('Avisos de alertas'), findsNothing);
  });

  testWidgets('bandeja vacía', (tester) async {
    _inbox([]);
    await _pump(tester);
    expect(find.text('No hay alertas por atender'), findsOneWidget);
    expect(find.textContaining('Nada sin atender'), findsOneWidget);
  });

  testWidgets('si no carga, ofrece reintentar', (tester) async {
    when(
      () => _repo.inbox(any()),
    ).thenAnswer((_) async => const FailureResult(PanicFailure('Sin conexión')));
    await _pump(tester);
    expect(find.text('No pudimos abrir la bandeja'), findsOneWidget);
    _inbox([_ana]);
    await _tap(tester, find.text('Reintentar'));
    expect(find.text('Ana Expediente'), findsOneWidget);
  });

  testWidgets('«Me encargo» desde la fila manda la nota', (tester) async {
    _inbox([_ana]);
    when(() => _repo.acknowledge(any(), any(), any())).thenAnswer(
      (_) async => Success(_alert('a1', 'Ana Expediente', status: 'ACKNOWLEDGED', ackBy: 'QA')),
    );
    await _pump(tester);
    await _tap(tester, find.text('Me encargo'));
    expect(find.text('¿Te encargas de esta alerta?'), findsOneWidget);
    expect(find.textContaining('Ana verá en su app'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'La llamo ahora');
    await _tap(tester, find.widgetWithText(UiButton, 'Me encargo').last);
    verify(() => _repo.acknowledge('org', _ana, 'La llamo ahora')).called(1);
    expect(find.text('Listo: el equipo ve que tú la atiendes.'), findsOneWidget);
  });

  testWidgets('en el teléfono el detalle abre en su pantalla con lo que ha pasado', (tester) async {
    final withRecipients = _alert(
      'a1',
      'Ana Expediente',
      message: 'Me falta el aire',
      retries: 1,
      recipients: const [
        PanicRecipient(kind: 'GUARDIAN', delivery: 'SENT', name: 'Rosa Pérez'),
        PanicRecipient(kind: 'EMAIL', delivery: 'FAILED', email: 'urgencias@example.com'),
      ],
    );
    _inbox([withRecipients]);
    await _pump(tester);
    await _tap(tester, find.text('Ana Expediente'));
    expect(find.text('Su mensaje'), findsOneWidget);
    expect(find.textContaining('marca el teléfono de su ficha'), findsOneWidget);
    expect(find.text('Pidió ayuda'), findsOneWidget);
    expect(find.text('Insistió 1 vez más'), findsOneWidget);
    expect(find.text('Rosa Pérez'), findsOneWidget);
    expect(find.text('Enviado'), findsOneWidget);
    expect(find.text('No se pudo enviar'), findsOneWidget);
    expect(find.text('Cerrar sin encargarme'), findsOneWidget);
  });

  testWidgets('cerrar pide qué se hizo y 5 letras de nota', (tester) async {
    _inbox([_mario]);
    when(() => _repo.close(any(), any(), any(), any())).thenAnswer(
      (_) async => Success(_alert('a2', 'Mario Demo', status: 'CLOSED', closedBy: 'QA')),
    );
    await _pump(tester, size: _wide);
    await _tap(tester, find.text('Mario Demo'));
    await _tap(tester, find.text('Cerrar alerta'));
    expect(find.text('Cerrar la alerta'), findsOneWidget);
    expect(find.textContaining('no confirma que la ayuda llegó'), findsOneWidget);
    final close = find.widgetWithText(UiButton, 'Cerrar alerta').last;
    expect(tester.widget<UiButton>(close).onPressed, isNull);
    expect(tester.widget<UiButton>(close).reason, 'Escribe qué pasó');
    await _tap(tester, find.text('No se le pudo contactar'));
    await tester.enterText(find.byType(TextField), 'No');
    await tester.pumpAndSettle();
    expect(tester.widget<UiButton>(close).reason, 'Faltan 3 letras');
    expect(find.text('Escribe un poco más: 5 letras o más.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'No contestó tres veces');
    await tester.pumpAndSettle();
    await _tap(tester, close);
    verify(() => _repo.close('org', _mario, 'NO_CONTACT', 'No contestó tres veces')).called(1);
    expect(find.text('Alerta cerrada. Mario verá que no se le pudo contactar.'), findsOneWidget);
  });

  testWidgets('si alguien se encargó primero, lo dice en el detalle', (tester) async {
    _inbox([_ana]);
    when(() => _repo.acknowledge(any(), any(), any())).thenAnswer((_) async {
      _inbox([_alert('a1', 'Ana Expediente', status: 'ACKNOWLEDGED', ackBy: 'QA Enfer')]);
      return const FailureResult(PanicFailure('Ya cambió', code: 'ALERTA_EN_OTRO_ESTADO'));
    });
    await _pump(tester, size: _wide);
    await _tap(tester, find.text('Ana Expediente'));
    await _tap(tester, find.widgetWithText(UiButton, 'Me encargo').first);
    await _tap(tester, find.widgetWithText(UiButton, 'Me encargo').last);
    expect(find.text('QA Enfer se encargó primero'), findsOneWidget);
    expect(find.text('Cerrar alerta'), findsOneWidget);
  });

  testWidgets('en ventana ancha pide elegir una alerta', (tester) async {
    _inbox([_ana]);
    await _pump(tester, size: _wide);
    expect(find.text('Elige una alerta'), findsOneWidget);
    expect(find.text('Actualizar'), findsOneWidget);
    // En ancho las acciones van en el detalle, no en la fila.
    expect(find.text('Llamar'), findsNothing);
  });
}

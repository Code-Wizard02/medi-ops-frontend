import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/core/errors/failure.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/auth_session.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/user.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_state.dart';
import 'package:medi_ops_frontend/features/notifications/domain/notifications_models.dart';
import 'package:medi_ops_frontend/features/notifications/infrastructure/notifications_repository.dart';
import 'package:medi_ops_frontend/features/notifications/presentation/components/appointment_notifications_timeline.dart';
import 'package:medi_ops_frontend/features/notifications/presentation/components/notification_delivery_detail.dart';
import 'package:medi_ops_frontend/features/notifications/presentation/components/notification_preferences_section.dart';
import 'package:medi_ops_frontend/features/notifications/presentation/pages/notification_preferences_page.dart';
import 'package:medi_ops_frontend/features/notifications/presentation/pages/notifications_console_page.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_cubit.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_state.dart';
import 'package:medi_ops_frontend/features/patients/domain/patient_models.dart';
import 'package:medi_ops_frontend/features/patients/infrastructure/patients_repository.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/organization_context.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/user_profile.dart';
import 'package:medi_ops_frontend/features/scheduling/domain/scheduling_models.dart';
import 'package:medi_ops_frontend/features/scheduling/infrastructure/scheduling_repository.dart';
import 'package:medi_ops_frontend/l10n/app_localizations.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Orgs extends MockCubit<OrganizationsState> implements OrganizationsCubit {}

class _Notifications extends Mock implements NotificationsRepository {}

class _Scheduling extends Mock implements SchedulingRepository {}

class _Patients extends Mock implements PatientsRepository {}

class _Fail extends Failure {
  const _Fail() : super('Sin conexión');
}

const _phone = Size(412, 915);
const _wide = Size(1440, 900);

/// Viernes 27 de noviembre de 2026, 14:50.
final _now = DateTime(2026, 11, 27, 14, 50);
DateTime _clock() => _now;

late _Notifications _repo;
late _Scheduling _scheduling;
late _Patients _patients;

Authenticated _session({bool staff = true, bool canRead = true}) => Authenticated(
  AuthSession(
    user: const User(id: 'u-1', email: 'qa@example.com', status: 'ACTIVE', displayName: 'QA'),
    accessToken: 't',
    idToken: 'i',
    refreshToken: 'r',
    expiresAt: DateTime(2099),
  ),
  UserProfile(
    id: 'u-1',
    email: 'qa.cuenta@example.com',
    status: UserProfileStatus.active,
    displayName: 'QA Dueña',
    memberships: [
      if (staff)
        OrganizationContext(
          organizationId: 'org',
          name: 'Clínica E3',
          type: 'CLINIC',
          status: 'ACTIVE',
          timeZone: 'America/Mexico_City',
          governanceRole: 'OWNER',
          operationalRole: 'ADMIN',
          effectiveCapabilities: [if (canRead) NotificationCaps.read],
        ),
    ],
  ),
);

NotificationLogItem _log(
  String key, {
  String channel = 'EMAIL',
  String template = 'APPOINTMENT_REMINDER',
  String status = 'SENT',
  String? appointmentId = 'apt-1',
  DateTime? at,
  int attempts = 1,
  String? error,
  String? provider,
}) => NotificationLogItem(
  idempotencyKey: key,
  channel: channel,
  template: template,
  status: status,
  attempts: attempts,
  appointmentId: appointmentId,
  error: error,
  providerMessageId: provider,
  createdAt: at ?? DateTime(2026, 11, 27, 11, 5),
);

Appointment _appt(
  String id,
  String patient, {
  String date = '2026-11-28',
  String time = '11:00',
  String status = 'CONFIRMED',
  String doctor = 'QA Medico1',
}) => Appointment(
  appointmentId: id,
  organizationId: 'org',
  patientId: 'pat-$id',
  patientName: patient,
  doctorUserId: 'doc',
  doctorName: doctor,
  serviceId: 's',
  serviceName: 'Consulta',
  date: date,
  time: time,
  durationMin: 30,
  modality: 'PRESENCIAL',
  status: status,
);

/// Un día típico: un WhatsApp que no llegó, su correo sí, uno de ayer y uno del equipo.
final _deliveries = [
  _log('e1', channel: 'WHATSAPP', status: 'FAILED', error: '131026', provider: 'wamid.1'),
  _log('e2'),
  _log(
    'e3',
    template: 'REFERRAL_REQUESTED',
    appointmentId: null,
    at: DateTime(2026, 11, 27, 9, 12),
  ),
  _log(
    'e4',
    channel: 'WHATSAPP',
    status: 'READ',
    appointmentId: 'apt-2',
    at: DateTime(2026, 11, 26, 15),
  ),
  _log(
    'e5',
    template: 'APPOINTMENT_BOOKED',
    status: 'SKIPPED',
    error: 'DESTINATARIO_NO_RESUELTO',
    appointmentId: 'apt-2',
    at: DateTime(2026, 11, 26, 10, 40),
  ),
];

void _stubConsole({
  List<NotificationLogItem>? items,
  bool fail = false,
  List<ScheduledReminder> reminders = const [],
}) {
  final list = items ?? _deliveries;
  when(
    () => _repo.listOrgNotifications(
      any(),
      filters: any(named: 'filters'),
      nextToken: any(named: 'nextToken'),
    ),
  ).thenAnswer((inv) async {
    if (fail) return const FailureResult(_Fail());
    final f = inv.namedArguments[#filters] as NotificationLogFilters;
    return Success(
      NotificationLogPage(
        notifications: [
          for (final n in list)
            if ((f.status == null || n.status == f.status) &&
                (f.channel == null || n.channel == f.channel))
              n,
        ],
      ),
    );
  });
  when(
    () => _repo.listOrgReminders(
      any(),
      date: any(named: 'date'),
      limit: any(named: 'limit'),
      nextToken: any(named: 'nextToken'),
    ),
  ).thenAnswer(
    (_) async => Success(ScheduledRemindersPage(date: '2026-11-30', reminders: reminders)),
  );
  when(() => _scheduling.appointment(any(), any())).thenAnswer((inv) async {
    final id = inv.positionalArguments[1] as String;
    return Success(switch (id) {
      'apt-1' => _appt('apt-1', 'Mario Demo 1127113311'),
      'apt-2' => _appt('apt-2', 'Lucía Ramos Prieto', date: '2026-11-27', time: '15:00'),
      _ => _appt(id, 'Ana Expediente', date: '2026-11-30', time: '10:00'),
    });
  });
}

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  Size size = _phone,
  bool dark = false,
  AuthState? session,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = _Auth();
  whenListen(auth, const Stream<AuthState>.empty(), initialState: session ?? _session());
  final orgs = _Orgs();
  whenListen(
    orgs,
    const Stream<OrganizationsState>.empty(),
    initialState: const ActiveOrganizationLoaded('org'),
  );
  final router = GoRouter(
    initialLocation: '/page',
    routes: [
      GoRoute(
        path: '/page',
        builder: (_, _) => Scaffold(body: page),
      ),
      GoRoute(
        path: '/notificaciones/envio',
        builder: (_, s) => Scaffold(
          body: NotificationDeliveryPage(args: s.extra as DeliveryDetailArgs?, now: _clock),
        ),
      ),
      GoRoute(path: '/agenda/cita/:id', builder: (_, s) => Text('Ir ${s.uri}')),
      GoRoute(path: '/patients/:id', builder: (_, s) => Text('Ir ${s.uri}')),
      GoRoute(path: '/profile/patient/datos', builder: (_, s) => Text('Ir ${s.uri}')),
      GoRoute(path: '/profile/patient/datos/avisos', builder: (_, s) => Text('Ir ${s.uri}')),
      GoRoute(path: '/notificaciones/preferencias', builder: (_, s) => Text('Ir ${s.uri}')),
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
          AppLocalizations.delegate,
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

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 300, scrollable: find.byType(Scrollable).first);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _button(String label) => find.byWidgetPredicate((w) => w is UiButton && w.label == label);

Finder _switch(String label) =>
    find.byWidgetPredicate((w) => w is UiSwitch && w.semanticLabel == label);

Finder _textContaining(String part) =>
    find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains(part));

NotificationPreferencesEnvelope _env({
  bool email = true,
  bool whatsapp = false,
  DateTime? consent,
  int lead = 24,
}) => NotificationPreferencesEnvelope(
  preferences: NotificationPreferences(
    emailEnabled: email,
    whatsappEnabled: whatsapp,
    reminderLeadHours: lead,
    whatsappConsentAt: consent,
  ),
);

MyPatient _mine({String? phone = '+52 55 1127 1133', bool verified = true}) => MyPatient(
  patient: Patient(
    patientId: 'pat-1',
    fullName: 'QA Paciente',
    birthDate: DateTime(1990, 3, 15),
    version: 1,
    hasLinkedAccount: true,
    phone: phone,
    phoneVerified: verified,
    email: 'qa.e3.pac@example.com',
  ),
  guardians: const [],
);

void _stubPrefs(NotificationPreferencesEnvelope env, {MyPatient? mine, bool noRecord = false}) {
  when(() => _repo.getPreferences(any())).thenAnswer((_) async => Success(env));
  when(
    () => _repo.updatePreferences(
      any(),
      emailEnabled: any(named: 'emailEnabled'),
      whatsappEnabled: any(named: 'whatsappEnabled'),
      whatsappConsentAccepted: any(named: 'whatsappConsentAccepted'),
      reminderLeadHours: any(named: 'reminderLeadHours'),
    ),
  ).thenAnswer((inv) async {
    final consent = inv.namedArguments[#whatsappConsentAccepted] as bool?;
    return Success(
      _env(
        email: inv.namedArguments[#emailEnabled] as bool,
        whatsapp: inv.namedArguments[#whatsappEnabled] as bool,
        lead: inv.namedArguments[#reminderLeadHours] as int? ?? 24,
        consent: consent == true ? DateTime(2026, 11, 27) : env.preferences.whatsappConsentAt,
      ),
    );
  });
  when(
    () => _patients.me(),
  ).thenAnswer((_) async => noRecord ? const FailureResult(_Fail()) : Success(mine ?? _mine()));
}

void main() {
  setUpAll(() {
    registerFallbackValue(const NotificationPreferencesTarget.user());
    registerFallbackValue(NotificationLogFilters(from: DateTime(2026), to: DateTime(2026)));
    registerFallbackValue(DateTime(2026));
  });

  setUp(() {
    _repo = _Notifications();
    _scheduling = _Scheduling();
    _patients = _Patients();
    serviceLocator
      ..registerSingleton<NotificationsRepository>(_repo)
      ..registerSingleton<SchedulingRepository>(_scheduling)
      ..registerSingleton<PatientsRepository>(_patients);
  });

  tearDown(() => serviceLocator.reset());

  group('Consola · Envíos', () {
    testWidgets('por día, con qué se avisó, de qué cita y cómo le fue en palabras', (tester) async {
      _stubConsole();
      await _pump(tester, const NotificationsConsolePage(now: _clock));
      expect(find.text('Notificaciones'), findsOneWidget);
      expect(find.text('Lo que la clínica envía por correo y WhatsApp.'), findsOneWidget);
      expect(find.text('Envíos'), findsOneWidget);
      expect(find.text('Recordatorios'), findsOneWidget);
      expect(find.text('Un aviso no se pudo enviar'), findsOneWidget);
      expect(
        find.text('El recordatorio de Mario Demo por WhatsApp, hoy a las 11:05.'),
        findsOneWidget,
      );
      expect(find.text('Hoy · viernes 27'), findsOneWidget);
      expect(find.text('Mario Demo 1127113311 · cita de mañana, 11:00'), findsNWidgets(2));
      expect(find.text('No se pudo enviar'), findsWidgets);
      expect(find.text('· Por WhatsApp'), findsWidgets);
      expect(find.text('Para alguien del equipo'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Ayer · jueves 26'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Lucía Ramos Prieto · cita de hoy, 15:00'), findsNWidgets(2));
      // Nunca códigos del proveedor ni identificadores.
      expect(find.textContaining('131026'), findsNothing);
      expect(find.textContaining('apt-1'), findsNothing);
      expect(find.textContaining('wamid'), findsNothing);
    });

    testWidgets('en el teléfono el envío abre su detalle: qué pasó y qué hacer', (tester) async {
      _stubConsole();
      await _pump(tester, const NotificationsConsolePage(now: _clock));
      await _tap(tester, _button('Ver qué pasó'));
      expect(find.text('Recordatorio de la cita'), findsOneWidget);
      expect(find.text('Ese número no recibe mensajes de WhatsApp.'), findsWidgets);
      expect(_textContaining('Qué hacer: Por correo sí le llegó.'), findsOneWidget);
      expect(find.text('Mario Demo 1127113311'), findsOneWidget);
      expect(find.text('Mañana, 11:00'), findsOneWidget);
      expect(_button('Ver la cita'), findsOneWidget);
      expect(_button('Reintentar'), findsNothing);
      expect(find.text('Qué pasó'), findsOneWidget);
      expect(find.text('Salió por WhatsApp'), findsOneWidget);
      expect(find.text('No le llegó'), findsOneWidget);
      await _tap(tester, _button('Ver la cita'));
      expect(find.text('Ir /agenda/cita/apt-1'), findsOneWidget);
    });

    testWidgets('lo que no se envió por falta de correo lleva a su ficha', (tester) async {
      _stubConsole();
      await _pump(tester, const NotificationsConsolePage(now: _clock));
      await _tap(tester, find.text('Cita agendada'));
      expect(find.text('No tiene correo en su ficha.'), findsWidgets);
      await _tap(tester, _button('Ir a su ficha'));
      expect(find.text('Ir /patients/pat-apt-2'), findsOneWidget);
    });

    testWidgets('en ventana ancha el que no llegó se abre al lado', (tester) async {
      _stubConsole();
      await _pump(tester, const NotificationsConsolePage(now: _clock), size: _wide);
      expect(_button('Actualizar'), findsOneWidget);
      expect(find.bySemanticsLabel('Cerrar el detalle'), findsOneWidget);
      expect(find.text('Ese número no recibe mensajes de WhatsApp.'), findsWidgets);
      await tester.tap(find.bySemanticsLabel('Cerrar el detalle'));
      await tester.pumpAndSettle();
      expect(find.text('Elige un envío'), findsOneWidget);
      await tester.tap(find.text('Interconsulta solicitada'));
      await tester.pumpAndSettle();
      expect(find.text('Alguien del equipo'), findsOneWidget);
    });

    testWidgets('filtros en una hoja; los activos se ven y se cuentan', (tester) async {
      _stubConsole();
      await _pump(tester, const NotificationsConsolePage(now: _clock));
      await _tap(tester, find.text('Filtros'));
      expect(find.text('Periodo'), findsOneWidget);
      expect(find.text('Por dónde'), findsOneWidget);
      expect(find.text('Cómo le fue'), findsOneWidget);
      await tester.tap(find.text('WhatsApp').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('No se pudo enviar').last);
      await tester.pumpAndSettle();
      await tester.tap(_button('Aplicar'));
      await tester.pumpAndSettle();
      final f =
          verify(
                () => _repo.listOrgNotifications(
                  any(),
                  filters: captureAny(named: 'filters'),
                  nextToken: any(named: 'nextToken'),
                ),
              ).captured.last
              as NotificationLogFilters;
      expect(f.channel, 'WHATSAPP');
      expect(f.status, 'FAILED');
      expect(find.text('1 envío en los últimos 7 días'), findsOneWidget);
      expect(find.text('Un aviso no se pudo enviar'), findsNothing);
    });

    testWidgets('elegir fechas: más de 6 meses no se puede aplicar', (tester) async {
      _stubConsole();
      await _pump(tester, const NotificationsConsolePage(now: _clock));
      await _tap(tester, find.text('Filtros'));
      await tester.tap(find.text('Elegir fechas'));
      await tester.pumpAndSettle();
      expect(find.text('Desde'), findsOneWidget);
      expect(find.text('Hasta 6 meses a la vez.'), findsOneWidget);
    });

    testWidgets('sin envíos: qué aparecerá y un atajo a 30 días', (tester) async {
      _stubConsole(items: const []);
      await _pump(tester, const NotificationsConsolePage(now: _clock));
      expect(find.text('Sin envíos en los últimos 7 días'), findsOneWidget);
      await _tap(tester, _button('Ver los últimos 30 días'));
      expect(find.text('Sin envíos en los últimos 30 días'), findsOneWidget);
    });

    testWidgets('si no carga, lo dice y deja volver a intentar', (tester) async {
      _stubConsole(fail: true);
      await _pump(tester, const NotificationsConsolePage(now: _clock));
      expect(find.text('No pudimos cargar los envíos'), findsOneWidget);
      expect(_button('Volver a intentar'), findsOneWidget);
    });

    testWidgets('sin permiso para ver envíos, sin jerga', (tester) async {
      _stubConsole();
      await _pump(
        tester,
        const NotificationsConsolePage(now: _clock),
        session: _session(canRead: false),
      );
      expect(find.text('No puedes ver las notificaciones de esta clínica'), findsOneWidget);
      expect(find.textContaining('notifications.read'), findsNothing);
    });
  });

  group('Consola · Recordatorios', () {
    testWidgets('el día, quién, con quién, a qué hora y cuándo sale', (tester) async {
      _stubConsole(
        reminders: [
          ScheduledReminder(
            appointmentId: 'apt-3',
            patientId: 'p',
            doctorUserId: 'd',
            time: '10:00',
            status: 'CONFIRMED',
            reminderScheduledAt: DateTime(2026, 11, 29, 10),
          ),
        ],
      );
      await _pump(tester, const NotificationsConsolePage(now: _clock));
      await _tap(tester, find.text('Recordatorios'));
      expect(find.text('Viernes 27 de noviembre'), findsOneWidget);
      expect(find.text('Hoy'), findsWidgets);
      expect(find.text('Por enviar · 1'), findsOneWidget);
      expect(find.text('Ana Expediente'), findsOneWidget);
      expect(find.text('Con QA Medico1 · Confirmada'), findsOneWidget);
      expect(find.text('Sale el domingo a las 10:00 · 1 día antes'), findsOneWidget);
      expect(find.textContaining('Cada paciente elige con cuánta anticipación'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Día siguiente'));
      await tester.pumpAndSettle();
      expect(find.text('Sábado 28 de noviembre'), findsOneWidget);
      expect(find.text('Mañana'), findsOneWidget);
    });

    testWidgets('día sin recordatorios', (tester) async {
      _stubConsole();
      await _pump(tester, const NotificationsConsolePage(now: _clock));
      await _tap(tester, find.text('Recordatorios'));
      expect(find.text('No hay recordatorios por enviar'), findsOneWidget);
      await _tap(tester, _button('Ir a Envíos'));
      expect(find.text('Un aviso no se pudo enviar'), findsOneWidget);
    });
  });

  group('Avisos y recordatorios', () {
    testWidgets('paciente: por dónde, el recordatorio y qué le avisamos', (tester) async {
      _stubPrefs(_env(whatsapp: true, consent: DateTime(2026, 11, 12)));
      await _pump(tester, const NotificationPreferencesPage(), session: _session(staff: false));
      expect(find.text('Avisos y recordatorios'), findsOneWidget);
      expect(find.text('Por dónde te avisamos'), findsOneWidget);
      expect(find.text('qa.e3.pac@example.com'), findsOneWidget);
      expect(find.text('+52 55 1127 1133'), findsOneWidget);
      expect(find.text('Diste tu permiso el 12 nov 2026'), findsOneWidget);
      expect(find.text('Los cambios se guardan solos.'), findsOneWidget);
      expect(find.text('1 día antes'), findsOneWidget);
      expect(find.text('Cuando el médico emite una receta.'), findsOneWidget);
      expect(_button('Guardar preferencias'), findsNothing);
      verify(
        () => _repo.getPreferences(
          any(
            that: isA<NotificationPreferencesTarget>().having(
              (t) => t.kind,
              'kind',
              NotificationPreferencesTargetKind.patient,
            ),
          ),
        ),
      ).called(1);
    });

    testWidgets('apagar el correo se guarda solo', (tester) async {
      _stubPrefs(_env());
      await _pump(tester, const NotificationPreferencesPage(), session: _session(staff: false));
      await _tap(tester, _switch('Avisos por correo'));
      verify(
        () => _repo.updatePreferences(
          any(),
          emailEnabled: false,
          whatsappEnabled: false,
          whatsappConsentAccepted: null,
          reminderLeadHours: 24,
        ),
      ).called(1);
      expect(find.text('No te llegará ningún aviso'), findsOneWidget);
      expect(find.text('Apagado'), findsOneWidget);
    });

    testWidgets('WhatsApp: el permiso en una hoja y un aviso breve al activarlo', (tester) async {
      _stubPrefs(_env());
      await _pump(tester, const NotificationPreferencesPage(), session: _session(staff: false));
      await _tap(tester, _switch('Avisos por WhatsApp'));
      expect(find.text('¿Te avisamos también por WhatsApp?'), findsOneWidget);
      expect(find.text('Al +52 55 1127 1133, el número que verificaste.'), findsOneWidget);
      await tester.tap(_button('Acepto'));
      await tester.pumpAndSettle();
      verify(
        () => _repo.updatePreferences(
          any(),
          emailEnabled: true,
          whatsappEnabled: true,
          whatsappConsentAccepted: true,
          reminderLeadHours: 24,
        ),
      ).called(1);
      expect(find.text('Listo, te avisaremos también por WhatsApp.'), findsOneWidget);
    });

    testWidgets('al aceptar, la fila se ve activa mientras se guarda', (tester) async {
      _stubPrefs(_env());
      final pending = Completer<AppResult<NotificationPreferencesEnvelope>>();
      when(
        () => _repo.updatePreferences(
          any(),
          emailEnabled: any(named: 'emailEnabled'),
          whatsappEnabled: any(named: 'whatsappEnabled'),
          whatsappConsentAccepted: any(named: 'whatsappConsentAccepted'),
          reminderLeadHours: any(named: 'reminderLeadHours'),
        ),
      ).thenAnswer((_) => pending.future);
      await _pump(tester, const NotificationPreferencesPage(), session: _session(staff: false));
      await _tap(tester, _switch('Avisos por WhatsApp'));
      await tester.tap(_button('Acepto'));
      await tester.pumpAndSettle();
      expect(tester.widget<UiSwitch>(_switch('Avisos por WhatsApp')).value, isTrue);
      expect(find.textContaining('Diste tu permiso'), findsOneWidget);
      pending.complete(Success(_env(whatsapp: true, consent: DateTime(2026, 11, 27))));
      await tester.pumpAndSettle();
      expect(find.text('Listo, te avisaremos también por WhatsApp.'), findsOneWidget);
    });

    testWidgets('WhatsApp sin verificar se resuelve en su fila', (tester) async {
      _stubPrefs(_env(), mine: _mine(verified: false));
      await _pump(tester, const NotificationPreferencesPage(), session: _session(staff: false));
      expect(_textContaining('sin verificar'), findsOneWidget);
      expect(_button('Verificar mi número'), findsOneWidget);
      final sw = tester.widget<UiSwitch>(_switch('Avisos por WhatsApp'));
      expect(sw.onChanged, isNull);
      await _tap(tester, _button('Verificar mi número'));
      expect(find.text('Ir /profile/patient/datos'), findsOneWidget);
    });

    testWidgets('anticipación en una hoja de 6 opciones', (tester) async {
      _stubPrefs(_env());
      await _pump(tester, const NotificationPreferencesPage(), session: _session(staff: false));
      await _tap(tester, find.text('1 día antes'));
      expect(find.text('¿Cuándo te recordamos tus citas?'), findsOneWidget);
      for (final o in ['2 horas antes', '6 horas antes', '12 horas antes', '3 días antes']) {
        expect(find.text(o), findsOneWidget);
      }
      await tester.tap(find.text('2 días antes'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Guardar'));
      await tester.pumpAndSettle();
      verify(
        () => _repo.updatePreferences(
          any(),
          emailEnabled: true,
          whatsappEnabled: false,
          whatsappConsentAccepted: null,
          reminderLeadHours: 48,
        ),
      ).called(1);
      expect(find.text('2 días antes'), findsOneWidget);
    });

    testWidgets('equipo: interconsultas y alertas, sin recordatorio de citas', (tester) async {
      _stubPrefs(_env(), noRecord: true);
      await _pump(tester, const NotificationPreferencesPage());
      expect(find.text('qa.cuenta@example.com'), findsOneWidget);
      expect(
        find.text('Aún no se puede verificar un número desde una cuenta del equipo'),
        findsOneWidget,
      );
      expect(find.textContaining('interconsulta'), findsWidgets);
      expect(find.text('Recordatorio de tus citas'), findsNothing);
    });

    testWidgets('representado: sus medios, su recordatorio y lo que te llega a ti', (tester) async {
      when(() => _repo.getPreferences(any())).thenAnswer((inv) async {
        final t = inv.positionalArguments.first as NotificationPreferencesTarget;
        return Success(t.kind == NotificationPreferencesTargetKind.user ? _env() : _env(lead: 48));
      });
      await _pump(
        tester,
        SingleChildScrollView(
          child: NotificationPreferencesSection.represented(
            patientId: 'pat-9',
            patientName: 'Mateo Ruiz Campos',
          ),
        ),
        session: _session(staff: false),
      );
      expect(find.text('Por dónde le avisamos'), findsOneWidget);
      expect(find.text('2 días antes'), findsOneWidget);
      expect(find.text('Uno por cita. A ti te llega a la misma hora.'), findsOneWidget);
      expect(find.text('A ti te llegan sus avisos por correo'), findsOneWidget);
      await _tap(tester, find.text('Cámbialo en tus avisos'));
      expect(find.text('Ir /notificaciones/preferencias?cuenta=1'), findsOneWidget);
    });
  });

  group('Avisos de una cita', () {
    void stubTimeline(List<NotificationLogItem> items, {NotificationPreferencesEnvelope? prefs}) {
      when(
        () => _repo.listSubjectAppointmentNotifications(any(), patientId: any(named: 'patientId')),
      ).thenAnswer(
        (_) async =>
            Success(AppointmentNotifications(appointmentId: 'apt-1', notifications: items)),
      );
      when(() => _repo.listStaffAppointmentNotifications(any(), any())).thenAnswer(
        (_) async =>
            Success(AppointmentNotifications(appointmentId: 'apt-1', notifications: items)),
      );
      when(() => _repo.getPreferences(any())).thenAnswer((_) async => Success(prefs ?? _env()));
    }

    Widget subject({Appointment? appointment}) => SingleChildScrollView(
      child: AppointmentNotificationsTimeline.subject(
        appointmentId: 'apt-1',
        appointment: appointment,
        now: _clock,
      ),
    );

    testWidgets('una fila por aviso, cada medio en una línea y el fallo arriba', (tester) async {
      stubTimeline([
        _log('r1', channel: 'WHATSAPP', status: 'FAILED', error: '131026', provider: 'w'),
        _log('r2'),
        _log('b1', template: 'APPOINTMENT_BOOKED', at: DateTime(2026, 11, 24, 11, 2)),
      ]);
      await _pump(tester, subject());
      expect(find.text('Avisos'), findsOneWidget);
      expect(find.text('No pudimos enviarte el recordatorio por WhatsApp'), findsOneWidget);
      expect(
        find.text('Tu número no recibe mensajes de WhatsApp. Por correo sí te llegó.'),
        findsOneWidget,
      );
      expect(find.text('Recordatorio'), findsOneWidget);
      expect(find.text('Hoy, 11:05'), findsOneWidget);
      expect(_textContaining('Correo: enviado'), findsNWidgets(2));
      expect(_textContaining('WhatsApp: no se pudo enviar'), findsOneWidget);
      expect(find.text('24 nov, 11:02'), findsOneWidget);
      expect(find.textContaining('131026'), findsNothing);
      expect(find.textContaining('Detalle técnico'), findsNothing);
      await _tap(tester, _button('Revisar mi número'));
      expect(find.text('Ir /profile/patient/datos'), findsOneWidget);
    });

    testWidgets('el recordatorio que aún no sale: cuándo y por dónde', (tester) async {
      stubTimeline([
        _log('b1', template: 'APPOINTMENT_BOOKED', at: DateTime(2026, 11, 25, 18, 20)),
      ], prefs: _env(whatsapp: true, consent: DateTime(2026, 11, 1)));
      await _pump(
        tester,
        subject(
          appointment: _appt('apt-1', 'Yo', date: '2026-11-30', time: '10:00'),
        ),
      );
      expect(find.text('Se enviará un día antes, a las 10:00'), findsOneWidget);
      expect(find.text('Por correo y WhatsApp'), findsOneWidget);
    });

    testWidgets('sin avisos porque tiene todo apagado: lleva a activarlos', (tester) async {
      stubTimeline(const [], prefs: _env(email: false));
      await _pump(tester, subject(appointment: _appt('apt-1', 'Yo', date: '2026-11-30')));
      expect(find.text('No te hemos enviado avisos de esta cita'), findsOneWidget);
      await _tap(tester, _button('Activar avisos'));
      expect(find.text('Ir /profile/patient/datos/avisos'), findsOneWidget);
    });

    testWidgets('equipo: «Avisos al paciente» con qué hacer, sin códigos', (tester) async {
      stubTimeline([
        _log('r1', channel: 'WHATSAPP', status: 'FAILED', error: '131026', provider: 'w'),
        _log('r2'),
      ]);
      await _pump(
        tester,
        const SingleChildScrollView(
          child: AppointmentNotificationsTimeline.staff(
            organizationId: 'org',
            appointmentId: 'apt-1',
            now: _clock,
          ),
        ),
      );
      expect(find.text('Avisos al paciente'), findsOneWidget);
      expect(find.text('El recordatorio por WhatsApp no le llegó'), findsOneWidget);
      expect(
        find.text(
          'Ese número no recibe mensajes de WhatsApp. Por correo sí le llegó. Pídele que '
          'revise su número en «Mis datos».',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Vemos qué se envió y cuándo, no el mensaje ni el correo o teléfono.'),
        findsOneWidget,
      );
      verifyNever(() => _repo.getPreferences(any()));
    });
  });
}

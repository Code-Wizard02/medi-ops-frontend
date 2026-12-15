import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_cubit.dart';
import 'package:medi_ops_frontend/features/organizations/presentation/cubits/organizations_state.dart';
import 'package:medi_ops_frontend/features/scheduling/domain/scheduling_models.dart';
import 'package:medi_ops_frontend/features/telemedicine/domain/telemedicine_models.dart';
import 'package:medi_ops_frontend/features/telemedicine/infrastructure/telemedicine_repository.dart';
import 'package:medi_ops_frontend/features/telemedicine/presentation/components/video_room_widgets.dart';
import 'package:medi_ops_frontend/features/telemedicine/presentation/pages/referrals_inbox_page.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Orgs extends MockCubit<OrganizationsState> implements OrganizationsCubit {}

class _Tele extends Mock implements TelemedicineRepository {}

late _Tele _repo;
const _phone = Size(412, 1400);
const _wide = Size(1440, 1100);

Referral _ref(String id, String name, {String status = 'PENDING', String? whatsapp}) => Referral(
  referralId: id,
  patientId: 'p-$id',
  patientName: name,
  organizationId: 'org',
  requesterUserId: 'm2',
  requesterName: 'QA Medico2',
  receiverUserId: 'u',
  receiverName: 'QA Director',
  reason: 'Segunda opinión sobre el control de presión.',
  scope: 'NOTAS',
  days: 7,
  status: status,
  createdAt: DateTime.now().subtract(const Duration(hours: 1)),
  expiresAt: DateTime(2026, 12, 21, 15, 31),
  whatsappRoutingUrl: whatsapp,
);

Widget _app(Widget home) {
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
        path: '/interconsultas/:id',
        builder: (_, s) => Scaffold(
          body: ReferralDetailPage(
            referralId: s.pathParameters['id']!,
            referral: s.extra as Referral?,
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
  return BlocProvider<OrganizationsCubit>.value(
    value: orgs,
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

Future<void> _pump(WidgetTester tester, Widget home, {Size size = _phone}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(home));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void _inbox(List<Referral> items) =>
    when(() => _repo.inbox(any())).thenAnswer((_) async => Success(ReferralPage(items, null)));

Appointment _appt() {
  final start = DateTime.now().add(const Duration(hours: 2));
  return Appointment(
    appointmentId: 'c1',
    organizationId: 'org',
    patientId: 'p1',
    patientName: 'Mario Demo',
    doctorUserId: 'm1',
    doctorName: 'QA Medico1',
    serviceId: 's1',
    serviceName: 'Videoconsulta',
    date: '',
    time: '',
    durationMin: 30,
    modality: 'VIDEOCONSULTA',
    status: 'CONFIRMED',
    start: start,
    end: start.add(const Duration(minutes: 30)),
  );
}

VideoRoom _room({
  bool hasLink = false,
  bool participant = true,
  bool canEdit = true,
  bool passed = false,
}) {
  final start = passed
      ? DateTime.now().subtract(const Duration(hours: 2))
      : DateTime.now().add(const Duration(hours: 2));
  return VideoRoom(
    appointmentId: 'c1',
    hasLink: hasLink,
    openNow: false,
    participant: participant,
    canEdit: canEdit,
    linkHint: hasLink ? 'meet.google.com/xqs-····-fsk' : null,
    opensAt: start.subtract(const Duration(minutes: 15)),
    closesAt: start.add(const Duration(minutes: 45)),
    setByName: hasLink ? 'QA Director' : null,
    setAt: hasLink ? DateTime.now() : null,
    appointmentStatus: 'CONFIRMED',
  );
}

void main() {
  setUp(() => _repo = _Tele());

  group('Interconsultas', () {
    testWidgets('separa «Por responder» y «En curso»', (tester) async {
      _inbox([_ref('r1', 'Ana Expediente'), _ref('r2', 'Lucía Ramos', status: 'ACCEPTED')]);
      await _pump(tester, const _Inbox());
      expect(find.textContaining('1 por responder'), findsOneWidget);
      expect(find.text('Por responder · 1'), findsOneWidget);
      expect(find.text('En curso · 1'), findsOneWidget);
      expect(find.textContaining('De QA Medico2 · hoy'), findsOneWidget);
      expect(find.text('De QA Medico2 · la lees hasta el 21 dic'), findsOneWidget);
    });

    testWidgets('vacía', (tester) async {
      _inbox([]);
      await _pump(tester, const _Inbox());
      expect(find.text('No tienes interconsultas por responder'), findsOneWidget);
    });

    testWidgets('aceptar desde el detalle (teléfono)', (tester) async {
      final r = _ref('r1', 'Ana Expediente');
      _inbox([r]);
      when(
        () => _repo.accept(any(), any(), any()),
      ).thenAnswer((_) async => Success(_ref('r1', 'Ana Expediente', status: 'ACCEPTED')));
      await _pump(tester, const _Inbox());
      await _tap(tester, find.text('Ana Expediente'));
      expect(find.text('Lo que te pide'), findsOneWidget);
      expect(find.text('Podrás ver'), findsOneWidget);
      expect(find.textContaining('vence sola'), findsOneWidget);
      await _tap(tester, find.text('Aceptar'));
      verify(() => _repo.accept('org', 'p-r1', 'r1')).called(1);
      expect(find.textContaining('Puedes leer su expediente hasta el'), findsOneWidget);
      expect(find.text('Cerrar con conclusión'), findsOneWidget);
    });

    testWidgets('rechazar pide 5 letras de motivo', (tester) async {
      _inbox([_ref('r1', 'Ana Expediente')]);
      when(
        () => _repo.reject(any(), any(), any(), any()),
      ).thenAnswer((_) async => Success(_ref('r1', 'Ana Expediente', status: 'REJECTED')));
      await _pump(tester, const _Inbox(), size: _wide);
      await _tap(tester, find.text('Ana Expediente'));
      await _tap(tester, find.text('Rechazar'));
      expect(find.text('Rechazar la interconsulta'), findsOneWidget);
      final reject = find.widgetWithText(UiButton, 'Rechazar').last;
      await tester.enterText(find.byType(TextField), 'No');
      await tester.pumpAndSettle();
      expect(tester.widget<UiButton>(reject).reason, 'Faltan 3 letras');
      await tester.enterText(find.byType(TextField), 'No es de mi especialidad');
      await tester.pumpAndSettle();
      await _tap(tester, reject);
      verify(() => _repo.reject('org', 'p-r1', 'r1', 'No es de mi especialidad')).called(1);
      expect(find.text('Rechazaste la interconsulta. QA Medico2 verá tu motivo.'), findsOneWidget);
    });

    testWidgets('cerrar con conclusión y WhatsApp en una en curso', (tester) async {
      final r = _ref('r2', 'Lucía Ramos', status: 'ACCEPTED', whatsapp: 'https://wa.me/5215550000');
      _inbox([r]);
      when(
        () => _repo.close(any(), any(), any(), any()),
      ).thenAnswer((_) async => Success(_ref('r2', 'Lucía Ramos', status: 'CLOSED')));
      await _pump(tester, const _Inbox(), size: _wide);
      await _tap(tester, find.text('Lucía Ramos'));
      expect(find.text('Hablar con QA Medico2 por WhatsApp'), findsOneWidget);
      await _tap(tester, find.text('Cerrar con conclusión'));
      expect(find.textContaining('ya no se puede editar'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Mantener la dosis y repetir estudios.');
      await tester.pumpAndSettle();
      await _tap(tester, find.widgetWithText(UiButton, 'Cerrar').last);
      verify(
        () => _repo.close('org', 'p-r2', 'r2', 'Mantener la dosis y repetir estudios.'),
      ).called(1);
      expect(find.text('Listo: tu conclusión quedó en el expediente de Lucía.'), findsOneWidget);
    });
  });

  group('Sala de Meet', () {
    Future<void> room(WidgetTester tester, VideoRoom r) async {
      when(() => _repo.staffRoom(any(), any())).thenAnswer((_) async => Success(r));
      await _pump(
        tester,
        SingleChildScrollView(
          child: StaffVideoRoomPanel(
            organizationId: 'org',
            appointment: _appt(),
            repository: _repo,
          ),
        ),
      );
    }

    testWidgets('sin enlace ofrece ponerlo', (tester) async {
      await room(tester, _room());
      expect(find.text('Falta el enlace de Google Meet'), findsOneWidget);
      expect(find.textContaining('Mario no podrá entrar hasta que lo pongas'), findsOneWidget);
      expect(find.text('Poner enlace'), findsOneWidget);
    });

    testWidgets('otro médico: puede ponerlo, pero sólo entra el de la cita', (tester) async {
      await room(tester, _room(participant: false));
      expect(find.textContaining('a la sala sólo entra QA Medico1'), findsOneWidget);
    });

    testWidgets('con enlace: enmascarado y entrar con motivo', (tester) async {
      await room(tester, _room(hasLink: true));
      expect(find.text('Sala lista en Google Meet'), findsOneWidget);
      expect(find.text('meet.google.com/xqs-····-fsk'), findsOneWidget);
      expect(find.textContaining('Lo puso QA Director hoy'), findsOneWidget);
      final join = find.widgetWithText(UiButton, 'Entrar a la sala');
      expect(tester.widget<UiButton>(join).reason, 'Abre 15 minutos antes de la cita');
      expect(find.text('Cambiar enlace'), findsOneWidget);
      expect(find.textContaining('No se graba'), findsOneWidget);
    });

    testWidgets('sin enlace y con la hora pasada: no se realizó', (tester) async {
      await room(tester, _room(passed: true));
      expect(find.text('La videoconsulta no se realizó'), findsOneWidget);
      expect(find.text('Poner enlace'), findsNothing);
    });

    testWidgets('la hoja valida el enlace y explica si ya es de otra cita', (tester) async {
      await room(tester, _room());
      when(() => _repo.setLink(any(), any(), any())).thenAnswer(
        (_) async =>
            const FailureResult(TelemedicineFailure('Enlace en uso', code: 'ENLACE_EN_USO')),
      );
      await _tap(tester, find.text('Poner enlace'));
      expect(find.text('Enlace de la videoconsulta'), findsOneWidget);
      expect(find.text('Crea la reunión en Google Meet'), findsOneWidget);
      final save = find.widgetWithText(UiButton, 'Guardar enlace');
      expect(tester.widget<UiButton>(save).reason, 'Pega el enlace de la reunión');
      await tester.enterText(find.byType(TextField), 'https://zoom.us/j/88123456');
      await tester.pumpAndSettle();
      expect(find.textContaining('Ese enlace no es de Google Meet'), findsOneWidget);
      expect(tester.widget<UiButton>(save).reason, 'Tiene que ser de Google Meet');
      await tester.enterText(find.byType(TextField), 'meet.google.com/abc-defg-hij');
      await tester.pumpAndSettle();
      await _tap(tester, save);
      expect(find.textContaining('Ese enlace ya es de otra cita'), findsOneWidget);
    });

    testWidgets('al guardar, la sala queda lista', (tester) async {
      await room(tester, _room());
      when(
        () => _repo.setLink(any(), any(), any()),
      ).thenAnswer((_) async => Success(_room(hasLink: true)));
      await _tap(tester, find.text('Poner enlace'));
      await tester.enterText(find.byType(TextField), 'meet.google.com/xqs-jmmp-fsk');
      await tester.pumpAndSettle();
      await _tap(tester, find.widgetWithText(UiButton, 'Guardar enlace'));
      verify(() => _repo.setLink('org', 'c1', 'meet.google.com/xqs-jmmp-fsk')).called(1);
      expect(find.text('Sala lista en Google Meet'), findsOneWidget);
      expect(find.textContaining('Listo: Mario podrá entrar desde las'), findsOneWidget);
    });
  });
}

class _Inbox extends StatelessWidget {
  const _Inbox();

  @override
  Widget build(BuildContext context) => ReferralsInboxPage(repository: _repo);
}

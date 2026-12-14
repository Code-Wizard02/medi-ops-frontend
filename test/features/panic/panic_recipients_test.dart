import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/core/domain/entities/paginated_list.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/memberships/domain/entities/membership.dart';
import 'package:medi_ops_frontend/features/memberships/domain/repositories/memberships_repository.dart';
import 'package:medi_ops_frontend/features/panic/domain/panic_models.dart';
import 'package:medi_ops_frontend/features/panic/infrastructure/panic_repository.dart';
import 'package:medi_ops_frontend/features/panic/presentation/pages/panic_recipients_page.dart';
import 'package:mocktail/mocktail.dart';

import '../../ui/design_system/helpers.dart';

class _Panic extends Mock implements PanicRepository {}

class _Members extends Mock implements MembershipsRepository {}

late _Panic _panic;
late _Members _members;

Membership _m(String id, String name, String op, {String gov = 'MEMBER'}) => Membership(
  userId: id,
  organizationId: 'org',
  email: '$id@example.com',
  fullName: name,
  governanceRole: gov,
  operationalRole: op,
  status: 'ACTIVE',
  joinedAt: DateTime(2026, 11, 20),
);

List<Membership> _team(int extra) => [
  _m('dir', 'QA Director', 'DOCTOR', gov: 'ADMIN'),
  _m('own', 'QA Duena', 'NONE', gov: 'OWNER'),
  _m('enf', 'QA Enfer', 'NURSE'),
  for (var i = 0; i < extra; i++) _m('p$i', 'Persona ${String.fromCharCode(65 + i)}', 'DOCTOR'),
];

void _stub({List<Membership>? team, List<(String, String)>? chosen, List<String>? emails}) {
  when(
    () => _members.getMembers(
      organizationId: any(named: 'organizationId'),
      status: any(named: 'status'),
      limit: any(named: 'limit'),
      nextToken: any(named: 'nextToken'),
    ),
  ).thenAnswer((_) async => Success(PaginatedList(items: team ?? _team(0))));
  when(() => _panic.recipients(any())).thenAnswer(
    (_) async => Success(
      PanicRecipientsConfig(
        members: chosen ?? const [('dir', 'QA Director'), ('own', 'QA Duena')],
        emails: emails ?? const ['urgencias@example.com'],
      ),
    ),
  );
}

Future<void> _pump(WidgetTester tester) async {
  await pumpUi(
    tester,
    const PanicRecipientsPage(organizationId: 'org'),
    center: false,
    size: const Size(412, 2200),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    _panic = _Panic();
    _members = _Members();
    serviceLocator
      ..registerSingleton<PanicRepository>(_panic)
      ..registerSingleton<MembershipsRepository>(_members);
  });

  tearDown(() => serviceLocator.reset());

  testWidgets('del equipo y otros correos, con su contador', (tester) async {
    _stub();
    await _pump(tester);
    expect(find.text('Del equipo'), findsOneWidget);
    expect(find.text('2 de 10'), findsOneWidget);
    expect(find.text('Otros correos'), findsOneWidget);
    expect(find.text('1 de 5'), findsOneWidget);
    expect(find.text('Medicina · Administración'), findsOneWidget);
    expect(find.text('urgencias@example.com'), findsOneWidget);
    expect(find.text('Sin cambios'), findsOneWidget);
  });

  testWidgets('marcar y agregar un correo; guarda la lista completa', (tester) async {
    _stub();
    when(
      () => _panic.setRecipients(
        any(),
        memberUserIds: any(named: 'memberUserIds'),
        emails: any(named: 'emails'),
      ),
    ).thenAnswer(
      (_) async => const Success(
        PanicRecipientsConfig(
          members: [('dir', 'QA Director'), ('own', 'QA Duena'), ('enf', 'QA Enfer')],
          emails: ['urgencias@example.com', 'guardia@clinica.mx'],
        ),
      ),
    );
    await _pump(tester);
    await _tap(tester, find.bySemanticsLabel(RegExp('^QA Enfer')));
    expect(find.text('3 de 10'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'guardia@clinica');
    await _tap(tester, find.text('Agregar'));
    expect(
      find.text('Revisa el correo: le falta el dominio completo (por ejemplo, .com).'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), 'URGENCIAS@example.com');
    await _tap(tester, find.text('Agregar'));
    expect(find.text('Ese correo ya está en la lista.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'guardia@clinica.mx');
    await _tap(tester, find.text('Agregar'));
    expect(find.text('2 de 5'), findsOneWidget);

    await _tap(tester, find.text('Guardar'));
    final call = verify(
      () => _panic.setRecipients(
        'org',
        memberUserIds: captureAny(named: 'memberUserIds'),
        emails: captureAny(named: 'emails'),
      ),
    )..called(1);
    expect((call.captured[0] as List).toSet(), {'dir', 'own', 'enf'});
    expect(call.captured[1], ['urgencias@example.com', 'guardia@clinica.mx']);
    expect(find.text('Guardaste quién recibe los avisos'), findsOneWidget);
    expect(find.text('Sin cambios'), findsOneWidget);
  });

  testWidgets('con 10 elegidos el resto no se puede marcar y se explica', (tester) async {
    final team = _team(9);
    _stub(team: team, chosen: [for (final m in team.take(10)) (m.userId, m.fullName)]);
    await _pump(tester);
    expect(find.text('10 de 10'), findsOneWidget);
    expect(
      find.text('Llegaste al máximo de 10. Quita a alguien para elegir a otra persona.'),
      findsOneWidget,
    );
    final last = team.last;
    await _tap(tester, find.bySemanticsLabel(RegExp('^${last.fullName}')));
    expect(find.text('10 de 10'), findsOneWidget);
  });

  testWidgets('quien ya no está en el equipo se puede quitar', (tester) async {
    _stub(chosen: const [('dir', 'QA Director'), ('baja', 'Ex Integrante')]);
    await _pump(tester);
    expect(find.text('Ex Integrante'), findsOneWidget);
    expect(find.text('Ya no está activa en el equipo'), findsOneWidget);
    await _tap(tester, find.bySemanticsLabel(RegExp('^Ex Integrante')));
    expect(find.text('1 de 10'), findsOneWidget);
  });

  testWidgets('quitar un correo', (tester) async {
    _stub();
    await _pump(tester);
    await _tap(tester, find.bySemanticsLabel('Quitar urgencias@example.com'));
    expect(find.text('urgencias@example.com'), findsNothing);
    expect(find.text('0 de 5'), findsOneWidget);
  });
}

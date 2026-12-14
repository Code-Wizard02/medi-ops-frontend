import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/core/domain/entities/paginated_list.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/memberships/domain/entities/membership.dart';
import 'package:medi_ops_frontend/features/memberships/domain/errors/memberships_failure.dart';
import 'package:medi_ops_frontend/features/memberships/domain/repositories/memberships_repository.dart';
import 'package:medi_ops_frontend/features/memberships/presentation/components/team_labels.dart';
import 'package:medi_ops_frontend/features/memberships/presentation/components/team_sheets.dart';
import 'package:medi_ops_frontend/features/memberships/presentation/cubits/members_cubit.dart';
import 'package:medi_ops_frontend/features/memberships/presentation/cubits/members_state.dart';
import 'package:medi_ops_frontend/features/memberships/presentation/pages/members_view.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';

import '../../ui/design_system/helpers.dart';

const _phone = Size(412, 915);
const _wide = Size(1440, 900);
final _now = DateTime(2026, 12, 14, 10);

Membership _m(
  String id,
  String name,
  String op, {
  String gov = 'MEMBER',
  String status = 'ACTIVE',
  DateTime? joined,
}) => Membership(
  userId: id,
  organizationId: 'org',
  email: '$id@example.com',
  fullName: name,
  governanceRole: gov,
  operationalRole: op,
  status: status,
  joinedAt: joined ?? DateTime(2026, 11, 20),
);

final _team = [
  _m('dir', 'QA Director', 'DOCTOR', gov: 'ADMIN'),
  _m('own', 'QA Duena', 'NONE', gov: 'OWNER'),
  _m('enf', 'QA Enfer', 'NURSE'),
  _m('med', 'QA Medico1', 'DOCTOR'),
  _m('rec', 'Elena Demo', 'RECEPTIONIST'),
  _m('new', 'Elena Nueva', 'NURSE', joined: DateTime(2026, 12, 13)),
  _m('sus', 'Elena Suspendida', 'NURSE', status: 'SUSPENDED'),
];

class _Repo implements MembershipsRepository {
  _Repo(this.pages);

  final List<PaginatedList<Membership>> pages;
  bool fail = false;
  final calls = <String?>[];
  final roleCalls = <Map<String, String?>>[];

  @override
  Future<AppResult<PaginatedList<Membership>>> getMembers({
    required String organizationId,
    String? status,
    String? governanceRole,
    String? operationalRole,
    int limit = 20,
    String? nextToken,
  }) async {
    calls.add(nextToken);
    if (fail) return const FailureResult(MembershipsFailure('sin red'));
    return Success(pages[nextToken == null ? 0 : int.parse(nextToken)]);
  }

  @override
  Future<AppResult<void>> updateMemberRoles({
    required String organizationId,
    required String userId,
    String? governanceRole,
    String? operationalRole,
    String? reason,
  }) async {
    roleCalls.add({'user': userId, 'gov': governanceRole, 'op': operationalRole, 'reason': reason});
    return const Success(null);
  }

  @override
  Future<AppResult<void>> updateMemberStatus({
    required String organizationId,
    required String userId,
    required String status,
    String? reason,
  }) async => const FailureResult(MembershipsFailure('No autorizado'));
}

/// Abre [sheet] desde un botón y guarda lo que devuelve.
Future<List<Object?>> _openSheet(WidgetTester tester, Widget sheet, {Size size = _phone}) async {
  final results = <Object?>[];
  await pumpUi(
    tester,
    Builder(
      builder: (context) => TextButton(
        onPressed: () async => results.add(
          await showUiSheet<Object>(
            context: context,
            isScrollControlled: true,
            desktopPlacement: UiSheetPlacement.side,
            builder: (_) => sheet,
          ),
        ),
        child: const Text('abrir'),
      ),
    ),
    size: size,
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return results;
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  test('etiquetas del equipo', () {
    expect(memberSummary(_team[0]), 'Medicina · Administración');
    expect(memberSummary(_team[1]), 'Sólo administra · Titular');
    expect(memberSummary(_team[2]), 'Enfermería');
    expect(isNewMember(_team[5], _now), isTrue);
    expect(isNewMember(_team[2], _now), isFalse);
    expect(
      invitationLink('abc', webOrigin: 'https://app.mediops.mx/'),
      'https://app.mediops.mx/#/invitaciones/abc',
    );
    expect(inviteEmailError(''), 'Escribe su correo.');
    expect(inviteEmailError('ana'), 'Escribe un correo válido, como nombre@correo.com.');
    expect(inviteEmailError('ana@example'), contains('dominio completo'));
    expect(inviteEmailError(' ana@example.com '), isNull);
    expect(inviteDueDate(DateTime(2026, 12, 21)), 'el lunes 21 de diciembre');
    expect(teamDate(DateTime(2026, 11, 20)), '20 nov 2026');
  });

  group('MembersCubit', () {
    test('junta todas las páginas, ordena y separa las suspendidas', () async {
      final repo = _Repo([
        PaginatedList(items: _team.sublist(0, 4), nextToken: '1'),
        PaginatedList(items: _team.sublist(4)),
      ]);
      final cubit = MembersCubit(repo);
      await cubit.load('org');
      final state = cubit.state as MembersLoaded;
      expect(repo.calls, [null, '1']);
      expect(state.members.first.fullName, 'Elena Demo');
      expect(state.active.length, 6);
      expect(state.suspended.single.fullName, 'Elena Suspendida');
      await cubit.close();
    });

    test('un cambio recarga sin volver a «cargando» y conserva la lista si falla', () async {
      final repo = _Repo([PaginatedList(items: _team)]);
      final cubit = MembersCubit(repo);
      await cubit.load('org');
      final seen = <MembersState>[];
      final sub = cubit.stream.listen(seen.add);
      expect(
        await cubit.updateMemberRoles(
          organizationId: 'org',
          userId: 'enf',
          operationalRole: 'RECEPTIONIST',
        ),
        isNull,
      );
      repo.fail = true;
      await cubit.load('org', silent: true);
      await Future<void>.delayed(Duration.zero);
      expect(seen.whereType<MembersLoading>(), isEmpty);
      expect(cubit.state, isA<MembersLoaded>());
      expect(
        await cubit.updateMemberStatus(organizationId: 'org', userId: 'enf', status: 'SUSPENDED'),
        'No autorizado',
      );
      await sub.cancel();
      await cubit.close();
    });
  });

  group('lista', () {
    for (final size in [_phone, _wide]) {
      testWidgets('en ${size.width.toInt()} px: áreas, Tú, Nueva y suspendidas', (tester) async {
        final opened = <String>[];
        await pumpUi(
          tester,
          SingleChildScrollView(
            child: TeamPeopleView(
              members: _team,
              selfId: 'own',
              now: _now,
              onInvite: () {},
              onOpen: (m) => opened.add(m.userId),
            ),
          ),
          size: size,
          center: false,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Medicina · Administración'), findsOneWidget);
        expect(find.text('Tú'), findsOneWidget);
        expect(find.text('Nueva'), findsOneWidget);
        expect(find.text('Suspendidas · 1'), findsOneWidget);
        expect(find.text('Suspendida'), findsOneWidget);
        expect(find.text('own@example.com'), findsOneWidget);
        expect(find.text('Quién puede qué'), size == _wide ? findsOneWidget : findsNothing);
        await tester.tap(find.text('QA Enfer'));
        expect(opened, ['enf']);
      });
    }

    testWidgets('los chips filtran por área', (tester) async {
      await pumpUi(
        tester,
        SingleChildScrollView(
          child: TeamPeopleView(
            members: _team,
            selfId: 'own',
            now: _now,
            onInvite: () {},
            onOpen: (_) {},
          ),
        ),
        size: _phone,
        center: false,
      );
      expect(find.bySemanticsLabel('Todas, 6'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Enfermería, 2'));
      await tester.pumpAndSettle();
      expect(find.text('QA Medico1'), findsNothing);
      expect(find.text('QA Enfer'), findsOneWidget);
      // Las suspendidas siguen aparte.
      expect(find.text('Elena Suspendida'), findsOneWidget);
    });

    testWidgets('sólo con la titular explica cómo invitar', (tester) async {
      var invited = 0;
      await pumpUi(
        tester,
        SingleChildScrollView(
          child: TeamPeopleView(
            members: [_team[1]],
            selfId: 'own',
            now: _now,
            onInvite: () => invited++,
            onOpen: (_) {},
          ),
        ),
        size: _phone,
        center: false,
      );
      expect(find.text('Aún no invitas a nadie'), findsOneWidget);
      expect(find.text('Todas'), findsNothing);
      await _tap(tester, 'Invitar a alguien');
      expect(invited, 1);
    });
  });

  group('invitar', () {
    testWidgets('valida, pide permisos de administración a quien sólo administra y confirma', (
      tester,
    ) async {
      final sent = <Map<String, Object>>[];
      await _openSheet(
        tester,
        InviteSheet(
          now: _now,
          webOrigin: 'https://app.mediops.mx',
          send:
              ({
                required String email,
                required String governanceRole,
                required String operationalRole,
                required int expiresInDays,
              }) async {
                sent.add({
                  'email': email,
                  'gov': governanceRole,
                  'op': operationalRole,
                  'days': expiresInDays,
                });
                return const Success('tok123');
              },
        ),
      );
      expect(find.text('Invitar al equipo'), findsOneWidget);
      expect(
        tester.widget<UiButton>(find.widgetWithText(UiButton, 'Enviar invitación')).onPressed,
        isNull,
      );
      await _tap(tester, 'Sólo administra');
      expect(find.text(teamPermissions['ADMIN']!.detail), findsOneWidget);
      await _tap(tester, 'Enfermería');
      await _tap(tester, 'Enviar invitación');
      expect(find.text('Escribe su correo.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'ana@example');
      await _tap(tester, 'Enviar invitación');
      expect(find.textContaining('dominio completo'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'ana@example.com');
      await _tap(tester, '7 días');
      await _tap(tester, '14 días');
      await _tap(tester, 'Enviar invitación');

      expect(sent, [
        {'email': 'ana@example.com', 'gov': 'MEMBER', 'op': 'NURSE', 'days': 14},
      ]);
      expect(find.text('Invitación enviada'), findsOneWidget);
      expect(find.text('ana@example.com'), findsOneWidget);
      expect(find.text('app.mediops.mx/#/invitaciones/tok123'), findsOneWidget);
      expect(find.textContaining('Vence el lunes 28 de diciembre'), findsOneWidget);
      await _tap(tester, 'Otra invitación');
      expect(find.text('Invitar al equipo'), findsOneWidget);
    });

    testWidgets('un error del servidor se dice en la hoja', (tester) async {
      await _openSheet(
        tester,
        InviteSheet(
          send:
              ({
                required String email,
                required String governanceRole,
                required String operationalRole,
                required int expiresInDays,
              }) async => const FailureResult(MembershipsFailure('No autorizado')),
        ),
        size: _wide,
      );
      await tester.enterText(find.byType(TextField).first, 'ana@example.com');
      await _tap(tester, 'Recepción');
      await _tap(tester, 'Enviar invitación');
      expect(find.text('No se envió la invitación'), findsOneWidget);
      expect(find.text('No autorizado'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('gestionar', () {
    testWidgets('guarda sólo lo que cambió, con motivo', (tester) async {
      final calls = <Map<String, String?>>[];
      final results = await _openSheet(
        tester,
        MemberSheet(
          member: _team[4],
          actorIsOwner: true,
          saveRoles: ({governanceRole, operationalRole, reason}) async {
            calls.add({'gov': governanceRole, 'op': operationalRole, 'reason': reason});
            return null;
          },
          saveStatus: (_, _) async => null,
        ),
      );
      expect(find.text('rec@example.com · en el equipo desde el 20 nov 2026'), findsOneWidget);
      expect(
        tester.widget<UiButton>(find.widgetWithText(UiButton, 'Guardar cambios')).onPressed,
        isNull,
      );
      expect(find.text('Titular'), findsOneWidget);
      await _tap(tester, 'Enfermería');
      await tester.enterText(find.byType(TextField).last, 'Terminó su capacitación');
      await _tap(tester, 'Guardar cambios');
      expect(calls, [
        {'gov': null, 'op': 'NURSE', 'reason': 'Terminó su capacitación'},
      ]);
      expect(results, [MemberChange.saved]);
    });

    testWidgets('suspender pide confirmación y un error se queda en la hoja', (tester) async {
      final statuses = <String>[];
      await _openSheet(
        tester,
        MemberSheet(
          member: _team[2],
          saveRoles: ({governanceRole, operationalRole, reason}) async => null,
          saveStatus: (status, reason) async {
            statuses.add('$status:$reason');
            return 'No autorizado';
          },
        ),
      );
      expect(find.text('Titular'), findsNothing, reason: 'sólo una titular nombra titulares');
      await _tap(tester, 'Suspender a QA');
      expect(find.text('¿Suspender a QA Enfer?'), findsOneWidget);
      await _tap(tester, 'Mantener acceso');
      expect(statuses, isEmpty);
      await _tap(tester, 'Suspender a QA');
      await tester.enterText(find.byType(TextField).last, 'Baja temporal');
      await _tap(tester, 'Suspender acceso');
      expect(statuses, ['SUSPENDED:Baja temporal']);
      expect(find.text('No se guardó'), findsOneWidget);
    });

    testWidgets('suspendida: reactivar', (tester) async {
      final results = await _openSheet(
        tester,
        MemberSheet(
          member: _team[6],
          saveRoles: ({governanceRole, operationalRole, reason}) async => null,
          saveStatus: (status, reason) async => null,
        ),
      );
      expect(find.text('Acceso suspendido'), findsOneWidget);
      expect(find.textContaining('Suspender a'), findsNothing);
      await _tap(tester, 'Reactivar acceso');
      expect(results, [MemberChange.reactivated]);
    });

    testWidgets('la única titular no puede bajar sus permisos ni suspenderse', (tester) async {
      await _openSheet(
        tester,
        MemberSheet(
          member: _team[1],
          isSelf: true,
          actorIsOwner: true,
          soleOwner: true,
          saveRoles: ({governanceRole, operationalRole, reason}) async => null,
          saveStatus: (status, reason) async => null,
        ),
      );
      expect(find.textContaining('Eres la única titular'), findsOneWidget);
      expect(find.textContaining('Suspender a'), findsNothing);
      await _tap(tester, 'Integrante');
      expect(
        tester.widget<UiButton>(find.widgetWithText(UiButton, 'Guardar cambios')).onPressed,
        isNull,
      );
    });

    testWidgets('administración no puede cambiar a una titular', (tester) async {
      await _openSheet(
        tester,
        MemberSheet(
          member: _team[1],
          saveRoles: ({governanceRole, operationalRole, reason}) async => null,
          saveStatus: (status, reason) async => null,
        ),
        size: _wide,
      );
      expect(find.text('Sólo otra persona titular puede cambiar a una titular.'), findsOneWidget);
      await _tap(tester, 'Medicina');
      expect(
        tester.widget<UiButton>(find.widgetWithText(UiButton, 'Guardar cambios')).onPressed,
        isNull,
      );
      expect(find.textContaining('Suspender a'), findsNothing);
    });
  });
}

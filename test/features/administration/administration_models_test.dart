import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/features/administration/domain/administration_models.dart';
import 'package:medi_ops_frontend/features/administration/presentation/pages/audit_page.dart';

import '../../ui/design_system/helpers.dart';

void main() {
  group('Dashboard (HU-049)', () {
    test('parses totals, series and doctors', () {
      final d = Dashboard.fromJson({
        'granularity': 'DAY',
        'from': '2026-11-01',
        'to': '2026-11-02',
        'timezone': 'America/Mexico_City',
        'appointmentsByStatus': {'CONFIRMED': 3, 'CANCELLED': 1},
        'newPatients': 2,
        'series': [
          {
            'period': '2026-11-01',
            'appointmentsByStatus': {'CONFIRMED': 2},
            'newPatients': 1,
          },
        ],
        'doctors': [
          {
            'doctorUserId': 'u-doc',
            'name': '',
            'bookedMinutes': 90,
            'appointments': 3,
            'availableMinutes': 300,
            'occupancy': 0.3,
          },
        ],
      });
      expect(d.appointments, 4);
      expect(d.count('NO_SHOW'), 0);
      expect(d.series.single.appointments, 2);
      expect(d.doctors.single.label, 'Médico u-doc');
      expect(d.doctors.single.occupancy, 0.3);
      expect(d.confirmedPayments, isNull);
    });

    test('parses confirmedPayments KPI as integer or object (Épica 11)', () {
      final asInt = Dashboard.fromJson({
        'granularity': 'DAY',
        'from': '2026-11-01',
        'to': '2026-11-02',
        'timezone': 'America/Mexico_City',
        'appointmentsByStatus': {'CONFIRMED': 2},
        'newPatients': 1,
        'confirmedPayments': 4,
        'confirmedPaymentsAmountMinor': 200000,
        'series': const [],
        'doctors': const [],
      });
      expect(asInt.confirmedPayments, 4);
      expect(asInt.confirmedPaymentsAmountMinor, 200000);

      final asObj = Dashboard.fromJson({
        'granularity': 'DAY',
        'from': '2026-11-01',
        'to': '2026-11-02',
        'timezone': 'America/Mexico_City',
        'appointmentsByStatus': {'CONFIRMED': 2},
        'newPatients': 1,
        'confirmedPayments': {'count': 3, 'amountMinor': 150000},
        'series': const [],
        'doctors': const [],
      });
      expect(asObj.confirmedPayments, 3);
      expect(asObj.confirmedPaymentsAmountMinor, 150000);
    });

    test('formats minutes and periods', () {
      expect(formatMinutes(45), '45 min');
      expect(formatMinutes(120), '2 h');
      expect(formatMinutes(200), '3 h 20 min');
      expect(isoDay(DateTime(2026, 3, 7)), '2026-03-07');
      expect(isoMonth(DateTime(2026, 3, 7)), '2026-03');
    });
  });

  group('Auditoría (HU-051, HU-052)', () {
    test('filters only send what is set', () {
      expect(const AuditFilters().toQuery(), isEmpty);
      expect(
        const AuditFilters(
          action: 'AuditExported',
          result: 'DENEGADO',
        ).toQuery(),
        {'action': 'AuditExported', 'result': 'DENEGADO'},
      );
    });

    test('record and export parse', () {
      final r = AuditRecord.fromJson({
        'eventId': 'e1',
        'occurredAt': '2026-11-18T10:00:00.000Z',
        'action': 'ClinicalRecordAccessDenied',
        'result': 'DENEGADO',
        'actorId': 'u-doc',
        'actorName': '',
        'resource': 'pat-1',
        'details': {'motivo': 'SIN_ACCESO_VIGENTE'},
      });
      expect(r.denied, isTrue);
      expect(r.actorLabel, 'u-doc');
      expect(auditActionLabel(r.action), 'Acceso a expediente denegado');
      expect(auditActionLabel('AlgoNuevo'), 'AlgoNuevo');
      final e = AuditExport.fromJson({
        'filename': 'a.csv',
        'content': 'x',
        'rows': 1,
      });
      expect((e.rows, e.nextToken, e.contentType), (1, null, 'text/csv'));
    });

    testWidgets('a record shows result, actor and reference, never a body', (
      tester,
    ) async {
      String? opened;
      final record = AuditRecord.fromJson({
        'eventId': 'e1',
        'occurredAt': '2026-11-18T10:00:00.000Z',
        'action': 'ClinicalRecordViewed',
        'result': 'PERMITIDO',
        'actorId': 'u-doc',
        'actorName': 'Dra. Ruiz',
        'resource': 'pat-1',
        'ipAddress': '10.0.0.1',
        'correlationId': 'req-1',
      });
      await pumpUi(
        tester,
        AuditRecordTile(record: record, onActor: (id, _) => opened = id),
      );
      expect(find.text('Consulta de expediente'), findsOneWidget);
      expect(find.text('Permitido'), findsOneWidget);
      expect(find.textContaining('Recurso pat-1'), findsOneWidget);
      await tester.tap(find.text('Dra. Ruiz'));
      expect(opened, 'u-doc');
    });
  });
}

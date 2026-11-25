import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/features/panic/domain/panic_models.dart';

void main() {
  test('a retry inside the window is reported as a duplicate (HU-041)', () {
    final outcome = RaiseOutcome.fromJson({
      'alert': {
        'alertId': 'pn20261118103015abcdefabcd',
        'patientId': 'pat_1',
        'patientName': 'Ana López',
        'organizationId': 'org-a',
        'organizationName': 'Clínica Prueba',
        'status': 'OPEN',
        'createdAt': '2026-11-18T10:30:15Z',
        'requester': 'PATIENT',
        'retries': 2,
        'recipientsSummary': {'GUARDIAN': 1, 'MEMBER': 1, 'EMAIL': 0},
      },
      'created': false,
      'duplicate': true,
      'windowMinutes': 10,
      'disclaimer': panicDisclaimer,
    });
    expect(outcome.duplicate, isTrue);
    expect(outcome.alert.retries, 2);
    expect(outcome.alert.pendingNotices, 2);
    expect(outcome.alert.isOpen, isTrue);
    expect(outcome.alert.recipients, isEmpty);
  });

  test('the staff view carries recipients and closing data (HU-042)', () {
    final alert = PanicAlert.fromJson({
      'alertId': 'pn20261118103015abcdefabcd',
      'status': 'CLOSED',
      'requester': 'GUARDIAN',
      'requestedByName': 'Luis López',
      'outcome': 'REFERRED_TO_EMERGENCY',
      'closeNote': 'Se le indicó acudir a urgencias',
      'closedAt': '2026-11-18T10:40:00Z',
      'recipients': [
        {'kind': 'GUARDIAN', 'name': 'Luis López', 'delivery': 'PENDING'},
        {'kind': 'EMAIL', 'email': 'urgencias@example.com', 'delivery': 'PENDING'},
      ],
    });
    expect(alert.isClosed, isTrue);
    expect(alert.byGuardian, isTrue);
    expect(alert.recipients.map((r) => r.label), [
      'Tutor · Luis López',
      'Correo · urgencias@example.com',
    ]);
    expect(panicOutcomeLabels[alert.outcome], 'Se canalizó a servicios de emergencia');
  });

  test('the subject view lists the organizations that can receive the alert', () {
    final subject = SubjectPanic.fromJson({
      'patientId': 'pat_1',
      'patientName': 'Ana López',
      'canRaise': true,
      'organizations': [
        {'organizationId': 'org-a', 'organizationName': 'Clínica Prueba'},
      ],
      'alerts': [],
    });
    expect(subject.organizations, [('org-a', 'Clínica Prueba')]);
    expect(subject.windowMinutes, 10);
    expect(subject.disclaimer, contains('911'));
  });

  test('recipients expose real Epic 9 delivery statuses and optional channel', () {
    final alert = PanicAlert.fromJson({
      'alertId': 'pn20261124100000abcdefabcd',
      'status': 'OPEN',
      'requester': 'PATIENT',
      'recipients': [
        {'kind': 'GUARDIAN', 'name': 'Luis López', 'delivery': 'DELIVERED', 'channel': 'WHATSAPP'},
        {'kind': 'MEMBER', 'name': 'Dra. Ruiz', 'delivery': 'SENT', 'channel': 'EMAIL'},
        {'kind': 'EMAIL', 'email': 'guardia@example.com', 'delivery': 'FAILED'},
      ],
    });
    expect(alert.recipients.map((r) => r.deliveryLabel), ['Entregado', 'Enviado', 'Fallido']);
    expect(alert.recipients.first.channel, 'WHATSAPP');
  });
}

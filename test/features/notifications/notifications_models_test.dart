import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/features/notifications/domain/notifications_models.dart';
import 'package:medi_ops_frontend/features/notifications/infrastructure/notifications_repository.dart';
import 'package:medi_ops_frontend/shared/widgets/status_badge.dart';

void main() {
  group('NotificationPreferences (HU-043, HU-044, AP-104)', () {
    test('parsea preferencias con consentimiento de WhatsApp y horas válidas', () {
      final env = NotificationPreferencesEnvelope.fromJson({
        'patientId': 'pat_123',
        'preferences': {
          'emailEnabled': true,
          'whatsappEnabled': true,
          'whatsappConsentAt': '2026-11-20T14:30:00Z',
          'whatsappConsentVersion': '2026-11',
          'reminderLeadHours': 12,
          'updatedAt': '2026-11-20T14:35:00Z',
        },
      });

      expect(env.patientId, 'pat_123');
      expect(env.preferences.emailEnabled, isTrue);
      expect(env.preferences.whatsappEnabled, isTrue);
      expect(env.preferences.hasWhatsappConsent, isTrue);
      expect(env.preferences.whatsappConsentVersion, '2026-11');
      expect(
        env.preferences.whatsappConsentAt,
        DateTime.utc(2026, 11, 20, 14, 30).toLocal(),
      );
      expect(env.preferences.reminderLeadHours, 12);
      expect(
        env.preferences.updatedAt,
        DateTime.utc(2026, 11, 20, 14, 35).toLocal(),
      );
    });

    test('aplica valores por defecto y acota reminderLeadHours a 1..72', () {
      final defaults = NotificationPreferences.fromJson(const {});
      expect(defaults.emailEnabled, isTrue);
      expect(defaults.whatsappEnabled, isFalse);
      expect(defaults.hasWhatsappConsent, isFalse);
      expect(defaults.reminderLeadHours, defaultReminderLeadHours);

      final tooLow = NotificationPreferences.fromJson({'reminderLeadHours': 0});
      final tooHigh = NotificationPreferences.fromJson({'reminderLeadHours': 120});
      expect(tooLow.reminderLeadHours, minReminderLeadHours);
      expect(tooHigh.reminderLeadHours, maxReminderLeadHours);
    });

    test('construye las rutas exactas según el ámbito de preferencias', () {
      expect(
        const NotificationPreferencesTarget.user().path,
        '/users/me/notification-preferences',
      );
      expect(
        const NotificationPreferencesTarget.patient().path,
        '/users/me/patient/notification-preferences',
      );
      expect(
        const NotificationPreferencesTarget.represented('pat_9').path,
        '/users/me/represented/pat_9/notification-preferences',
      );
    });
  });

  group('NotificationLogPage y ScheduledRemindersPage (AP-102, AP-98, AP-103)', () {
    test('parsea bitácora minimizada de envíos y paginación', () {
      final page = NotificationLogPage.fromJson({
        'notifications': [
          {
            'idempotencyKey': 'appt|apt_1|reminder|WHATSAPP',
            'channel': 'WHATSAPP',
            'template': 'APPOINTMENT_REMINDER',
            'status': 'DELIVERED',
            'appointmentId': 'apt_1',
            'providerMessageId': 'wamid.123',
            'attempts': 1,
            'createdAt': '2026-11-24T12:00:00Z',
            'finalizedAt': '2026-11-24T12:00:05Z',
          },
          {
            'idempotencyKey': 'panic|pn_1|rec_2|EMAIL',
            'channel': 'EMAIL',
            'template': 'PANIC_ALERT_RAISED',
            'status': 'FAILED',
            'attempts': 3,
            'error': 'SMTP_TIMEOUT',
            'createdAt': '2026-11-24T12:10:00Z',
          },
        ],
        'nextToken': 'tok_next_1',
      });

      expect(page.nextToken, 'tok_next_1');
      expect(page.notifications, hasLength(2));

      final first = page.notifications[0];
      expect(first.isWhatsapp, isTrue);
      expect(first.isFailed, isFalse);
      expect(first.templateLabel, 'Recordatorio de cita');
      expect(first.channelLabel, 'WhatsApp');
      expect(notificationStatusInfo(first.status), ('Entregado', StatusType.success));
      expect(first.appointmentId, 'apt_1');
      expect(first.providerMessageId, 'wamid.123');

      final second = page.notifications[1];
      expect(second.isWhatsapp, isFalse);
      expect(second.isFailed, isTrue);
      expect(second.attempts, 3);
      expect(second.error, 'SMTP_TIMEOUT');
      expect(notificationStatusInfo(second.status), ('Fallido', StatusType.error));
    });

    test('serializa filtros de bitácora omitiendo parámetros vacíos', () {
      final filters = NotificationLogFilters(
        from: DateTime(2026, 11, 1),
        to: DateTime(2026, 11, 24),
        channel: 'WHATSAPP',
        status: 'DELIVERED',
      );
      expect(filters.toQuery(nextToken: 'abc'), {
        'from': '2026-11-01',
        'to': '2026-11-24',
        'channel': 'WHATSAPP',
        'status': 'DELIVERED',
        'limit': 25,
        'nextToken': 'abc',
      });

      final minimal = NotificationLogFilters(
        from: DateTime(2026, 11, 1),
        to: DateTime(2026, 11, 7),
      );
      expect(minimal.toQuery(), {
        'from': '2026-11-01',
        'to': '2026-11-07',
        'limit': 25,
      });
    });

    test('parsea recordatorios programados por fecha (AP-98)', () {
      final page = ScheduledRemindersPage.fromJson({
        'date': '2026-11-25',
        'reminders': [
          {
            'appointmentId': 'apt_42',
            'patientId': 'pat_7',
            'doctorUserId': 'doc_3',
            'time': '09:30',
            'status': 'CONFIRMED',
            'reminderScheduledAt': '2026-11-24T15:30:00Z',
          },
        ],
        'nextToken': null,
      });

      expect(page.date, '2026-11-25');
      expect(page.nextToken, isNull);
      expect(page.reminders, hasLength(1));
      expect(page.reminders.first.appointmentId, 'apt_42');
      expect(page.reminders.first.time, '09:30');
      expect(
        page.reminders.first.reminderScheduledAt,
        DateTime.utc(2026, 11, 24, 15, 30).toLocal(),
      );
    });

    test('parsea línea de tiempo de avisos de una cita (AP-103)', () {
      final timeline = AppointmentNotifications.fromJson({
        'appointmentId': 'apt_99',
        'notifications': [
          {
            'idempotencyKey': 'appt|apt_99|booked|EMAIL',
            'channel': 'EMAIL',
            'template': 'APPOINTMENT_BOOKED',
            'status': 'SENT',
            'attempts': 1,
            'createdAt': '2026-11-20T10:00:00Z',
          },
        ],
      });

      expect(timeline.appointmentId, 'apt_99');
      expect(timeline.notifications, hasLength(1));
      expect(timeline.notifications.first.templateLabel, 'Cita agendada');
    });

    test('identifica códigos de error de conflicto y permisos', () {
      const notVerified = NotificationsFailure(
        'WhatsApp no verificado',
        code: NotificationErrorCodes.whatsappNotVerified,
        statusCode: 409,
      );
      const consentReq = NotificationsFailure(
        'Consentimiento requerido',
        code: NotificationErrorCodes.consentRequired,
        statusCode: 409,
      );
      const denied = NotificationsFailure(
        'Sin permiso',
        code: NotificationErrorCodes.capabilityDenied,
        statusCode: 403,
      );

      expect(notVerified.isWhatsappNotVerified, isTrue);
      expect(notVerified.isConsentRequired, isFalse);
      expect(consentReq.isConsentRequired, isTrue);
      expect(denied.isCapabilityDenied, isTrue);
    });
  });
}

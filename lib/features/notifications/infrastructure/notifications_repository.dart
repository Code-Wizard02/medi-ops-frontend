import 'package:dio/dio.dart';

import '../../../core/errors/dio_exception_extension.dart';
import '../../../core/result/app_result.dart';
import '../domain/notifications_models.dart';

/// Ámbito de preferencias de notificación (AP-104).
enum NotificationPreferencesTargetKind { user, patient, represented }

class NotificationPreferencesTarget {
  const NotificationPreferencesTarget.user()
      : kind = NotificationPreferencesTargetKind.user,
        patientId = null;

  const NotificationPreferencesTarget.patient()
      : kind = NotificationPreferencesTargetKind.patient,
        patientId = null;

  const NotificationPreferencesTarget.represented(String this.patientId)
      : kind = NotificationPreferencesTargetKind.represented;

  final NotificationPreferencesTargetKind kind;
  final String? patientId;

  String get path => switch (kind) {
        NotificationPreferencesTargetKind.user => '/users/me/notification-preferences',
        NotificationPreferencesTargetKind.patient => '/users/me/patient/notification-preferences',
        NotificationPreferencesTargetKind.represented =>
          '/users/me/represented/$patientId/notification-preferences',
      };
}

/// Acceso a la API de notificaciones, recordatorios y preferencias (Épica 9, HU-043..HU-048).
///
/// Las rutas organizacionales usan la organización activa en la URL y el servidor vuelve
/// a exigir `notifications.read` (o permiso sobre la cita) en cada petición (D-07).
class NotificationsRepository {
  NotificationsRepository(this._dio);

  final Dio _dio;

  Future<AppResult<T>> _call<T>(Future<T> Function() run) async {
    try {
      return Success(await run());
    } on DioException catch (e) {
      final data = e.response?.data;
      final code = data is Map<String, dynamic> ? data['code'] as String? : null;
      return FailureResult(
        NotificationsFailure(
          e.userFriendlyMessage ?? 'No se pudo completar la operación.',
          code: code,
          statusCode: e.response?.statusCode,
        ),
      );
    } catch (_) {
      return const FailureResult(
        NotificationsFailure('Respuesta inesperada del servidor.'),
      );
    }
  }

  // ── Preferencias y consentimiento de WhatsApp (AP-104) ──

  Future<AppResult<NotificationPreferencesEnvelope>> getPreferences(
    NotificationPreferencesTarget target,
  ) =>
      _call(() async {
        final r = await _dio.get(target.path);
        return NotificationPreferencesEnvelope.fromJson(r.data as Map<String, dynamic>);
      });

  Future<AppResult<NotificationPreferencesEnvelope>> updatePreferences(
    NotificationPreferencesTarget target, {
    required bool emailEnabled,
    required bool whatsappEnabled,
    bool? whatsappConsentAccepted,
    int? reminderLeadHours,
  }) =>
      _call(() async {
        final body = <String, dynamic>{
          'emailEnabled': emailEnabled,
          'whatsappEnabled': whatsappEnabled,
          'whatsappConsentAccepted': ?whatsappConsentAccepted,
          'reminderLeadHours': ?reminderLeadHours,
        };
        final r = await _dio.put(target.path, data: body);
        return NotificationPreferencesEnvelope.fromJson(r.data as Map<String, dynamic>);
      });

  // ── Bitácora de envíos de la organización (AP-102) ──

  Future<AppResult<NotificationLogPage>> listOrgNotifications(
    String organizationId, {
    required NotificationLogFilters filters,
    String? nextToken,
  }) =>
      _call(() async {
        final r = await _dio.get(
          '/organizations/$organizationId/notifications',
          queryParameters: filters.toQuery(nextToken: nextToken),
        );
        return NotificationLogPage.fromJson(r.data as Map<String, dynamic>);
      });

  // ── Recordatorios programados por fecha (AP-98) ──

  Future<AppResult<ScheduledRemindersPage>> listOrgReminders(
    String organizationId, {
    required DateTime date,
    int limit = 25,
    String? nextToken,
  }) =>
      _call(() async {
        final r = await _dio.get(
          '/organizations/$organizationId/reminders',
          queryParameters: {
            'date': isoNotificationDay(date),
            'limit': limit,
            'nextToken': ?nextToken,
          },
        );
        return ScheduledRemindersPage.fromJson(r.data as Map<String, dynamic>);
      });

  // ── Línea de tiempo de avisos por cita (AP-103) ──

  Future<AppResult<AppointmentNotifications>> listStaffAppointmentNotifications(
    String organizationId,
    String appointmentId,
  ) =>
      _call(() async {
        final r = await _dio.get(
          '/organizations/$organizationId/appointments/$appointmentId/notifications',
        );
        return AppointmentNotifications.fromJson(r.data as Map<String, dynamic>);
      });

  Future<AppResult<AppointmentNotifications>> listSubjectAppointmentNotifications(
    String appointmentId, {
    String? patientId,
  }) =>
      _call(() async {
        final path = patientId == null
            ? '/users/me/patient/appointments/$appointmentId/notifications'
            : '/users/me/represented/$patientId/appointments/$appointmentId/notifications';
        final r = await _dio.get(path);
        return AppointmentNotifications.fromJson(r.data as Map<String, dynamic>);
      });
}

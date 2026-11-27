import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/notifications/domain/notifications_models.dart';
import 'package:medi_ops_frontend/features/notifications/infrastructure/notifications_repository.dart';
import 'package:mocktail/mocktail.dart';

class _MockDio extends Mock implements Dio {}

Response<dynamic> _ok(String path, Map<String, dynamic> data) => Response<dynamic>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: data,
    );

DioException _problem(
  String path, {
  required int status,
  required String code,
  required String detail,
}) =>
    DioException(
      requestOptions: RequestOptions(path: path),
      type: DioExceptionType.badResponse,
      response: Response<dynamic>(
        requestOptions: RequestOptions(path: path),
        statusCode: status,
        data: {
          'status': status,
          'code': code,
          'title': 'Error',
          'detail': detail,
        },
      ),
    );

void main() {
  late _MockDio dio;
  late NotificationsRepository repo;

  setUp(() {
    dio = _MockDio();
    repo = NotificationsRepository(dio);
  });

  group('NotificationsRepository — Preferencias (AP-104)', () {
    test('consulta y guarda preferencias de cuenta en /users/me/notification-preferences', () async {
      const path = '/users/me/notification-preferences';
      when(() => dio.get(path)).thenAnswer(
        (_) async => _ok(path, {
          'preferences': {
            'emailEnabled': true,
            'whatsappEnabled': false,
            'reminderLeadHours': 24,
          },
        }),
      );
      when(() => dio.put(path, data: any(named: 'data'))).thenAnswer(
        (_) async => _ok(path, {
          'preferences': {
            'emailEnabled': true,
            'whatsappEnabled': true,
            'whatsappConsentAt': '2026-11-24T19:00:00Z',
            'whatsappConsentVersion': '2026-11',
            'reminderLeadHours': 12,
          },
        }),
      );

      final getRes = await repo.getPreferences(const NotificationPreferencesTarget.user());
      expect(getRes, isA<Success<NotificationPreferencesEnvelope>>());
      expect((getRes as Success<NotificationPreferencesEnvelope>).value.preferences.whatsappEnabled, isFalse);

      final putRes = await repo.updatePreferences(
        const NotificationPreferencesTarget.user(),
        emailEnabled: true,
        whatsappEnabled: true,
        whatsappConsentAccepted: true,
        reminderLeadHours: 12,
      );
      expect(putRes, isA<Success<NotificationPreferencesEnvelope>>());
      verify(
        () => dio.put(
          path,
          data: {
            'emailEnabled': true,
            'whatsappEnabled': true,
            'whatsappConsentAccepted': true,
            'reminderLeadHours': 12,
          },
        ),
      ).called(1);
    });

    test('propaga código 409 WHATSAPP_NO_VERIFICADO y 409 CONSENTIMIENTO_REQUERIDO', () async {
      const patientPath = '/users/me/patient/notification-preferences';
      when(() => dio.put(patientPath, data: any(named: 'data'))).thenThrow(
        _problem(
          patientPath,
          status: 409,
          code: NotificationErrorCodes.whatsappNotVerified,
          detail: 'Verifica tu teléfono antes de activar WhatsApp.',
        ),
      );

      final res1 = await repo.updatePreferences(
        const NotificationPreferencesTarget.patient(),
        emailEnabled: true,
        whatsappEnabled: true,
        whatsappConsentAccepted: true,
      );
      expect(res1, isA<FailureResult<NotificationPreferencesEnvelope>>());
      final f1 = (res1 as FailureResult<NotificationPreferencesEnvelope>).failure
          as NotificationsFailure;
      expect(f1.isWhatsappNotVerified, isTrue);
      expect(f1.statusCode, 409);

      const repPath = '/users/me/represented/pat_7/notification-preferences';
      when(() => dio.put(repPath, data: any(named: 'data'))).thenThrow(
        _problem(
          repPath,
          status: 409,
          code: NotificationErrorCodes.consentRequired,
          detail: 'Se requiere consentimiento expreso.',
        ),
      );

      final res2 = await repo.updatePreferences(
        const NotificationPreferencesTarget.represented('pat_7'),
        emailEnabled: true,
        whatsappEnabled: true,
      );
      expect(res2, isA<FailureResult<NotificationPreferencesEnvelope>>());
      final f2 = (res2 as FailureResult<NotificationPreferencesEnvelope>).failure
          as NotificationsFailure;
      expect(f2.isConsentRequired, isTrue);
    });
  });

  group('NotificationsRepository — Consola org y citas (AP-98, AP-102, AP-103)', () {
    test('lista bitácora organizacional con filtros y paginación (AP-102)', () async {
      const path = '/organizations/org_1/notifications';
      when(
        () => dio.get(path, queryParameters: any(named: 'queryParameters')),
      ).thenAnswer(
        (_) async => _ok(path, {
          'notifications': [
            {
              'idempotencyKey': 'k1',
              'channel': 'WHATSAPP',
              'template': 'APPOINTMENT_CONFIRMED',
              'status': 'READ',
              'attempts': 1,
            },
          ],
          'nextToken': 'page_2',
        }),
      );

      final res = await repo.listOrgNotifications(
        'org_1',
        filters: NotificationLogFilters(
          from: DateTime(2026, 11, 1),
          to: DateTime(2026, 11, 24),
          channel: 'WHATSAPP',
          status: 'READ',
        ),
        nextToken: 'page_1',
      );
      expect(res, isA<Success<NotificationLogPage>>());
      final page = (res as Success<NotificationLogPage>).value;
      expect(page.notifications.single.status, 'READ');
      expect(page.nextToken, 'page_2');

      verify(
        () => dio.get(
          path,
          queryParameters: {
            'from': '2026-11-01',
            'to': '2026-11-24',
            'channel': 'WHATSAPP',
            'status': 'READ',
            'limit': 25,
            'nextToken': 'page_1',
          },
        ),
      ).called(1);
    });

    test('lista recordatorios programados por fecha (AP-98)', () async {
      const path = '/organizations/org_1/reminders';
      when(
        () => dio.get(path, queryParameters: any(named: 'queryParameters')),
      ).thenAnswer(
        (_) async => _ok(path, {
          'date': '2026-11-25',
          'reminders': [
            {
              'appointmentId': 'apt_1',
              'patientId': 'pat_1',
              'doctorUserId': 'doc_1',
              'time': '10:00',
              'status': 'CONFIRMED',
            },
          ],
          'nextToken': null,
        }),
      );

      final res = await repo.listOrgReminders(
        'org_1',
        date: DateTime(2026, 11, 25),
      );
      expect(res, isA<Success<ScheduledRemindersPage>>());
      verify(
        () => dio.get(
          path,
          queryParameters: {'date': '2026-11-25', 'limit': 25},
        ),
      ).called(1);
    });

    test('consulta línea de tiempo de cita en rutas de personal, paciente y representado (AP-103)',
        () async {
      for (final (path, call) in [
        (
          '/organizations/org_1/appointments/apt_1/notifications',
          () => repo.listStaffAppointmentNotifications('org_1', 'apt_1'),
        ),
        (
          '/users/me/patient/appointments/apt_1/notifications',
          () => repo.listSubjectAppointmentNotifications('apt_1'),
        ),
        (
          '/users/me/represented/pat_2/appointments/apt_1/notifications',
          () => repo.listSubjectAppointmentNotifications('apt_1', patientId: 'pat_2'),
        ),
      ]) {
        when(() => dio.get(path)).thenAnswer(
          (_) async => _ok(path, {
            'appointmentId': 'apt_1',
            'notifications': [
              {
                'idempotencyKey': 'k1',
                'channel': 'EMAIL',
                'template': 'APPOINTMENT_BOOKED',
                'status': 'DELIVERED',
                'attempts': 1,
              },
            ],
          }),
        );

        final res = await call();
        expect(res, isA<Success<AppointmentNotifications>>(), reason: path);
        verify(() => dio.get(path)).called(1);
      }
    });
  });
}

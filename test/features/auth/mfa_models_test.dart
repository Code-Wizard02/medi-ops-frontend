import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/core/errors/backend_error_code.dart';
import 'package:medi_ops_frontend/core/network/auth_interceptor.dart';
import 'package:medi_ops_frontend/features/auth/application/use_cases/refresh_session.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/mfa_models.dart';
import 'package:medi_ops_frontend/features/auth/infrastructure/datasources/secure_token_storage.dart';
import 'package:mocktail/mocktail.dart';

class _MockSecureTokenStorage extends Mock implements SecureTokenStorage {}

class _MockRefreshSession extends Mock implements RefreshSession {}

class _MockDio extends Mock implements Dio {}

class _FakeErrorHandler extends ErrorInterceptorHandler {
  DioException? passed;

  @override
  void next(DioException err) {
    passed = err;
  }
}

void main() {
  group('MFA Models (HU-002d, AP-12)', () {
    test('MfaStatus parses enabled state and requiredByOrganizations', () {
      final status = MfaStatus.fromJson({
        'mfaEnabled': false,
        'preferredMfa': 'NOMFA',
        'requiredByOrganizations': [
          {
            'organizationId': 'org-1',
            'name': 'Clínica Central',
            'mfaPolicy': 'REQUIRED_STAFF',
          },
          {
            'organizationId': 'org-2',
            'name': '',
            'mfaPolicy': 'REQUIRED_ALL',
          },
        ],
      });

      expect(status.mfaEnabled, isFalse);
      expect(status.preferredMfa, 'NOMFA');
      expect(status.isRequiredByAnyOrganization, isTrue);
      expect(status.requiredByOrganizations, hasLength(2));
      expect(status.requiredByOrganizations[0].displayName, 'Clínica Central');
      expect(status.requiredByOrganizations[1].displayName, 'org-2');
      expect(
        mfaPolicyLabel(status.requiredByOrganizations[0].mfaPolicy),
        'Obligatoria para el personal',
      );
      expect(
        mfaPolicyLabel(status.requiredByOrganizations[1].mfaPolicy),
        'Obligatoria para todos los miembros',
      );
      expect(mfaPolicyLabel(MfaPolicyValues.optional), 'Opcional');
    });

    test('TotpAssociation formats secret in 4-character blocks', () {
      final assoc = TotpAssociation.fromJson({
        'secretCode': 'JBSWY3DPEHPK3PXP',
        'otpauthUri':
            'otpauth://totp/MediOps:doc@mediops.mx?secret=JBSWY3DPEHPK3PXP&issuer=MediOps',
      });
      expect(assoc.secretCode, 'JBSWY3DPEHPK3PXP');
      expect(assoc.formattedSecret, 'JBSW Y3DP EHPK 3PXP');
      expect(assoc.otpauthUri, startsWith('otpauth://totp/'));
    });

    test('MfaChallenge and OrganizationMfaPolicyResult parse contract fields',
        () {
      final challenge = MfaChallenge.fromJson(
        {
          'mfaRequired': true,
          'challengeName': 'SOFTWARE_TOKEN_MFA',
          'challengeSession': 'sess-abc-123',
        },
        email: 'doc@mediops.mx',
      );
      expect(challenge.email, 'doc@mediops.mx');
      expect(challenge.challengeName, 'SOFTWARE_TOKEN_MFA');
      expect(challenge.challengeSession, 'sess-abc-123');

      final policy = OrganizationMfaPolicyResult.fromJson({
        'organizationId': 'org-1',
        'mfaPolicy': 'REQUIRED_STAFF',
      });
      expect(policy.organizationId, 'org-1');
      expect(policy.mfaPolicy, MfaPolicyValues.requiredStaff);
    });

    test('isValidTotpCode validates strictly 6 ASCII digits', () {
      expect(isValidTotpCode('123456'), isTrue);
      expect(isValidTotpCode(' 009988 '), isTrue);
      expect(isValidTotpCode('12345'), isFalse);
      expect(isValidTotpCode('1234567'), isFalse);
      expect(isValidTotpCode('12a456'), isFalse);
      expect(isValidTotpCode(''), isFalse);
    });
  });

  group('AuthInterceptor 403 MFA_REQUERIDO (HU-002d)', () {
    test('notifies mfaRequiredController without clearing session or logging out',
        () async {
      final storage = _MockSecureTokenStorage();
      final refresh = _MockRefreshSession();
      final publicDio = _MockDio();

      final logoutCtrl = StreamController<void>.broadcast();
      final privacyCtrl = StreamController<void>.broadcast();
      final onboardingCtrl = StreamController<void>.broadcast();
      final mfaCtrl = StreamController<void>.broadcast();

      var mfaEvents = 0;
      var logoutEvents = 0;
      final sub1 = mfaCtrl.stream.listen((_) => mfaEvents++);
      final sub2 = logoutCtrl.stream.listen((_) => logoutEvents++);

      final interceptor = AuthInterceptor(
        storage: storage,
        refreshSessionUseCase: refresh,
        publicDio: publicDio,
        logoutController: logoutCtrl,
        privacyPendingController: privacyCtrl,
        onboardingPendingController: onboardingCtrl,
        mfaRequiredController: mfaCtrl,
      );

      final reqOptions = RequestOptions(path: '/organizations/org-1/patients');
      final dioErr = DioException(
        requestOptions: reqOptions,
        response: Response(
          requestOptions: reqOptions,
          statusCode: 403,
          data: {
            'type': 'urn:mediops:problem:mfa-required',
            'title': 'Verificación en dos pasos requerida',
            'status': 403,
            'code': BackendErrorCode.mfaRequired,
          },
        ),
        type: DioExceptionType.badResponse,
      );

      final handler = _FakeErrorHandler();
      await interceptor.onError(dioErr, handler);
      await Future<void>.delayed(Duration.zero);

      expect(mfaEvents, 1);
      expect(logoutEvents, 0);
      expect(handler.passed, same(dioErr));
      verifyNever(() => storage.clearSession());

      await sub1.cancel();
      await sub2.cancel();
      await logoutCtrl.close();
      await privacyCtrl.close();
      await onboardingCtrl.close();
      await mfaCtrl.close();
    });
  });
}

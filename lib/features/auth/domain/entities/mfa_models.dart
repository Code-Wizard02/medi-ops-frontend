import 'package:equatable/equatable.dart';

import '../../../../core/errors/failure.dart';
import 'auth_session.dart';

/// Políticas de autenticación en dos pasos de una organización (HU-002d, AP-12).
abstract class MfaPolicyValues {
  static const optional = 'OPTIONAL';
  static const requiredStaff = 'REQUIRED_STAFF';
  static const requiredAll = 'REQUIRED_ALL';

  static const all = [optional, requiredStaff, requiredAll];
}

const mfaPolicyLabels = {
  MfaPolicyValues.optional: 'Opcional',
  MfaPolicyValues.requiredStaff: 'Obligatoria para el personal',
  MfaPolicyValues.requiredAll: 'Obligatoria para todos los miembros',
};

const mfaPolicyDescriptions = {
  MfaPolicyValues.optional:
      'Cada miembro decide si activa la verificación en dos pasos en su cuenta.',
  MfaPolicyValues.requiredStaff:
      'Exige TOTP a médicos, enfermería, recepción, administradores y propietarios.',
  MfaPolicyValues.requiredAll:
      'Exige TOTP a cualquier miembro activo antes de operar en la organización.',
};

String mfaPolicyLabel(String policy) => mfaPolicyLabels[policy] ?? policy;

String mfaPolicyDescription(String policy) =>
    mfaPolicyDescriptions[policy] ?? '';

bool isValidTotpCode(String code) => RegExp(r'^\d{6}$').hasMatch(code.trim());

/// Error de la API de MFA con su código estable RFC 7807.
class MfaFailure extends Failure {
  const MfaFailure(super.message, {this.code});

  final String? code;

  @override
  List<Object?> get props => [message, code];
}

/// Organización activa del usuario cuya política exige MFA (HU-002d, AP-12).
class MfaRequiredOrganization extends Equatable {
  const MfaRequiredOrganization({
    required this.organizationId,
    required this.name,
    required this.mfaPolicy,
  });

  factory MfaRequiredOrganization.fromJson(Map<String, dynamic> j) =>
      MfaRequiredOrganization(
        organizationId: j['organizationId'] as String? ?? '',
        name: j['name'] as String? ?? '',
        mfaPolicy: j['mfaPolicy'] as String? ?? MfaPolicyValues.optional,
      );

  final String organizationId;
  final String name;
  final String mfaPolicy;

  String get displayName => name.isNotEmpty ? name : organizationId;

  @override
  List<Object?> get props => [organizationId, name, mfaPolicy];
}

/// Estado actual de MFA del usuario (`GET /auth/mfa/status`).
class MfaStatus extends Equatable {
  const MfaStatus({
    required this.mfaEnabled,
    required this.preferredMfa,
    this.requiredByOrganizations = const [],
  });

  factory MfaStatus.fromJson(Map<String, dynamic> j) => MfaStatus(
        mfaEnabled: j['mfaEnabled'] as bool? ?? false,
        preferredMfa: j['preferredMfa'] as String? ?? 'NOMFA',
        requiredByOrganizations:
            (j['requiredByOrganizations'] as List<dynamic>? ?? const [])
                .whereType<Map<String, dynamic>>()
                .map(MfaRequiredOrganization.fromJson)
                .toList(),
      );

  final bool mfaEnabled;
  final String preferredMfa;
  final List<MfaRequiredOrganization> requiredByOrganizations;

  bool get isRequiredByAnyOrganization => requiredByOrganizations.isNotEmpty;

  @override
  List<Object?> get props => [mfaEnabled, preferredMfa, requiredByOrganizations];
}

/// Secreto temporal para asociar un autenticador TOTP (`POST /auth/mfa/totp/associate`).
class TotpAssociation extends Equatable {
  const TotpAssociation({
    required this.secretCode,
    required this.otpauthUri,
  });

  factory TotpAssociation.fromJson(Map<String, dynamic> j) => TotpAssociation(
        secretCode: j['secretCode'] as String? ?? '',
        otpauthUri: j['otpauthUri'] as String? ?? '',
      );

  final String secretCode;
  final String otpauthUri;

  /// Agrupa el secreto en bloques de 4 caracteres para facilitar su captura manual.
  String get formattedSecret {
    final cleaned = secretCode.replaceAll(RegExp(r'\s+'), '');
    if (cleaned.isEmpty) return '';
    final buffer = StringBuffer();
    for (var i = 0; i < cleaned.length; i++) {
      if (i > 0 && i % 4 == 0) buffer.write(' ');
      buffer.write(cleaned[i]);
    }
    return buffer.toString();
  }

  @override
  List<Object?> get props => [secretCode, otpauthUri];
}

/// Desafío MFA devuelto por `POST /auth/login` cuando el usuario tiene TOTP activo.
class MfaChallenge extends Equatable {
  const MfaChallenge({
    required this.email,
    required this.challengeName,
    required this.challengeSession,
  });

  factory MfaChallenge.fromJson(
    Map<String, dynamic> j, {
    required String email,
  }) =>
      MfaChallenge(
        email: email,
        challengeName:
            j['challengeName'] as String? ?? 'SOFTWARE_TOKEN_MFA',
        challengeSession: j['challengeSession'] as String? ?? '',
      );

  final String email;
  final String challengeName;
  final String challengeSession;

  @override
  List<Object?> get props => [email, challengeName, challengeSession];
}

/// Resultado de `POST /auth/login`: sesión inmediata o desafío MFA TOTP.
sealed class SignInOutcome extends Equatable {
  const SignInOutcome();
}

final class SignInAuthenticated extends SignInOutcome {
  const SignInAuthenticated(this.session);

  final AuthSession session;

  @override
  List<Object?> get props => [session];
}

final class SignInMfaChallenge extends SignInOutcome {
  const SignInMfaChallenge(this.challenge);

  final MfaChallenge challenge;

  @override
  List<Object?> get props => [challenge];
}

/// Respuesta de `PUT /organizations/{o}/mfa-policy` (HU-002d, AP-12).
class OrganizationMfaPolicyResult extends Equatable {
  const OrganizationMfaPolicyResult({
    required this.organizationId,
    required this.mfaPolicy,
  });

  factory OrganizationMfaPolicyResult.fromJson(Map<String, dynamic> j) =>
      OrganizationMfaPolicyResult(
        organizationId: j['organizationId'] as String? ?? '',
        mfaPolicy: j['mfaPolicy'] as String? ?? MfaPolicyValues.optional,
      );

  final String organizationId;
  final String mfaPolicy;

  @override
  List<Object?> get props => [organizationId, mfaPolicy];
}

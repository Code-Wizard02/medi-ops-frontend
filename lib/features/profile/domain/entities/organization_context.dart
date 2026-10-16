import 'package:equatable/equatable.dart';

class OrganizationContext extends Equatable {
  const OrganizationContext({
    required this.organizationId,
    required this.name,
    required this.type,
    required this.status,
    required this.timeZone,
    required this.governanceRole,
    required this.operationalRole,
    required this.effectiveCapabilities,
    this.memberSince,
  });

  final String organizationId;
  final String name;
  final String type;
  final String status;
  final String timeZone;
  final String governanceRole;
  final String operationalRole;
  final List<String> effectiveCapabilities;
  final DateTime? memberSince;

  bool hasCapability(String capability) {
    if (governanceRole == 'OWNER' || governanceRole == 'ADMIN') {
      return true;
    }
    return effectiveCapabilities.contains(capability) ||
        effectiveCapabilities.contains(_backendCapabilities[capability]);
  }

  @override
  List<Object?> get props => [
        organizationId,
        name,
        type,
        status,
        governanceRole,
        operationalRole,
        effectiveCapabilities,
        memberSince,
      ];
}

// Nombres con los que el backend publica las capacidades en /users/me.
const _backendCapabilities = {
  'MANAGE_TEAM': 'members.manage',
  'MANAGE_PATIENTS': 'patients.read',
};

import 'package:equatable/equatable.dart';

class Invitation extends Equatable {
  const Invitation({
    required this.inviteId,
    required this.organizationId,
    this.organizationName,
    required this.email,
    required this.governanceRole,
    required this.operationalRole,
    required this.status,
    required this.expiresAt,
  });

  final String inviteId;
  final String organizationId;
  final String? organizationName;
  final String email;
  final String governanceRole;
  final String operationalRole;
  final String status;
  final DateTime expiresAt;

  @override
  List<Object?> get props => [
        inviteId,
        organizationId,
        organizationName,
        email,
        governanceRole,
        operationalRole,
        status,
        expiresAt,
      ];
}

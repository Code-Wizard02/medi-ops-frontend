import 'package:equatable/equatable.dart';

class Membership extends Equatable {
  const Membership({
    required this.userId,
    required this.organizationId,
    required this.email,
    required this.fullName,
    required this.governanceRole,
    required this.operationalRole,
    required this.status,
    required this.joinedAt,
  });

  final String userId;
  final String organizationId;
  final String email;
  final String fullName;
  final String governanceRole;
  final String operationalRole;
  final String status;
  final DateTime joinedAt;

  @override
  List<Object?> get props => [
        userId,
        organizationId,
        email,
        fullName,
        governanceRole,
        operationalRole,
        status,
        joinedAt,
      ];
}
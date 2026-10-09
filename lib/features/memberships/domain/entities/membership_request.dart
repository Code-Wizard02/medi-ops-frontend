import 'package:equatable/equatable.dart';

class MembershipRequest extends Equatable {
  const MembershipRequest({
    required this.userId,
    required this.organizationId,
    required this.email,
    required this.fullName,
    required this.licenseNumber,
    required this.specialty,
    required this.reason,
    required this.status,
    required this.requestedAt,
  });

  final String userId;
  final String organizationId;
  final String email;
  final String fullName;
  final String? licenseNumber;
  final String? specialty;
  final String? reason;
  final String status;
  final DateTime requestedAt;

  @override
  List<Object?> get props => [
        userId,
        organizationId,
        email,
        fullName,
        licenseNumber,
        specialty,
        reason,
        status,
        requestedAt,
      ];
}
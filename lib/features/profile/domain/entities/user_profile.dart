import 'package:equatable/equatable.dart';

import 'doctor_profile_summary.dart';
import 'organization_context.dart';

enum UserProfileStatus {
  active,
  privacyPending,
  onboardingPending,
  pendingVerification,
  suspended,
  unknown
}

class UserProfile extends Equatable {
  const UserProfile({
    required this.id,
    required this.email,
    required this.status,
    this.firstName,
    this.lastName,
    this.displayName,
    this.phoneNumber,
    this.activeOrganizationId,
    this.doctorProfile,
    this.memberships = const [],
  });

  final String id;
  final String email;
  final UserProfileStatus status;
  final String? firstName;
  final String? lastName;
  final String? displayName;
  final String? phoneNumber;
  final String? activeOrganizationId;
  final DoctorProfileSummary? doctorProfile;
  final List<OrganizationContext> memberships;

  String? get fullName =>
      displayName ??
      (firstName != null && lastName != null
          ? '$firstName $lastName'
          : firstName ?? lastName);

  @override
  List<Object?> get props => [
        id,
        email,
        status,
        firstName,
        lastName,
        displayName,
        phoneNumber,
        activeOrganizationId,
        doctorProfile,
        memberships,
      ];
}
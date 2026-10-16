import 'package:dio/dio.dart';

import '../../domain/entities/doctor_profile_summary.dart';
import '../../domain/entities/organization_context.dart';
import '../../domain/entities/user_profile.dart';

abstract class ProfileRemoteDataSource {
  Future<UserProfile> getMyProfile();
}

class ApiProfileRemoteDataSource implements ProfileRemoteDataSource {
  ApiProfileRemoteDataSource(this._dio);

  final Dio _dio;

  @override
  Future<UserProfile> getMyProfile() async {
    final response = await _dio.get<Map<String, dynamic>>('/users/me');
    final data = response.data!;

    final statusStr = data['status'] as String? ?? '';
    UserProfileStatus status;
    switch (statusStr) {
      case 'ACTIVE':
        status = UserProfileStatus.active;
        final onboarding = data['onboarding'] as Map<String, dynamic>?;
        if (onboarding != null) {
          final isCompleted = onboarding['isCompleted'] as bool? ?? false;
          if (!isCompleted) {
            status = UserProfileStatus.onboardingPending;
          }
        }
        break;
      case 'PRIVACY_PENDING':
        status = UserProfileStatus.privacyPending;
        break;
      case 'ONBOARDING_PENDING':
        status = UserProfileStatus.onboardingPending;
        break;
      case 'PENDING_VERIFICATION':
        status = UserProfileStatus.pendingVerification;
        break;
      case 'SUSPENDED':
        status = UserProfileStatus.suspended;
        break;
      default:
        status = UserProfileStatus.unknown;
    }

    final doctorProfileData = data['doctorProfile'] as Map<String, dynamic>?;
    DoctorProfileSummary? doctorProfile;
    if (doctorProfileData != null) {
      doctorProfile = DoctorProfileSummary(
        licenseNumber: doctorProfileData['licenseNumber'] as String? ?? '',
        specialty: doctorProfileData['specialty'] as String? ?? '',
        verificationStatus:
            doctorProfileData['verificationStatus'] as String? ?? '',
        subspecialties: (doctorProfileData['subspecialties'] as List<dynamic>?)
                ?.map((e) => e as String)
                .toList() ??
            [],
        bio: doctorProfileData['bio'] as String?,
        phoneNumber: doctorProfileData['phoneNumber'] as String?,
      );
    }

    return UserProfile(
      id: data['userId'] as String,
      email: data['email'] as String,
      status: status,
      firstName: data['firstName'] as String?,
      lastName: data['lastName'] as String?,
      displayName:
          data['displayName'] as String? ?? data['fullName'] as String?,
      phoneNumber: data['phoneNumber'] as String?,
      activeOrganizationId: data['activeOrganizationId'] as String?,
      doctorProfile: doctorProfile,
      memberships: (data['organizations'] as List<dynamic>?)?.map((m) {
            final map = m as Map<String, dynamic>;
            return OrganizationContext(
              organizationId: map['organizationId'] as String? ?? '',
              name: map['name'] as String? ?? '',
              type: map['organizationType'] as String? ?? '',
              status: map['membershipStatus'] as String? ??
                  map['status'] as String? ??
                  '',
              timeZone: map['timeZone'] as String? ?? 'UTC',
              governanceRole: map['governanceRole'] as String? ?? '',
              operationalRole: map['operationalRole'] as String? ?? '',
              memberSince:
                  DateTime.tryParse(map['createdAt'] as String? ?? ''),
              effectiveCapabilities:
                  (map['effectiveCapabilities'] as List<dynamic>?)
                          ?.map((c) => c as String)
                          .toList() ??
                      [],
            );
          }).toList() ??
          [],
    );
  }
}
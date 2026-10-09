import 'package:dio/dio.dart';

import '../../../../core/domain/entities/paginated_list.dart';
import '../../domain/entities/membership.dart';
import '../../domain/entities/membership_request.dart';

abstract class MembershipsRemoteDataSource {
  Future<PaginatedList<Membership>> getMembers({
    required String organizationId,
    String? status,
    String? governanceRole,
    String? operationalRole,
    int limit = 20,
    String? nextToken,
  });

  Future<PaginatedList<MembershipRequest>> getMembershipRequests({
    required String organizationId,
    String? status,
    int limit = 20,
    String? nextToken,
  });

  Future<void> resolveMembershipRequest({
    required String organizationId,
    required String userId,
    required String decision,
    required String reason,
    required String idempotencyKey,
  });

  Future<void> updateMemberRoles({
    required String organizationId,
    required String userId,
    String? governanceRole,
    String? operationalRole,
    String? reason,
  });

  Future<void> updateMemberStatus({
    required String organizationId,
    required String userId,
    required String status,
    String? reason,
  });
}

class ApiMembershipsRemoteDataSource implements MembershipsRemoteDataSource {
  ApiMembershipsRemoteDataSource(this._dio);

  final Dio _dio;

  @override
  Future<PaginatedList<Membership>> getMembers({
    required String organizationId,
    String? status,
    String? governanceRole,
    String? operationalRole,
    int limit = 20,
    String? nextToken,
  }) async {
    final query = <String, dynamic>{
      'limit': limit,
      if (status != null) 'status': status,
      if (governanceRole != null) 'governanceRole': governanceRole,
      if (operationalRole != null) 'operationalRole': operationalRole,
      if (nextToken != null) 'nextToken': nextToken,
    };

    final response = await _dio.get<Map<String, dynamic>>(
      '/organizations/$organizationId/members',
      queryParameters: query,
    );
    final data = response.data!;

    final items = (data['members'] as List<dynamic>?)?.map((m) {
          final map = m as Map<String, dynamic>;
          return Membership(
            userId: map['userId'] as String? ?? '',
            organizationId: map['organizationId'] as String? ?? '',
            email: map['email'] as String? ?? '',
            fullName: map['fullName'] as String? ??
                map['email'] as String? ??
                map['userId'] as String? ??
                '',
            governanceRole: map['governanceRole'] as String? ?? '',
            operationalRole: map['operationalRole'] as String? ?? '',
            status: map['status'] as String? ?? '',
            joinedAt: DateTime.tryParse(map['createdAt'] as String? ?? '') ??
                DateTime.now(),
          );
        }).toList() ??
        [];

    return PaginatedList(
      items: items,
      nextToken: data['nextToken'] as String?,
    );
  }

  @override
  Future<PaginatedList<MembershipRequest>> getMembershipRequests({
    required String organizationId,
    String? status,
    int limit = 20,
    String? nextToken,
  }) async {
    final query = <String, dynamic>{
      'limit': limit,
      if (status != null) 'status': status,
      if (nextToken != null) 'nextToken': nextToken,
    };

    final response = await _dio.get<Map<String, dynamic>>(
      '/organizations/$organizationId/membership-requests',
      queryParameters: query,
    );
    final data = response.data!;

    final items = (data['requests'] as List<dynamic>?)?.map((m) {
          final map = m as Map<String, dynamic>;
          final licenseNumber = map['doctorLicenseNumber'] as String?;
          final reason = map['reason'] as String?;
          return MembershipRequest(
            userId: map['userId'] as String? ?? '',
            organizationId: map['organizationId'] as String? ?? '',
            email: map['email'] as String? ?? '',
            fullName: map['fullName'] as String? ??
                (licenseNumber != null
                    ? 'Cédula $licenseNumber'
                    : map['userId'] as String? ?? ''),
            licenseNumber: licenseNumber,
            specialty: map['doctorSpecialty'] as String?,
            reason: reason == null || reason.isEmpty ? null : reason,
            status: map['status'] as String? ?? 'PENDING',
            requestedAt:
                DateTime.tryParse(map['requestedAt'] as String? ?? '') ??
                    DateTime.now(),
          );
        }).toList() ??
        [];

    return PaginatedList(
      items: items,
      nextToken: data['nextToken'] as String?,
    );
  }

  @override
  Future<void> resolveMembershipRequest({
    required String organizationId,
    required String userId,
    required String decision,
    required String reason,
    required String idempotencyKey,
  }) async {
    await _dio.post<dynamic>(
      '/organizations/$organizationId/membership-requests/$userId/resolve',
      data: {
        'decision': decision,
        'reason': reason,
      },
      options: Options(
        headers: {
          'Idempotency-Key': idempotencyKey,
        },
      ),
    );
  }

  @override
  Future<void> updateMemberRoles({
    required String organizationId,
    required String userId,
    String? governanceRole,
    String? operationalRole,
    String? reason,
  }) async {
    await _dio.put<dynamic>(
      '/organizations/$organizationId/members/$userId/roles',
      data: {
        if (governanceRole != null) 'governanceRole': governanceRole,
        if (operationalRole != null) 'operationalRole': operationalRole,
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      },
    );
  }

  @override
  Future<void> updateMemberStatus({
    required String organizationId,
    required String userId,
    required String status,
    String? reason,
  }) async {
    await _dio.put<dynamic>(
      '/organizations/$organizationId/members/$userId/status',
      data: {
        'status': status,
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      },
    );
  }
}
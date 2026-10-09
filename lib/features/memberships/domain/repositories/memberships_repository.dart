import '../../../../core/domain/entities/paginated_list.dart';
import '../../../../core/result/app_result.dart';
import '../entities/membership.dart';
import '../entities/membership_request.dart';

abstract class MembershipsRepository {
  Future<AppResult<PaginatedList<Membership>>> getMembers({
    required String organizationId,
    String? status,
    String? governanceRole,
    String? operationalRole,
    int limit = 20,
    String? nextToken,
  });

  Future<AppResult<PaginatedList<MembershipRequest>>> getMembershipRequests({
    required String organizationId,
    String? status,
    int limit = 20,
    String? nextToken,
  });

  Future<AppResult<void>> resolveMembershipRequest({
    required String organizationId,
    required String userId,
    required String decision,
    required String reason,
    required String idempotencyKey,
  });

  Future<AppResult<void>> updateMemberRoles({
    required String organizationId,
    required String userId,
    String? governanceRole,
    String? operationalRole,
    String? reason,
  });

  Future<AppResult<void>> updateMemberStatus({
    required String organizationId,
    required String userId,
    required String status,
    String? reason,
  });
}
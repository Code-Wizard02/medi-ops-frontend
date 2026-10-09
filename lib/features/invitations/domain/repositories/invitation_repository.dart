import '../../../../core/result/app_result.dart';
import '../entities/invitation.dart';

abstract class InvitationRepository {
  Future<AppResult<Invitation>> getInvitationDetails(String token);
  Future<AppResult<List<Invitation>>> getMyInvitations();
  Future<AppResult<void>> acceptInvitation(String token);
  Future<AppResult<String>> createInvitation({
    required String organizationId,
    required String email,
    required String governanceRole,
    required String operationalRole,
    int? expiresInDays,
  });
}
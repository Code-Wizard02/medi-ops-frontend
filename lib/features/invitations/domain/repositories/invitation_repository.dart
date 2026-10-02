import '../../../../core/result/app_result.dart';
import '../entities/invitation.dart';

abstract class InvitationRepository {
  Future<AppResult<Invitation>> getInvitationDetails(String token);
  Future<AppResult<List<Invitation>>> getMyInvitations();
  Future<AppResult<void>> acceptInvitation(String token);
}

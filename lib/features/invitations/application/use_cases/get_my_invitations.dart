import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/entities/invitation.dart';
import '../../domain/repositories/invitation_repository.dart';

class GetMyInvitations
    implements UseCase<AppResult<List<Invitation>>, NoParams> {
  const GetMyInvitations(this._repository);

  final InvitationRepository _repository;

  @override
  Future<AppResult<List<Invitation>>> call(NoParams params) {
    return _repository.getMyInvitations();
  }
}

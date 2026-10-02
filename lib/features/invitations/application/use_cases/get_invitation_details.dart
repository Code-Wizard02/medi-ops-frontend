import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/entities/invitation.dart';
import '../../domain/repositories/invitation_repository.dart';

class GetInvitationDetailsParams {
  const GetInvitationDetailsParams({required this.token});

  final String token;
}

class GetInvitationDetails
    implements UseCase<AppResult<Invitation>, GetInvitationDetailsParams> {
  const GetInvitationDetails(this._repository);

  final InvitationRepository _repository;

  @override
  Future<AppResult<Invitation>> call(GetInvitationDetailsParams params) {
    return _repository.getInvitationDetails(params.token);
  }
}
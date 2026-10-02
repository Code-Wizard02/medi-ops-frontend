import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/repositories/invitation_repository.dart';

class AcceptInvitationParams {
  const AcceptInvitationParams({required this.token});

  final String token;
}

class AcceptInvitation implements UseCase<AppResult<void>, AcceptInvitationParams> {
  const AcceptInvitation(this._repository);

  final InvitationRepository _repository;

  @override
  Future<AppResult<void>> call(AcceptInvitationParams params) {
    return _repository.acceptInvitation(params.token);
  }
}
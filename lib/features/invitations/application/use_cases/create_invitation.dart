import 'package:equatable/equatable.dart';

import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/repositories/invitation_repository.dart';

class CreateInvitationParams extends Equatable {
  const CreateInvitationParams({
    required this.organizationId,
    required this.email,
    required this.governanceRole,
    required this.operationalRole,
    this.expiresInDays,
  });

  final String organizationId;
  final String email;
  final String governanceRole;
  final String operationalRole;
  final int? expiresInDays;

  @override
  List<Object?> get props => [
        organizationId,
        email,
        governanceRole,
        operationalRole,
        expiresInDays,
      ];
}

class CreateInvitation
    implements UseCase<AppResult<String>, CreateInvitationParams> {
  const CreateInvitation(this._repository);

  final InvitationRepository _repository;

  @override
  Future<AppResult<String>> call(CreateInvitationParams params) {
    return _repository.createInvitation(
      organizationId: params.organizationId,
      email: params.email,
      governanceRole: params.governanceRole,
      operationalRole: params.operationalRole,
      expiresInDays: params.expiresInDays,
    );
  }
}
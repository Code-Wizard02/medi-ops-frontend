import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/repositories/organization_repository.dart';

class SetActiveOrganizationParams {
  const SetActiveOrganizationParams({required this.organizationId});

  final String organizationId;
}

class SetActiveOrganization
    implements UseCase<AppResult<void>, SetActiveOrganizationParams> {
  const SetActiveOrganization(this._repository);

  final OrganizationRepository _repository;

  @override
  Future<AppResult<void>> call(SetActiveOrganizationParams params) {
    return _repository.setActiveOrganization(params.organizationId);
  }
}
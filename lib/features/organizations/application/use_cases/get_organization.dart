import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/entities/organization.dart';
import '../../domain/repositories/organization_repository.dart';

class GetOrganizationParams {
  const GetOrganizationParams({required this.id});

  final String id;
}

class GetOrganization implements UseCase<AppResult<Organization>, GetOrganizationParams> {
  const GetOrganization(this._repository);

  final OrganizationRepository _repository;

  @override
  Future<AppResult<Organization>> call(GetOrganizationParams params) {
    return _repository.getOrganization(params.id);
  }
}

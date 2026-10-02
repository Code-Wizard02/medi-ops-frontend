import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/repositories/organization_repository.dart';

class GetActiveOrganizationId implements UseCase<AppResult<String?>, NoParams> {
  const GetActiveOrganizationId(this._repository);

  final OrganizationRepository _repository;

  @override
  Future<AppResult<String?>> call(NoParams params) {
    return _repository.getActiveOrganizationId();
  }
}
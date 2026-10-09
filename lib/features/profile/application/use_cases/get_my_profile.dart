import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/entities/user_profile.dart';
import '../../domain/repositories/profile_repository.dart';

class GetMyProfile implements UseCase<AppResult<UserProfile>, NoParams> {
  GetMyProfile(this._repository);

  final ProfileRepository _repository;

  @override
  Future<AppResult<UserProfile>> call(NoParams params) {
    return _repository.getMyProfile();
  }
}
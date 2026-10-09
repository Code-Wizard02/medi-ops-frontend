import '../../../../core/result/app_result.dart';
import '../entities/user_profile.dart';

abstract class ProfileRepository {
  Future<AppResult<UserProfile>> getMyProfile();
}
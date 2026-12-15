import 'package:dio/dio.dart';

import '../../../../core/errors/dio_exception_extension.dart';
import '../../../../core/result/app_result.dart';
import '../../domain/entities/user_profile.dart';
import '../../domain/errors/profile_failure.dart';
import '../../domain/repositories/profile_repository.dart';
import '../datasources/profile_remote_datasource.dart';

class ApiProfileRepository implements ProfileRepository {
  ApiProfileRepository(this._remoteDataSource);

  final ProfileRemoteDataSource _remoteDataSource;

  @override
  Future<AppResult<UserProfile>> getMyProfile() async {
    try {
      final profile = await _remoteDataSource.getMyProfile();
      return Success(profile);
    } on DioException catch (e) {
      if (e.isOffline) return const FailureResult(ProfileOfflineFailure());
      if ((e.response?.statusCode ?? 0) >= 500) {
        return const FailureResult(ProfileServerFailure());
      }
      return FailureResult(
        ProfileFailure(e.userFriendlyMessage ?? 'Error al obtener el perfil.'),
      );
    } catch (e) {
      return const FailureResult(ProfileFailure('Error inesperado.'));
    }
  }
}
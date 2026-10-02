import '../../../../core/result/app_result.dart';
import '../entities/doctor.dart';

abstract class DoctorRepository {
  Future<AppResult<Doctor>> createIndependentDoctor({
    required String licenseNumber,
    String? specialty,
    List<String>? subspecialties,
    String? organizationName,
    required String timeZone,
    String? phoneNumber,
    String? bio,
    required String idempotencyKey,
  });

  Future<AppResult<void>> requestMembership({
    required String organizationId,
    String? licenseNumber,
    String? specialty,
    List<String>? subspecialties,
    String? reason,
    String? phoneNumber,
    String? bio,
    required String idempotencyKey,
  });
}
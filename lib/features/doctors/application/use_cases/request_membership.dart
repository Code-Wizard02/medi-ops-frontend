import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/repositories/doctor_repository.dart';

class RequestMembershipParams {
  const RequestMembershipParams({
    required this.organizationId,
    this.licenseNumber,
    this.specialty,
    this.subspecialties,
    this.reason,
    this.phoneNumber,
    this.bio,
    required this.idempotencyKey,
  });

  final String organizationId;
  final String? licenseNumber;
  final String? specialty;
  final List<String>? subspecialties;
  final String? reason;
  final String? phoneNumber;
  final String? bio;
  final String idempotencyKey;
}

class RequestMembership
    implements UseCase<AppResult<void>, RequestMembershipParams> {
  const RequestMembership(this._repository);

  final DoctorRepository _repository;

  @override
  Future<AppResult<void>> call(RequestMembershipParams params) {
    return _repository.requestMembership(
      organizationId: params.organizationId,
      licenseNumber: params.licenseNumber,
      specialty: params.specialty,
      subspecialties: params.subspecialties,
      reason: params.reason,
      phoneNumber: params.phoneNumber,
      bio: params.bio,
      idempotencyKey: params.idempotencyKey,
    );
  }
}

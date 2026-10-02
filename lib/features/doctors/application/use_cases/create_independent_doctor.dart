import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/entities/doctor.dart';
import '../../domain/repositories/doctor_repository.dart';

class CreateIndependentDoctorParams {
  const CreateIndependentDoctorParams({
    required this.licenseNumber,
    this.specialty,
    this.subspecialties,
    this.organizationName,
    required this.timeZone,
    this.phoneNumber,
    this.bio,
    required this.idempotencyKey,
  });

  final String licenseNumber;
  final String? specialty;
  final List<String>? subspecialties;
  final String? organizationName;
  final String timeZone;
  final String? phoneNumber;
  final String? bio;
  final String idempotencyKey;
}

class CreateIndependentDoctor
    implements UseCase<AppResult<Doctor>, CreateIndependentDoctorParams> {
  const CreateIndependentDoctor(this._repository);

  final DoctorRepository _repository;

  @override
  Future<AppResult<Doctor>> call(CreateIndependentDoctorParams params) {
    return _repository.createIndependentDoctor(
      licenseNumber: params.licenseNumber,
      specialty: params.specialty,
      subspecialties: params.subspecialties,
      organizationName: params.organizationName,
      timeZone: params.timeZone,
      phoneNumber: params.phoneNumber,
      bio: params.bio,
      idempotencyKey: params.idempotencyKey,
    );
  }
}

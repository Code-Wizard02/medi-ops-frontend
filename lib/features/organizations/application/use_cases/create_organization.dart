import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/entities/organization.dart';
import '../../domain/repositories/organization_repository.dart';

class CreateOrganizationParams {
  const CreateOrganizationParams({
    required this.name,
    required this.type,
    required this.operationalRole,
    required this.timeZone,
    this.licenseNumber,
    this.specialty,
    this.subspecialties,
    this.phoneNumber,
    this.bio,
    this.city,
    this.inDirectory = true,
    required this.idempotencyKey,
  });

  final String name;
  final String type;
  final String operationalRole;
  final String timeZone;
  final String? licenseNumber;
  final String? specialty;
  final List<String>? subspecialties;
  final String? phoneNumber;
  final String? bio;
  final String? city;
  final bool inDirectory;
  final String idempotencyKey;
}

class CreateOrganization implements UseCase<AppResult<Organization>, CreateOrganizationParams> {
  const CreateOrganization(this._repository);

  final OrganizationRepository _repository;

  @override
  Future<AppResult<Organization>> call(CreateOrganizationParams params) {
    return _repository.createOrganization(
      name: params.name,
      type: params.type,
      operationalRole: params.operationalRole,
      timeZone: params.timeZone,
      licenseNumber: params.licenseNumber,
      specialty: params.specialty,
      subspecialties: params.subspecialties,
      phoneNumber: params.phoneNumber,
      bio: params.bio,
      city: params.city,
      inDirectory: params.inDirectory,
      idempotencyKey: params.idempotencyKey,
    );
  }
}

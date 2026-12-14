import '../../../../core/result/app_result.dart';
import '../entities/organization.dart';

abstract class OrganizationRepository {
  Future<AppResult<Organization>> createOrganization({
    required String name,
    required String type,
    required String operationalRole,
    required String timeZone,
    String? licenseNumber,
    String? specialty,
    List<String>? subspecialties,
    String? phoneNumber,
    String? bio,
    String? city,
    bool inDirectory = true,
    required String idempotencyKey,
  });

  Future<AppResult<Organization>> getOrganization(String id);

  Future<AppResult<String?>> getActiveOrganizationId();

  Future<AppResult<void>> setActiveOrganization(String organizationId);
}

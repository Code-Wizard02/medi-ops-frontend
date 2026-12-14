import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../application/use_cases/create_organization.dart';
import '../../application/use_cases/get_active_organization_id.dart';
import '../../application/use_cases/get_organization.dart';
import '../../application/use_cases/set_active_organization.dart';
import '../../domain/errors/organization_failure.dart';
import 'organizations_state.dart';

class OrganizationsCubit extends Cubit<OrganizationsState> {
  OrganizationsCubit({
    required CreateOrganization createOrganizationUseCase,
    required GetActiveOrganizationId getActiveOrganizationIdUseCase,
    required SetActiveOrganization setActiveOrganizationUseCase,
    required GetOrganization getOrganizationUseCase,
  }) : _createOrganizationUseCase = createOrganizationUseCase,
       _getActiveOrganizationIdUseCase = getActiveOrganizationIdUseCase,
       _setActiveOrganizationUseCase = setActiveOrganizationUseCase,
       _getOrganizationUseCase = getOrganizationUseCase,
       super(const OrganizationsInitial());

  final CreateOrganization _createOrganizationUseCase;
  final GetActiveOrganizationId _getActiveOrganizationIdUseCase;
  final SetActiveOrganization _setActiveOrganizationUseCase;
  final GetOrganization _getOrganizationUseCase;

  String? _idempotencyKey;

  Future<void> createOrganization({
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
  }) async {
    emit(const OrganizationsLoading());

    _idempotencyKey ??= IdempotencyKey.generate();

    final result = await _createOrganizationUseCase(
      CreateOrganizationParams(
        name: name,
        type: type,
        operationalRole: operationalRole,
        timeZone: timeZone,
        licenseNumber: licenseNumber,
        specialty: specialty,
        subspecialties: subspecialties,
        phoneNumber: phoneNumber,
        bio: bio,
        city: city,
        inDirectory: inDirectory,
        idempotencyKey: _idempotencyKey!,
      ),
    );

    switch (result) {
      case Success(value: final organization):
        _idempotencyKey = null;
        emit(OrganizationCreated(organization));
      case FailureResult(failure: final failure):
        emit(
          OrganizationsFailureState(
            failure.message,
            code: failure is OrganizationFailure ? failure.code : null,
          ),
        );
    }
  }

  Future<void> fetchActiveOrganizationId() async {
    emit(const OrganizationsLoading());

    final result = await _getActiveOrganizationIdUseCase(const NoParams());

    switch (result) {
      case Success(value: final orgId):
        emit(ActiveOrganizationLoaded(orgId));
      case FailureResult(failure: final failure):
        emit(OrganizationsFailureState(failure.message));
    }
  }

  Future<void> setActiveOrganization(String organizationId) async {
    emit(const OrganizationsLoading());

    final result = await _setActiveOrganizationUseCase(
      SetActiveOrganizationParams(organizationId: organizationId),
    );

    switch (result) {
      case Success():
        emit(ActiveOrganizationLoaded(organizationId));
      case FailureResult(failure: final failure):
        emit(OrganizationsFailureState(failure.message));
    }
  }

  Future<void> fetchOrganizationDetails(String id) async {
    emit(const OrganizationsLoading());

    final result = await _getOrganizationUseCase(GetOrganizationParams(id: id));

    switch (result) {
      case Success(value: final org):
        emit(OrganizationLoaded(org));
      case FailureResult(failure: final failure):
        emit(OrganizationsFailureState(failure.message));
    }
  }
}

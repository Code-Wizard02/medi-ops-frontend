import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../application/use_cases/create_independent_doctor.dart';
import '../../application/use_cases/request_membership.dart';
import 'doctors_state.dart';

class DoctorsCubit extends Cubit<DoctorsState> {
  DoctorsCubit({
    required CreateIndependentDoctor createIndependentDoctorUseCase,
    required RequestMembership requestMembershipUseCase,
  })  : _createIndependentDoctorUseCase = createIndependentDoctorUseCase,
        _requestMembershipUseCase = requestMembershipUseCase,
        super(const DoctorsInitial());

  final CreateIndependentDoctor _createIndependentDoctorUseCase;
  final RequestMembership _requestMembershipUseCase;

  Future<void> createIndependentDoctor({
    required String licenseNumber,
    String? specialty,
    List<String>? subspecialties,
    String? organizationName,
    required String timeZone,
    String? phoneNumber,
    String? bio,
  }) async {
    emit(const DoctorsLoading());

    final idempotencyKey = IdempotencyKey.generate();

    final result = await _createIndependentDoctorUseCase(
      CreateIndependentDoctorParams(
        licenseNumber: licenseNumber,
        specialty: specialty,
        subspecialties: subspecialties,
        organizationName: organizationName,
        timeZone: timeZone,
        phoneNumber: phoneNumber,
        bio: bio,
        idempotencyKey: idempotencyKey,
      ),
    );

    switch (result) {
      case Success(value: final doctor):
        emit(IndependentDoctorCreated(doctor));
      case FailureResult(failure: final failure):
        emit(DoctorsFailureState(failure.message));
    }
  }

  Future<void> requestMembership({
    required String organizationId,
    String? licenseNumber,
    String? specialty,
    List<String>? subspecialties,
    String? reason,
    String? phoneNumber,
    String? bio,
  }) async {
    emit(const DoctorsLoading());

    final idempotencyKey = IdempotencyKey.generate();

    final result = await _requestMembershipUseCase(
      RequestMembershipParams(
        organizationId: organizationId,
        licenseNumber: licenseNumber,
        specialty: specialty,
        subspecialties: subspecialties,
        reason: reason,
        phoneNumber: phoneNumber,
        bio: bio,
        idempotencyKey: idempotencyKey,
      ),
    );

    switch (result) {
      case Success():
        emit(const MembershipRequested());
      case FailureResult(failure: final failure):
        emit(DoctorsFailureState(failure.message));
    }
  }
}

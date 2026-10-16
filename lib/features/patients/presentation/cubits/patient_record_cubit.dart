import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/app_result.dart';
import '../../domain/patient_models.dart';
import '../../infrastructure/patients_repository.dart';

class PatientRecordState extends Equatable {
  const PatientRecordState({this.loading = true, this.record, this.failure});

  final bool loading;
  final PatientRecord? record;
  final PatientsFailure? failure;

  @override
  List<Object?> get props => [loading, record, failure];
}

/// Ficha administrativa (HU-009a) y sus acciones (HU-011, HU-011b, HU-008b, HU-012).
///
/// Cada acción devuelve el mensaje de error o null, y vuelve a cargar la ficha para
/// que la versión, el estado y los representantes queden al día.
class PatientRecordCubit extends Cubit<PatientRecordState> {
  PatientRecordCubit(this._repo) : super(const PatientRecordState());

  final PatientsRepository _repo;
  late String _org;
  late String _patientId;

  String get organizationId => _org;
  String get patientId => _patientId;
  PatientsRepository get repository => _repo;

  Future<void> load(String org, String patientId) async {
    _org = org;
    _patientId = patientId;
    await refresh();
  }

  Future<void> refresh() async {
    final result = await _repo.record(_org, _patientId);
    switch (result) {
      case Success(value: final record):
        emit(PatientRecordState(loading: false, record: record));
      case FailureResult(failure: final f):
        emit(PatientRecordState(
          loading: false,
          record: state.record,
          failure: f is PatientsFailure ? f : PatientsFailure(f.message),
        ));
    }
  }

  Future<String?> run(Future<AppResult<Object?>> Function(PatientsRepository repo) action) async {
    final result = await action(_repo);
    await refresh();
    return switch (result) {
      Success() => null,
      FailureResult(failure: final f) => f.message,
    };
  }
}

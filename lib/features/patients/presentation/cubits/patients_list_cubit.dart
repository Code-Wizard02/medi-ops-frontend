import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/app_result.dart';
import '../../domain/patient_models.dart';
import '../../infrastructure/patients_repository.dart';

class PatientsListState extends Equatable {
  const PatientsListState({
    this.loading = false,
    this.items = const [],
    this.nextToken,
    this.query = '',
    this.status = 'ACTIVE',
    this.exactSearch = false,
    this.error,
  });

  final bool loading;
  final List<PatientSummary> items;
  final String? nextToken;
  final String query;
  final String status;
  final bool exactSearch;
  final String? error;

  PatientsListState copyWith({
    bool? loading,
    List<PatientSummary>? items,
    String? nextToken,
    bool clearToken = false,
    String? query,
    String? status,
    bool? exactSearch,
    String? error,
  }) =>
      PatientsListState(
        loading: loading ?? this.loading,
        items: items ?? this.items,
        nextToken: clearToken ? null : (nextToken ?? this.nextToken),
        query: query ?? this.query,
        status: status ?? this.status,
        exactSearch: exactSearch ?? this.exactSearch,
        error: error,
      );

  @override
  List<Object?> get props => [loading, items, nextToken, query, status, exactSearch, error];
}

/// Listado (HU-010a), prefijo de nombre (HU-010) y búsqueda exacta (HU-009).
class PatientsListCubit extends Cubit<PatientsListState> {
  PatientsListCubit(this._repo) : super(const PatientsListState());

  final PatientsRepository _repo;
  String? _org;
  int _request = 0;

  Future<void> load(String org, {String? query, String? status}) async {
    _org = org;
    final ticket = ++_request;
    emit(state.copyWith(
      loading: true,
      query: query,
      status: status,
      exactSearch: false,
      clearToken: true,
    ));
    final result = await _repo.list(org, query: state.query, status: state.status);
    if (ticket != _request) return; // llegó una búsqueda más reciente
    switch (result) {
      case Success(value: final page):
        emit(state.copyWith(loading: false, items: page.items, nextToken: page.nextToken));
      case FailureResult(failure: final f):
        emit(state.copyWith(loading: false, items: const [], error: f.message));
    }
  }

  Future<void> loadMore() async {
    final org = _org;
    if (org == null || state.nextToken == null || state.loading) return;
    final result = await _repo.list(
      org,
      query: state.query,
      status: state.status,
      nextToken: state.nextToken,
    );
    switch (result) {
      case Success(value: final page):
        emit(state.copyWith(
          items: [...state.items, ...page.items],
          nextToken: page.nextToken,
          clearToken: page.nextToken == null,
        ));
      case FailureResult(failure: final f):
        emit(state.copyWith(error: f.message));
    }
  }

  /// Cambia el filtro de estado sin volver a pedir: en la búsqueda exacta se aplica sobre lo
  /// que ya se encontró.
  void setStatusFilter(String status) => emit(state.copyWith(status: status));

  Future<void> searchExact(String org, Map<String, String> criteria) async {
    _org = org;
    final ticket = ++_request;
    emit(state.copyWith(loading: true, exactSearch: true, clearToken: true));
    final result = await _repo.search(org, criteria);
    if (ticket != _request) return;
    switch (result) {
      case Success(value: final items):
        emit(state.copyWith(loading: false, items: items));
      case FailureResult(failure: final f):
        emit(state.copyWith(loading: false, items: const [], error: f.message));
    }
  }
}

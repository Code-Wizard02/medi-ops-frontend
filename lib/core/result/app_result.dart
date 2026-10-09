import 'package:equatable/equatable.dart';

import '../errors/failure.dart';

sealed class AppResult<T> extends Equatable {
  const AppResult();

  R fold<R>(
    R Function(T value) onSuccess,
    R Function(Failure failure) onFailure,
  );
}

final class Success<T> extends AppResult<T> {
  const Success(this.value);

  final T value;

  @override
  R fold<R>(
    R Function(T value) onSuccess,
    R Function(Failure failure) onFailure,
  ) =>
      onSuccess(value);

  @override
  List<Object?> get props => [value];
}

final class FailureResult<T> extends AppResult<T> {
  const FailureResult(this.failure);

  final Failure failure;

  @override
  R fold<R>(
    R Function(T value) onSuccess,
    R Function(Failure failure) onFailure,
  ) =>
      onFailure(failure);

  @override
  List<Object?> get props => [failure];
}
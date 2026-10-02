import 'package:equatable/equatable.dart';

import '../../domain/entities/doctor.dart';

sealed class DoctorsState extends Equatable {
  const DoctorsState();

  @override
  List<Object?> get props => [];
}

class DoctorsInitial extends DoctorsState {
  const DoctorsInitial();
}

class DoctorsLoading extends DoctorsState {
  const DoctorsLoading();
}

class IndependentDoctorCreated extends DoctorsState {
  const IndependentDoctorCreated(this.doctor);

  final Doctor doctor;

  @override
  List<Object?> get props => [doctor];
}

class MembershipRequested extends DoctorsState {
  const MembershipRequested();
}

class DoctorsFailureState extends DoctorsState {
  const DoctorsFailureState(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}
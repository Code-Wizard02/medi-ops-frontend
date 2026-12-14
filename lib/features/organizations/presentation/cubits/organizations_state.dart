import 'package:equatable/equatable.dart';

import '../../domain/entities/organization.dart';

sealed class OrganizationsState extends Equatable {
  const OrganizationsState();

  @override
  List<Object?> get props => [];
}

class OrganizationsInitial extends OrganizationsState {
  const OrganizationsInitial();
}

class OrganizationsLoading extends OrganizationsState {
  const OrganizationsLoading();
}

class OrganizationCreated extends OrganizationsState {
  const OrganizationCreated(this.organization);

  final Organization organization;

  @override
  List<Object?> get props => [organization];
}

class OrganizationLoaded extends OrganizationsState {
  const OrganizationLoaded(this.organization);

  final Organization organization;

  @override
  List<Object?> get props => [organization];
}

class ActiveOrganizationLoaded extends OrganizationsState {
  const ActiveOrganizationLoaded(this.organizationId);

  final String? organizationId;

  @override
  List<Object?> get props => [organizationId];
}

class OrganizationsFailureState extends OrganizationsState {
  const OrganizationsFailureState(this.message, {this.code});

  final String message;

  /// Código del servidor, si lo hay.
  final String? code;

  @override
  List<Object?> get props => [message, code];
}

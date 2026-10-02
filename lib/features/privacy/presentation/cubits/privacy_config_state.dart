import 'package:equatable/equatable.dart';

import '../../domain/entities/privacy_config.dart';

abstract class PrivacyConfigState extends Equatable {
  const PrivacyConfigState();

  @override
  List<Object> get props => [];
}

class PrivacyConfigInitial extends PrivacyConfigState {
  const PrivacyConfigInitial();
}

class PrivacyConfigLoading extends PrivacyConfigState {
  const PrivacyConfigLoading();
}

class PrivacyConfigLoaded extends PrivacyConfigState {
  const PrivacyConfigLoaded(this.config);

  final PrivacyConfig config;

  @override
  List<Object> get props => [config];
}

class PrivacyConfigFailure extends PrivacyConfigState {
  const PrivacyConfigFailure(this.message);

  final String message;

  @override
  List<Object> get props => [message];
}

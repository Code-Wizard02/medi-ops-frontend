import 'package:equatable/equatable.dart';

import '../../domain/entities/consent_record.dart';

abstract class PrivacyConsentState extends Equatable {
  const PrivacyConsentState();

  @override
  List<Object> get props => [];
}

class PrivacyConsentInitial extends PrivacyConsentState {
  const PrivacyConsentInitial();
}

class PrivacyConsentLoading extends PrivacyConsentState {
  const PrivacyConsentLoading();
}

class PrivacyConsentAccepted extends PrivacyConsentState {
  const PrivacyConsentAccepted();
}

class PrivacyConsentHistoryLoaded extends PrivacyConsentState {
  const PrivacyConsentHistoryLoaded(this.consents);

  final List<ConsentRecord> consents;

  @override
  List<Object> get props => [consents];
}

class PrivacyConsentFailure extends PrivacyConsentState {
  const PrivacyConsentFailure(this.message);

  final String message;

  @override
  List<Object> get props => [message];
}

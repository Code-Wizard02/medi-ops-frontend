import 'package:equatable/equatable.dart';

class ConsentRecord extends Equatable {
  const ConsentRecord({
    required this.consentType,
    required this.version,
    required this.acceptedAt,
    this.ipAddress,
    required this.mecanismo,
  });

  final String consentType;
  final String version;
  final DateTime acceptedAt;
  final String? ipAddress;
  final String mecanismo;

  @override
  List<Object?> get props => [
        consentType,
        version,
        acceptedAt,
        ipAddress,
        mecanismo,
      ];
}

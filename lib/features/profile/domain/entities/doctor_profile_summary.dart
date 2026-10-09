import 'package:equatable/equatable.dart';

class DoctorProfileSummary extends Equatable {
  const DoctorProfileSummary({
    required this.licenseNumber,
    required this.specialty,
    required this.verificationStatus,
    this.subspecialties = const [],
    this.bio,
    this.phoneNumber,
  });

  final String licenseNumber;
  final String specialty;
  final List<String> subspecialties;
  final String verificationStatus;
  final String? bio;
  final String? phoneNumber;

  @override
  List<Object?> get props => [
        licenseNumber,
        specialty,
        subspecialties,
        verificationStatus,
        bio,
        phoneNumber,
      ];
}
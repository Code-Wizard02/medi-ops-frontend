import 'package:equatable/equatable.dart';

class Doctor extends Equatable {
  const Doctor({
    required this.id,
    required this.userId,
    required this.license,
    required this.specialty,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String userId;
  final String license;
  final String specialty;
  final DateTime createdAt;
  final DateTime updatedAt;

  @override
  List<Object?> get props => [
        id,
        userId,
        license,
        specialty,
        createdAt,
        updatedAt,
      ];
}
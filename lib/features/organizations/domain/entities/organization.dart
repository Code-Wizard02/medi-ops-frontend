import 'package:equatable/equatable.dart';

class Organization extends Equatable {
  const Organization({
    required this.id,
    required this.name,
    this.type,
    this.status,
    this.timeZone,
    this.taxId,
    this.ownerId,
    this.inDirectory,
    this.city,
    this.mfaPolicy,
    required this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String? type;
  final String? status;
  final String? timeZone;
  final String? taxId;
  final String? ownerId;
  final bool? inDirectory;
  final String? city;
  final String? mfaPolicy;
  final DateTime createdAt;
  final DateTime? updatedAt;

  @override
  List<Object?> get props => [
        id,
        name,
        type,
        status,
        timeZone,
        taxId,
        ownerId,
        inDirectory,
        city,
        mfaPolicy,
        createdAt,
        updatedAt,
      ];
}
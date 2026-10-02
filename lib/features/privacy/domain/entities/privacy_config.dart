import 'package:equatable/equatable.dart';

class PrivacyConfig extends Equatable {
  const PrivacyConfig({
    required this.version,
    required this.vigenteDesde,
    required this.exigeRenovacion,
    required this.titulo,
    this.urlDocumento,
    this.contenidoMarkdown,
  });

  final String version;
  final DateTime vigenteDesde;
  final bool exigeRenovacion;
  final String titulo;
  final String? urlDocumento;
  final String? contenidoMarkdown;

  @override
  List<Object?> get props => [
        version,
        vigenteDesde,
        exigeRenovacion,
        titulo,
        urlDocumento,
        contenidoMarkdown,
      ];
}

import '../../../../core/result/app_result.dart';
import '../../domain/entities/consent_record.dart';
import '../../domain/entities/privacy_config.dart';
import '../../domain/repositories/privacy_repository.dart';

class FakePrivacyRepository implements PrivacyRepository {
  @override
  Future<AppResult<PrivacyConfig>> getCurrentPrivacyConfig() async {
    await Future<void>.delayed(const Duration(seconds: 1));
    return Success(PrivacyConfig(
      version: '2026.1',
      vigenteDesde: DateTime.now().subtract(const Duration(days: 30)),
      exigeRenovacion: true,
      titulo: 'Aviso de Privacidad Integral de MediOps (Mock)',
      urlDocumento: 'https://mediops.io/legal/aviso-privacidad-2026.1.pdf',
      contenidoMarkdown: '''
# Aviso de Privacidad

En cumplimiento de la legislación aplicable, le informamos que sus datos serán protegidos...

## Términos y Condiciones
1. Uso de datos para fines médicos.
2. Compartir datos con terceros autorizados.
      ''',
    ));
  }

  @override
  Future<AppResult<void>> acceptPrivacyConsent({
    required String version,
    required String mecanismo,
    String consentType = 'AVISO_PRIVACIDAD',
  }) async {
    await Future<void>.delayed(const Duration(seconds: 1));
    return const Success(null);
  }

  @override
  Future<AppResult<List<ConsentRecord>>> getConsentHistory() async {
    await Future<void>.delayed(const Duration(seconds: 1));
    return Success([
      ConsentRecord(
        consentType: 'AVISO_PRIVACIDAD',
        version: '2026.1',
        acceptedAt: DateTime.now().subtract(const Duration(days: 1)),
        ipAddress: '192.168.1.100',
        mecanismo: 'CHECKBOX',
      ),
      ConsentRecord(
        consentType: 'AVISO_PRIVACIDAD',
        version: '2025.2',
        acceptedAt: DateTime.now().subtract(const Duration(days: 180)),
        ipAddress: '192.168.1.15',
        mecanismo: 'BOTON_EXPLICITO',
      ),
    ]);
  }
}

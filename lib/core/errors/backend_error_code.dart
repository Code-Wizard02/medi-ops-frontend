class BackendErrorCode {
  static const accountSuspended = 'CUENTA_SUSPENDIDA';
  static const accountDeactivated = 'CUENTA_DESACTIVADA';
  static const accountSuspendedLegacy = 'ACCOUNT_SUSPENDED';

  static const privacyPending = 'AVISO_PRIVACIDAD_PENDIENTE';
  static const onboardingPending = 'ALTA_INCOMPLETA';

  static const invalidCredentials = 'CREDENCIALES_INVALIDAS';

  static const notAuthorized = 'NO_AUTORIZADO';
  static const actionNotAllowed = 'ACCION_NO_PERMITIDA';
  static const invitationOtherRecipient = 'INVITACION_DE_OTRO_DESTINATARIO';
  static const emailNotVerified = 'CORREO_NO_VERIFICADO';
  static const registrationIncomplete = 'REGISTRO_INCOMPLETO';

  // HU-002d — MFA TOTP y política organizacional (AP-12)
  static const mfaRequired = 'MFA_REQUERIDO';
  static const mfaInvalidCode = 'CODIGO_MFA_INVALIDO';
  static const mfaChallengeExpired = 'SESION_DESAFIO_EXPIRADA';
  static const mfaRequiredByOrg = 'MFA_REQUERIDO_POR_ORGANIZACION';

  // HU-008d — Directorio público y solicitudes de alta de paciente (AP-140..146)
  static const searchTooShort = 'BUSQUEDA_MUY_CORTA';
  static const patientAlreadyEnrolled = 'PACIENTE_YA_ASOCIADO';
  static const requestAlreadyResolved = 'SOLICITUD_YA_RESUELTA';
}
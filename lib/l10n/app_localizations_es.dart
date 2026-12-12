// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appName => 'MediOps';

  @override
  String get signInTitle => 'Bienvenido de nuevo';

  @override
  String get signUpTitle => 'Crea tu cuenta';

  @override
  String get signInSubtitle =>
      'Bienvenido de nuevo, por favor ingresa tus datos';

  @override
  String get signUpSubtitle => 'Regístrate para empezar a usar MediOps.';

  @override
  String get signInTab => 'Ingresar';

  @override
  String get signUpTab => 'Registrarse';

  @override
  String get emailLabel => 'Correo electrónico';

  @override
  String get emailHint => 'nombre@empresa.com';

  @override
  String get emailErrorEmpty => 'Ingresa un correo electrónico válido';

  @override
  String get fullNameLabel => 'Nombre completo';

  @override
  String get fullNameHint => 'Dra. Laura López';

  @override
  String get fullNameErrorEmpty => 'Ingresa tu nombre completo';

  @override
  String get passwordLabel => 'Contraseña';

  @override
  String get passwordHint => '••••••••';

  @override
  String get passwordErrorEmpty => 'Ingresa tu contraseña';

  @override
  String get passwordErrorLength =>
      'La contraseña debe tener al menos 6 caracteres';

  @override
  String get continueButton => 'Continuar';

  @override
  String get signUpButton => 'Crear cuenta';

  @override
  String get registrationSuccess =>
      'Registro exitoso. Revisa tu correo para verificar la cuenta.';

  @override
  String get orContinueWith => 'O CONTINUAR CON';

  @override
  String get forgotPasswordLink => '¿Olvidaste tu contraseña?';

  @override
  String get forgotPasswordTitle => 'Recuperar Contraseña';

  @override
  String get forgotPasswordSubtitle =>
      'Ingresa tu correo para recibir un código de recuperación';

  @override
  String get sendCodeButton => 'Enviar código';

  @override
  String get resetPasswordTitle => 'Nueva Contraseña';

  @override
  String get resetPasswordSubtitle =>
      'Ingresa el código que enviamos a tu correo y tu nueva contraseña';

  @override
  String get codeLabel => 'Código de verificación';

  @override
  String get codeHint => '123456';

  @override
  String get codeErrorEmpty => 'Ingresa el código';

  @override
  String get newPasswordLabel => 'Nueva Contraseña';

  @override
  String get resetButton => 'Restablecer Contraseña';

  @override
  String get resetSuccess =>
      'Contraseña restablecida exitosamente. Inicia sesión con tu nueva contraseña.';

  @override
  String get verifyEmailTitle => 'Verifica tu correo electrónico';

  @override
  String verifyEmailSubtitle(String email) {
    return 'Hemos enviado un código a $email';
  }

  @override
  String get privacyNoticeTitle => 'Aviso de Privacidad';

  @override
  String get privacyNoticeCheckbox => 'He leído y acepto el';

  @override
  String get privacyNoticeLink => 'Aviso de Privacidad';

  @override
  String get privacyNoticeRequired =>
      'Debes aceptar el aviso de privacidad para continuar';

  @override
  String get signInHeading => 'Ingresa a tu cuenta';

  @override
  String get signInHelp => 'Usa el correo con el que te registraste.';

  @override
  String get signInButton => 'Ingresar';

  @override
  String get signInErrorTitle => 'No pudimos ingresar';

  @override
  String get emailPlaceholder => 'nombre@correo.com';

  @override
  String get showPassword => 'Mostrar';

  @override
  String get hidePassword => 'Ocultar';

  @override
  String get orSeparator => 'o';

  @override
  String get continueWithGoogle => 'Continuar con Google';

  @override
  String get googleSignInFailedTitle => 'No se pudo iniciar con Google';

  @override
  String get googleSignInFailedBody =>
      'Revisa tu conexión y vuelve a intentarlo.';

  @override
  String get firstTimePrompt => '¿Primera vez en MediOps?';

  @override
  String get createAccountLink => 'Crear una cuenta';

  @override
  String get haveAccountPrompt => '¿Ya tienes cuenta?';

  @override
  String get themeDarkAction => 'Tema oscuro';

  @override
  String get themeLightAction => 'Tema claro';

  @override
  String get languageName => 'Español';

  @override
  String get mfaTitle => 'Verificación en dos pasos';

  @override
  String get mfaCodeLabel => 'Código';

  @override
  String get mfaCodeHelp => 'Cambia cada 30 segundos. Puedes pegarlo completo.';

  @override
  String get mfaVerify => 'Verificar';

  @override
  String get mfaUseAnotherAccount => 'Usar otra cuenta';

  @override
  String get mfaErrorTitle => 'El código no funcionó';

  @override
  String get brandHeadline =>
      'Tu consulta, tus pacientes y tu equipo en un solo lugar.';

  @override
  String get brandAgendaTitle => 'Agenda y citas';

  @override
  String get brandAgendaText =>
      'Presenciales y por videoconsulta, con recordatorios.';

  @override
  String get brandRecordTitle => 'Expediente compartido';

  @override
  String get brandRecordText =>
      'Notas, signos vitales y recetas con acceso controlado.';

  @override
  String get brandSecurityTitle => 'Datos protegidos';

  @override
  String get brandSecurityText =>
      'Cada acceso queda registrado en la auditoría.';

  @override
  String get brandDisclaimer =>
      'MediOps no sustituye a los servicios de emergencia.';

  @override
  String mfaHelp(String email) {
    return 'Escribe el código de 6 dígitos de tu app de autenticación para $email.';
  }

  @override
  String mfaMissingDigits(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Faltan $count dígitos',
      one: 'Falta 1 dígito',
    );
    return '$_temp0';
  }

  @override
  String get passwordRulesHelp =>
      'Al menos 8 caracteres, con mayúscula, minúscula y número.';

  @override
  String get signUpErrorTitle => 'No pudimos crear tu cuenta';

  @override
  String get privacyLoadErrorTitle =>
      'No se pudo cargar el aviso de privacidad';

  @override
  String get privacyLoadingReason => 'Cargando el aviso de privacidad…';

  @override
  String get retry => 'Reintentar';
}

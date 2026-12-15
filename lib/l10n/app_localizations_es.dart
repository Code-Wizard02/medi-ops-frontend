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
  String get signUpSubtitle =>
      'Para pedir citas, ver tu expediente o atender a tus pacientes.';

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
  String get fullNameHint => 'Nombre y apellidos';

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
  String get verifyEmailTitle => 'Revisa tu correo';

  @override
  String verifyEmailSubtitle(String email) {
    return 'Hemos enviado un código a $email';
  }

  @override
  String get privacyNoticeTitle => 'Aviso de Privacidad';

  @override
  String get privacyNoticeCheckbox => 'Leí y acepto el';

  @override
  String get privacyNoticeLink => 'Aviso de privacidad';

  @override
  String get privacyNoticeRequired => 'Acepta el aviso para crear tu cuenta.';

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

  @override
  String get passwordRuleLength => '8 caracteres o más';

  @override
  String get passwordRuleUpper => 'Una mayúscula';

  @override
  String get passwordRuleLower => 'Una minúscula';

  @override
  String get passwordRuleNumber => 'Un número';

  @override
  String get passwordRulesMissing => 'A la contraseña le falta algo';

  @override
  String get privacyFullDocument => 'Documento completo';

  @override
  String get privacyFullDocumentHint => 'PDF · se abre en otra pestaña';

  @override
  String get privacyAcceptNotice => 'Aceptar el aviso';

  @override
  String get privacyContentUnavailable =>
      'El texto del aviso no está disponible. Abre el documento completo o escribe a soporte.';

  @override
  String get closeAction => 'Cerrar';

  @override
  String get codeFieldLabel => 'Código de 6 dígitos';

  @override
  String get codeMissingAll => 'Escribe los 6 dígitos';

  @override
  String get verifyEmailCodeHelp =>
      'Puedes pegarlo completo. Si no lo ves, revisa la carpeta de spam.';

  @override
  String get verifyEmailButton => 'Verificar correo';

  @override
  String get verifyEmailResendPrompt => '¿No te llegó?';

  @override
  String get verifyEmailResend => 'Enviar otro código';

  @override
  String get verifyEmailResent => 'Te enviamos un código nuevo';

  @override
  String get verifyEmailResendFailed => 'No pudimos enviar el código';

  @override
  String get verifyEmailWrongPrompt => '¿Escribiste mal el correo?';

  @override
  String get verifyEmailWrongLink => 'Registrarte con otro';

  @override
  String get verifyEmailPendingTitle => 'Falta verificar tu correo';

  @override
  String get verifyEmailPendingBody =>
      'Escribe el código que te enviamos al registrarte o pide uno nuevo.';

  @override
  String get verifyEmailBack => 'Volver a ingresar';

  @override
  String get emailVerifiedTitle => 'Correo verificado';

  @override
  String get emailVerifiedBody => 'Ingresa con tu contraseña para empezar.';

  @override
  String get routeTitle => '¿Cómo usarás MediOps?';

  @override
  String get routeHelp =>
      'Elige lo que te describe; con eso preparamos tu inicio.';

  @override
  String get routeGroupCare => 'Para atenderme';

  @override
  String get routeGroupWork => 'Para trabajar en salud';

  @override
  String get routePatient => 'Paciente';

  @override
  String get routePatientHelp => 'Pedir citas y ver mi expediente';

  @override
  String get routeGuardian => 'Tutor o representante';

  @override
  String get routeGuardianHelp =>
      'Llevar la atención de un menor o de alguien a mi cargo';

  @override
  String get routeDoctor => 'Médico independiente';

  @override
  String get routeDoctorHelp => 'Mi consultorio, mi agenda y mis pacientes';

  @override
  String get routeOrganization => 'Crear una clínica';

  @override
  String get routeOrganizationHelp => 'Registrarla e invitar a su equipo';

  @override
  String get routeInvited => 'Me invitaron a una clínica';

  @override
  String get routeInvitedHelp => 'Unirme con la invitación que recibí';

  @override
  String get routeContinue => 'Continuar';

  @override
  String get routeContinuePatient => 'Continuar como paciente';

  @override
  String get routeContinueGuardian => 'Continuar como tutor';

  @override
  String get routeContinueDoctor => 'Continuar como médico independiente';

  @override
  String get routeContinueOrganization => 'Crear mi clínica';

  @override
  String get routeContinueInvited => 'Buscar mi invitación';

  @override
  String get routePickOne => 'Elige una opción';

  @override
  String get routeErrorTitle => 'No se pudo guardar tu elección';

  @override
  String get signOutAction => 'Cerrar sesión';

  @override
  String get consentTitle => 'Aviso de privacidad';

  @override
  String get consentHelp =>
      'Léelo hasta el final y acéptalo para seguir usando MediOps.';

  @override
  String get consentAccept => 'Aceptar y continuar';

  @override
  String get consentScrollReason => 'Llega al final del aviso para aceptarlo';

  @override
  String get consentSignOut => 'Ahora no, cerrar sesión';

  @override
  String get consentErrorTitle => 'No se pudo aceptar el aviso';

  @override
  String privacyNoticeVersion(String version, String date) {
    return 'Versión $version · vigente desde el $date';
  }

  @override
  String verifyEmailHelp(String email) {
    return 'Enviamos un código de 6 dígitos a $email.';
  }

  @override
  String verifyEmailResendIn(String time) {
    return 'Pide otro en $time';
  }

  @override
  String signedInAs(String email) {
    return 'Entraste como $email.';
  }

  @override
  String get forgotHeading => 'Recupera tu contraseña';

  @override
  String get forgotHelp =>
      'Escribe el correo de tu cuenta y te enviaremos un código para crear una nueva.';

  @override
  String get forgotGoogleNote =>
      'Si siempre entras con Google, tu cuenta no usa contraseña: vuelve y elige «Continuar con Google».';

  @override
  String get forgotRememberedPrompt => '¿La recordaste?';

  @override
  String get forgotBack => 'Volver a Ingresar';

  @override
  String get forgotLimitTitle => 'Pediste varios códigos seguidos';

  @override
  String get forgotLimitBody =>
      'Espera unos minutos antes de pedir otro. Si ya te llegó uno, úsalo.';

  @override
  String get forgotHaveCode => 'Ya tengo un código';

  @override
  String get forgotLimitReason => 'Inténtalo de nuevo en unos minutos';

  @override
  String get forgotErrorTitle => 'No pudimos enviar el código';

  @override
  String get offlineTitle => 'Sin conexión';

  @override
  String get offlineBody => 'Revisa tu internet e inténtalo de nuevo.';

  @override
  String get serverErrorBody =>
      'Algo falló de nuestro lado. Inténtalo de nuevo en unos minutos.';

  @override
  String get resetHeading => 'Crea tu nueva contraseña';

  @override
  String resetHelp(String email) {
    return 'Escribe el código que enviamos a $email y elige una contraseña nueva.';
  }

  @override
  String get resetCodeLabel => 'Código de 6 dígitos';

  @override
  String get resetCodeHelp =>
      'Puedes pegarlo completo. Revisa también el spam.';

  @override
  String get resetCodeWrong =>
      'El código no coincide. Usa el del último correo que te enviamos.';

  @override
  String get resetNewPassword => 'Contraseña nueva';

  @override
  String get resetRepeatPassword => 'Repite la contraseña nueva';

  @override
  String get resetMismatch => 'No coincide con la contraseña nueva';

  @override
  String get resetSave => 'Guardar contraseña';

  @override
  String get resetWrongEmailPrompt => '¿No es tu correo?';

  @override
  String get resetWrongEmailLink => 'Escribir otro';

  @override
  String get resetExpiredTitle => 'El código ya venció';

  @override
  String get resetExpiredBody =>
      'Por seguridad, cada código dura poco tiempo. Pide otro; tu contraseña nueva se queda escrita.';

  @override
  String get resetSendNew => 'Enviar un código nuevo';

  @override
  String get resetLimitTitle => 'Demasiados intentos';

  @override
  String get resetLimitBody =>
      'Por seguridad pausamos los intentos con este correo. Espera unos minutos y vuelve a intentarlo.';

  @override
  String get resetUnknownTitle => 'No hay una cuenta con este correo';

  @override
  String get resetUnknownBody => 'Revisa que esté bien escrito o usa otro.';

  @override
  String get resetErrorTitle => 'No pudimos guardar tu contraseña';

  @override
  String get resetReasonEmpty => 'Escribe el código y tu contraseña nueva';

  @override
  String get resetReasonCode => 'Corrige el código';

  @override
  String get resetReasonExpired => 'Pide un código nuevo';

  @override
  String get resetReasonLimit => 'Espera unos minutos';

  @override
  String get resetReasonRules => 'A la contraseña le falta algo de la lista';

  @override
  String get resetReasonMismatch => 'Las dos contraseñas deben coincidir';

  @override
  String get resetReasonRulesMismatch =>
      'Completa la lista y que las dos coincidan';

  @override
  String get resetCodeSent => 'Te enviamos un código nuevo';

  @override
  String get passwordChangedTitle => 'Listo, tu contraseña cambió';

  @override
  String get passwordChangedBody =>
      'Ingresa con la nueva. Si tienes la verificación en dos pasos, también te pediremos el código.';

  @override
  String get googleLoadingTitle => 'Entrando con Google';

  @override
  String get googleLoadingBody => 'Un momento: estamos confirmando tu cuenta.';

  @override
  String get googleLoadingFoot => 'Esto toma unos segundos';

  @override
  String get googleLinkingTitle => 'Uniendo Google a tu cuenta';

  @override
  String get googleLinkingBody =>
      'Ya tenías una cuenta con este correo. Desde ahora puedes entrar con tu contraseña o con Google.';

  @override
  String get googleLinkingFoot => 'Volviendo a Google para terminar…';

  @override
  String get googleCancelledTitle => 'Ingreso cancelado';

  @override
  String get googleCancelledBody =>
      'Cerraste la ventana de Google antes de elegir una cuenta. No pasó nada: puedes intentarlo otra vez.';

  @override
  String get googleRetry => 'Intentar de nuevo con Google';

  @override
  String get googleWithEmail => 'Ingresar con correo y contraseña';

  @override
  String get googlePendingTitle => 'Falta verificar tu correo';

  @override
  String get googlePendingBody =>
      'Ya hay una cuenta de MediOps con este correo, pero aún no se verifica. Ingresa con tu contraseña: te pediremos el código que te enviamos y después podrás usar Google también.';

  @override
  String get googleWithPassword => 'Ingresar con contraseña';

  @override
  String get googleOtherTitle => 'Usa otra cuenta de Google';

  @override
  String get googleOtherBody =>
      'Google no ha confirmado el correo de esa cuenta, así que no podemos usarla para entrar.';

  @override
  String get googleChooseOther => 'Elegir otra cuenta de Google';

  @override
  String get googleExistsTitle => 'Ya tienes una cuenta con este correo';

  @override
  String get googleExistsBody =>
      'Ingresa con tu correo y contraseña. Si no la recuerdas, puedes crear una nueva.';

  @override
  String get googleDisabledTitle => 'Tu cuenta está desactivada';

  @override
  String get googleDisabledBody =>
      'No puedes entrar con esta cuenta. Escribe a soporte si crees que es un error.';

  @override
  String get googleErrorTitle => 'Algo falló con Google';

  @override
  String get googleErrorBody =>
      'No pudimos confirmar tu cuenta. Inténtalo de nuevo; si sigue pasando, ingresa con tu correo y contraseña.';

  @override
  String get googleOfflineBody =>
      'No pudimos confirmar tu cuenta porque no hay conexión. Revisa tu internet e inténtalo de nuevo.';

  @override
  String get rxVerifyTitle => 'Verificar una receta';

  @override
  String get rxVerifyHelp =>
      'Confirma si una receta fue emitida en MediOps y si sigue vigente.';

  @override
  String get rxVerifyResultHelp => 'Resultado del código que abriste.';

  @override
  String get rxCodeLabel => 'Código de la receta';

  @override
  String get rxCodeHint => 'Por ejemplo, KPT8-JJKR-GJZK';

  @override
  String get rxCodeHelp =>
      'Está al pie de la receta, junto al código QR. Puedes escribirlo con o sin guiones.';

  @override
  String get rxCodeMissing => 'Escribe el código completo';

  @override
  String get rxVerifyButton => 'Verificar';

  @override
  String get rxTryAgain => 'Volver a intentar';

  @override
  String get rxNotFound =>
      'No encontramos una receta con este código. Revisa que esté completo: son 12 letras y números.';

  @override
  String get rxNotFoundHint =>
      'Si el código está bien escrito y no aparece, la receta no se emitió en MediOps. Consulta a quien la firmó.';

  @override
  String get rxOfflineBody =>
      'No pudimos consultar la receta. Revisa tu internet e inténtalo de nuevo.';

  @override
  String get rxErrorTitle => 'No pudimos consultar la receta';

  @override
  String get rxValid => 'Receta vigente';

  @override
  String get rxValidBody => 'Fue emitida en MediOps y no se ha cancelado.';

  @override
  String get rxCancelled => 'Receta cancelada';

  @override
  String get rxCancelledBody =>
      'Quien la emitió la canceló: ya no debe usarse.';

  @override
  String get rxCode => 'Código';

  @override
  String get rxIssued => 'Emitida';

  @override
  String get rxClinic => 'Clínica';

  @override
  String get rxDoctor => 'Médico';

  @override
  String get rxLicense => 'Cédula profesional';

  @override
  String get rxPrivacy =>
      'Por privacidad no mostramos al paciente ni los medicamentos. Compara el código, la fecha y el médico con la receta impresa.';

  @override
  String get rxVerifyOther => 'Verificar otro código';

  @override
  String get rxGoToApp => 'Ingresar a MediOps';

  @override
  String get rxPanelHeadline =>
      'Confirma que una receta fue emitida en MediOps.';

  @override
  String get rxPanelScanTitle => 'Escanea el QR o escribe el código';

  @override
  String get rxPanelScanText => 'Los dos están al pie de la receta impresa.';

  @override
  String get rxPanelStatusTitle => 'Vigente o cancelada';

  @override
  String get rxPanelStatusText =>
      'Te decimos si sigue vigente, cuándo se emitió y quién la firmó.';

  @override
  String get rxPanelPrivacyTitle => 'Sin datos del paciente';

  @override
  String get rxPanelPrivacyText =>
      'Por privacidad, aquí no se muestran el paciente ni los medicamentos.';

  @override
  String get rxPanelDisclaimer =>
      'Las recetas de MediOps son informativas, sin validez oficial.';

  @override
  String get splashLoading => 'Cargando MediOps';

  @override
  String get splashOfflineBody =>
      'Revisa tu internet. Tu sesión sigue guardada en este dispositivo; en cuanto vuelva la conexión, seguimos.';

  @override
  String get splashAutoRetry => 'Lo intentamos solos cada 10 segundos.';
}

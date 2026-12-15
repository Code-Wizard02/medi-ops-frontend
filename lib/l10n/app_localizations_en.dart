// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'MediOps';

  @override
  String get signInTitle => 'Welcome Back';

  @override
  String get signUpTitle => 'Create your account';

  @override
  String get signInSubtitle => 'Welcome Back, Please enter Your details';

  @override
  String get signUpSubtitle =>
      'To book appointments, see your record or care for your patients.';

  @override
  String get signInTab => 'Sign In';

  @override
  String get signUpTab => 'Signup';

  @override
  String get emailLabel => 'Email Address';

  @override
  String get emailHint => 'name@company.com';

  @override
  String get emailErrorEmpty => 'Enter a valid email address';

  @override
  String get fullNameLabel => 'Full name';

  @override
  String get fullNameHint => 'First and last name';

  @override
  String get fullNameErrorEmpty => 'Enter your full name';

  @override
  String get passwordLabel => 'Password';

  @override
  String get passwordHint => '••••••••';

  @override
  String get passwordErrorEmpty => 'Enter your password';

  @override
  String get passwordErrorLength => 'Password must be at least 6 characters';

  @override
  String get continueButton => 'Continue';

  @override
  String get signUpButton => 'Create account';

  @override
  String get registrationSuccess =>
      'Registration successful. Check your email to verify your account.';

  @override
  String get orContinueWith => 'OR CONTINUE WITH';

  @override
  String get forgotPasswordLink => 'Forgot your password?';

  @override
  String get forgotPasswordTitle => 'Reset Password';

  @override
  String get forgotPasswordSubtitle =>
      'Enter your email to receive a recovery code';

  @override
  String get sendCodeButton => 'Send code';

  @override
  String get resetPasswordTitle => 'New Password';

  @override
  String get resetPasswordSubtitle =>
      'Enter the code we sent to your email and your new password';

  @override
  String get codeLabel => 'Verification code';

  @override
  String get codeHint => '123456';

  @override
  String get codeErrorEmpty => 'Enter the code';

  @override
  String get newPasswordLabel => 'New Password';

  @override
  String get resetButton => 'Reset Password';

  @override
  String get resetSuccess =>
      'Password reset successfully. Sign in with your new password.';

  @override
  String get verifyEmailTitle => 'Check your email';

  @override
  String verifyEmailSubtitle(String email) {
    return 'We have sent a code to $email';
  }

  @override
  String get privacyNoticeTitle => 'Privacy Notice';

  @override
  String get privacyNoticeCheckbox => 'I have read and accept the';

  @override
  String get privacyNoticeLink => 'Privacy notice';

  @override
  String get privacyNoticeRequired =>
      'Accept the notice to create your account.';

  @override
  String get signInHeading => 'Sign in to your account';

  @override
  String get signInHelp => 'Use the email you signed up with.';

  @override
  String get signInButton => 'Sign in';

  @override
  String get signInErrorTitle => 'We couldn\'t sign you in';

  @override
  String get emailPlaceholder => 'name@email.com';

  @override
  String get showPassword => 'Show';

  @override
  String get hidePassword => 'Hide';

  @override
  String get orSeparator => 'or';

  @override
  String get continueWithGoogle => 'Continue with Google';

  @override
  String get googleSignInFailedTitle => 'Couldn\'t sign in with Google';

  @override
  String get googleSignInFailedBody => 'Check your connection and try again.';

  @override
  String get firstTimePrompt => 'New to MediOps?';

  @override
  String get createAccountLink => 'Create an account';

  @override
  String get haveAccountPrompt => 'Already have an account?';

  @override
  String get themeDarkAction => 'Dark theme';

  @override
  String get themeLightAction => 'Light theme';

  @override
  String get languageName => 'English';

  @override
  String get mfaTitle => 'Two-step verification';

  @override
  String get mfaCodeLabel => 'Code';

  @override
  String get mfaCodeHelp =>
      'It changes every 30 seconds. You can paste it whole.';

  @override
  String get mfaVerify => 'Verify';

  @override
  String get mfaUseAnotherAccount => 'Use another account';

  @override
  String get mfaErrorTitle => 'That code didn\'t work';

  @override
  String get brandHeadline =>
      'Your practice, your patients and your team in one place.';

  @override
  String get brandAgendaTitle => 'Schedule and appointments';

  @override
  String get brandAgendaText => 'In person and by video, with reminders.';

  @override
  String get brandRecordTitle => 'Shared medical record';

  @override
  String get brandRecordText =>
      'Notes, vital signs and prescriptions with controlled access.';

  @override
  String get brandSecurityTitle => 'Protected data';

  @override
  String get brandSecurityText => 'Every access is recorded in the audit log.';

  @override
  String get brandDisclaimer => 'MediOps does not replace emergency services.';

  @override
  String mfaHelp(String email) {
    return 'Enter the 6-digit code from your authenticator app for $email.';
  }

  @override
  String mfaMissingDigits(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count digits missing',
      one: '1 digit missing',
    );
    return '$_temp0';
  }

  @override
  String get passwordRulesHelp =>
      'At least 8 characters, with uppercase, lowercase and a number.';

  @override
  String get signUpErrorTitle => 'We couldn\'t create your account';

  @override
  String get privacyLoadErrorTitle => 'Couldn\'t load the privacy notice';

  @override
  String get privacyLoadingReason => 'Loading the privacy notice…';

  @override
  String get retry => 'Retry';

  @override
  String get passwordRuleLength => '8 characters or more';

  @override
  String get passwordRuleUpper => 'One uppercase letter';

  @override
  String get passwordRuleLower => 'One lowercase letter';

  @override
  String get passwordRuleNumber => 'One number';

  @override
  String get passwordRulesMissing => 'The password is missing something';

  @override
  String get privacyFullDocument => 'Full document';

  @override
  String get privacyFullDocumentHint => 'PDF · opens in a new tab';

  @override
  String get privacyAcceptNotice => 'Accept the notice';

  @override
  String get privacyContentUnavailable =>
      'The notice text isn\'t available. Open the full document or contact support.';

  @override
  String get closeAction => 'Close';

  @override
  String get codeFieldLabel => '6-digit code';

  @override
  String get codeMissingAll => 'Enter the 6 digits';

  @override
  String get verifyEmailCodeHelp =>
      'You can paste it whole. If you don\'t see it, check your spam folder.';

  @override
  String get verifyEmailButton => 'Verify email';

  @override
  String get verifyEmailResendPrompt => 'Didn\'t get it?';

  @override
  String get verifyEmailResend => 'Send another code';

  @override
  String get verifyEmailResent => 'We sent you a new code';

  @override
  String get verifyEmailResendFailed => 'We couldn\'t send the code';

  @override
  String get verifyEmailWrongPrompt => 'Typed the wrong email?';

  @override
  String get verifyEmailWrongLink => 'Sign up with another';

  @override
  String get verifyEmailPendingTitle => 'Your email isn\'t verified yet';

  @override
  String get verifyEmailPendingBody =>
      'Enter the code we sent when you signed up, or request a new one.';

  @override
  String get verifyEmailBack => 'Back to sign in';

  @override
  String get emailVerifiedTitle => 'Email verified';

  @override
  String get emailVerifiedBody => 'Sign in with your password to get started.';

  @override
  String get routeTitle => 'How will you use MediOps?';

  @override
  String get routeHelp =>
      'Choose what describes you; we\'ll set up your home with it.';

  @override
  String get routeGroupCare => 'To get care';

  @override
  String get routeGroupWork => 'To work in healthcare';

  @override
  String get routePatient => 'Patient';

  @override
  String get routePatientHelp => 'Book appointments and see my record';

  @override
  String get routeGuardian => 'Guardian or representative';

  @override
  String get routeGuardianHelp =>
      'Manage the care of a minor or someone in my charge';

  @override
  String get routeDoctor => 'Independent doctor';

  @override
  String get routeDoctorHelp => 'My practice, my schedule and my patients';

  @override
  String get routeOrganization => 'Create a clinic';

  @override
  String get routeOrganizationHelp => 'Register it and invite its team';

  @override
  String get routeInvited => 'A clinic invited me';

  @override
  String get routeInvitedHelp => 'Join with the invitation I received';

  @override
  String get routeContinue => 'Continue';

  @override
  String get routeContinuePatient => 'Continue as a patient';

  @override
  String get routeContinueGuardian => 'Continue as a guardian';

  @override
  String get routeContinueDoctor => 'Continue as an independent doctor';

  @override
  String get routeContinueOrganization => 'Create my clinic';

  @override
  String get routeContinueInvited => 'Find my invitation';

  @override
  String get routePickOne => 'Choose an option';

  @override
  String get routeErrorTitle => 'We couldn\'t save your choice';

  @override
  String get signOutAction => 'Sign out';

  @override
  String get consentTitle => 'Privacy notice';

  @override
  String get consentHelp =>
      'Read it to the end and accept it to keep using MediOps.';

  @override
  String get consentAccept => 'Accept and continue';

  @override
  String get consentScrollReason => 'Reach the end of the notice to accept it';

  @override
  String get consentSignOut => 'Not now, sign out';

  @override
  String get consentErrorTitle => 'We couldn\'t accept the notice';

  @override
  String privacyNoticeVersion(String version, String date) {
    return 'Version $version · in effect since $date';
  }

  @override
  String verifyEmailHelp(String email) {
    return 'We sent a 6-digit code to $email.';
  }

  @override
  String verifyEmailResendIn(String time) {
    return 'Request another in $time';
  }

  @override
  String signedInAs(String email) {
    return 'Signed in as $email.';
  }

  @override
  String get forgotHeading => 'Recover your password';

  @override
  String get forgotHelp =>
      'Enter your account email and we\'ll send you a code to create a new one.';

  @override
  String get forgotGoogleNote =>
      'If you always sign in with Google, your account has no password: go back and choose “Continue with Google”.';

  @override
  String get forgotRememberedPrompt => 'Remembered it?';

  @override
  String get forgotBack => 'Back to sign in';

  @override
  String get forgotLimitTitle => 'You asked for several codes in a row';

  @override
  String get forgotLimitBody =>
      'Wait a few minutes before asking for another one. If one already arrived, use it.';

  @override
  String get forgotHaveCode => 'I already have a code';

  @override
  String get forgotLimitReason => 'Try again in a few minutes';

  @override
  String get forgotErrorTitle => 'We couldn\'t send the code';

  @override
  String get offlineTitle => 'No connection';

  @override
  String get offlineBody => 'Check your internet and try again.';

  @override
  String get serverErrorBody =>
      'Something went wrong on our side. Try again in a few minutes.';

  @override
  String get resetHeading => 'Create your new password';

  @override
  String resetHelp(String email) {
    return 'Enter the code we sent to $email and choose a new password.';
  }

  @override
  String get resetCodeLabel => '6-digit code';

  @override
  String get resetCodeHelp =>
      'You can paste it whole. Check your spam folder too.';

  @override
  String get resetCodeWrong =>
      'The code doesn\'t match. Use the one from the last email we sent you.';

  @override
  String get resetNewPassword => 'New password';

  @override
  String get resetRepeatPassword => 'Repeat the new password';

  @override
  String get resetMismatch => 'Doesn\'t match the new password';

  @override
  String get resetSave => 'Save password';

  @override
  String get resetWrongEmailPrompt => 'Not your email?';

  @override
  String get resetWrongEmailLink => 'Use another';

  @override
  String get resetExpiredTitle => 'The code expired';

  @override
  String get resetExpiredBody =>
      'For security, each code lasts a short time. Ask for another one; your new password stays typed.';

  @override
  String get resetSendNew => 'Send a new code';

  @override
  String get resetLimitTitle => 'Too many attempts';

  @override
  String get resetLimitBody =>
      'For security we paused attempts with this email. Wait a few minutes and try again.';

  @override
  String get resetUnknownTitle => 'There\'s no account with this email';

  @override
  String get resetUnknownBody =>
      'Check that it\'s spelled right or use another one.';

  @override
  String get resetErrorTitle => 'We couldn\'t save your password';

  @override
  String get resetReasonEmpty => 'Enter the code and your new password';

  @override
  String get resetReasonCode => 'Fix the code';

  @override
  String get resetReasonExpired => 'Ask for a new code';

  @override
  String get resetReasonLimit => 'Wait a few minutes';

  @override
  String get resetReasonRules =>
      'The password is missing something from the list';

  @override
  String get resetReasonMismatch => 'Both passwords must match';

  @override
  String get resetReasonRulesMismatch =>
      'Complete the list and make both match';

  @override
  String get resetCodeSent => 'We sent you a new code';

  @override
  String get passwordChangedTitle => 'Done, your password changed';

  @override
  String get passwordChangedBody =>
      'Sign in with the new one. If you have two-step verification, we\'ll also ask for the code.';

  @override
  String get googleLoadingTitle => 'Signing in with Google';

  @override
  String get googleLoadingBody => 'One moment: we\'re confirming your account.';

  @override
  String get googleLoadingFoot => 'This takes a few seconds';

  @override
  String get googleLinkingTitle => 'Linking Google to your account';

  @override
  String get googleLinkingBody =>
      'You already had an account with this email. From now on you can sign in with your password or with Google.';

  @override
  String get googleLinkingFoot => 'Going back to Google to finish…';

  @override
  String get googleCancelledTitle => 'Sign-in cancelled';

  @override
  String get googleCancelledBody =>
      'You closed the Google window before choosing an account. Nothing happened: you can try again.';

  @override
  String get googleRetry => 'Try again with Google';

  @override
  String get googleWithEmail => 'Sign in with email and password';

  @override
  String get googlePendingTitle => 'Your email isn\'t verified yet';

  @override
  String get googlePendingBody =>
      'There\'s already a MediOps account with this email, but it isn\'t verified yet. Sign in with your password: we\'ll ask for the code we sent you and then you can use Google too.';

  @override
  String get googleWithPassword => 'Sign in with password';

  @override
  String get googleOtherTitle => 'Use another Google account';

  @override
  String get googleOtherBody =>
      'Google hasn\'t confirmed that account\'s email, so we can\'t use it to sign in.';

  @override
  String get googleChooseOther => 'Choose another Google account';

  @override
  String get googleExistsTitle => 'You already have an account with this email';

  @override
  String get googleExistsBody =>
      'Sign in with your email and password. If you don\'t remember it, you can create a new one.';

  @override
  String get googleDisabledTitle => 'Your account is disabled';

  @override
  String get googleDisabledBody =>
      'You can\'t sign in with this account. Contact support if you think it\'s a mistake.';

  @override
  String get googleErrorTitle => 'Something went wrong with Google';

  @override
  String get googleErrorBody =>
      'We couldn\'t confirm your account. Try again; if it keeps happening, sign in with your email and password.';

  @override
  String get googleOfflineBody =>
      'We couldn\'t confirm your account because there\'s no connection. Check your internet and try again.';

  @override
  String get rxVerifyTitle => 'Verify a prescription';

  @override
  String get rxVerifyHelp =>
      'Check whether a prescription was issued in MediOps and is still valid.';

  @override
  String get rxVerifyResultHelp => 'Result for the code you opened.';

  @override
  String get rxCodeLabel => 'Prescription code';

  @override
  String get rxCodeHint => 'For example, KPT8-JJKR-GJZK';

  @override
  String get rxCodeHelp =>
      'It\'s at the bottom of the prescription, next to the QR code. You can type it with or without dashes.';

  @override
  String get rxCodeMissing => 'Enter the whole code';

  @override
  String get rxVerifyButton => 'Verify';

  @override
  String get rxTryAgain => 'Try again';

  @override
  String get rxNotFound =>
      'We couldn\'t find a prescription with this code. Check that it\'s complete: it\'s 12 letters and numbers.';

  @override
  String get rxNotFoundHint =>
      'If the code is spelled right and doesn\'t show up, the prescription wasn\'t issued in MediOps. Ask whoever signed it.';

  @override
  String get rxOfflineBody =>
      'We couldn\'t look up the prescription. Check your internet and try again.';

  @override
  String get rxErrorTitle => 'We couldn\'t look up the prescription';

  @override
  String get rxValid => 'Valid prescription';

  @override
  String get rxValidBody =>
      'It was issued in MediOps and hasn\'t been cancelled.';

  @override
  String get rxCancelled => 'Cancelled prescription';

  @override
  String get rxCancelledBody =>
      'Whoever issued it cancelled it: it must not be used anymore.';

  @override
  String get rxCode => 'Code';

  @override
  String get rxIssued => 'Issued';

  @override
  String get rxClinic => 'Clinic';

  @override
  String get rxDoctor => 'Doctor';

  @override
  String get rxLicense => 'Professional license';

  @override
  String get rxPrivacy =>
      'For privacy we don\'t show the patient or the medications. Compare the code, the date and the doctor with the printed prescription.';

  @override
  String get rxVerifyOther => 'Verify another code';

  @override
  String get rxGoToApp => 'Sign in to MediOps';

  @override
  String get rxPanelHeadline =>
      'Confirm that a prescription was issued in MediOps.';

  @override
  String get rxPanelScanTitle => 'Scan the QR or type the code';

  @override
  String get rxPanelScanText =>
      'Both are at the bottom of the printed prescription.';

  @override
  String get rxPanelStatusTitle => 'Valid or cancelled';

  @override
  String get rxPanelStatusText =>
      'We tell you if it\'s still valid, when it was issued and who signed it.';

  @override
  String get rxPanelPrivacyTitle => 'No patient data';

  @override
  String get rxPanelPrivacyText =>
      'For privacy, the patient and the medications aren\'t shown here.';

  @override
  String get rxPanelDisclaimer =>
      'MediOps prescriptions are informational, with no official validity.';

  @override
  String get splashLoading => 'Loading MediOps';

  @override
  String get splashOfflineBody =>
      'Check your internet. Your session is still saved on this device; as soon as the connection is back, we\'ll continue.';

  @override
  String get splashAutoRetry => 'We retry on our own every 10 seconds.';
}

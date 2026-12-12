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
  String get signUpSubtitle => 'Sign up to start using MediOps.';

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
  String get fullNameHint => 'Dr. Laura Lopez';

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
  String get verifyEmailTitle => 'Verify your email';

  @override
  String verifyEmailSubtitle(String email) {
    return 'We have sent a code to $email';
  }

  @override
  String get privacyNoticeTitle => 'Privacy Notice';

  @override
  String get privacyNoticeCheckbox => 'I have read and accept the';

  @override
  String get privacyNoticeLink => 'Privacy Notice';

  @override
  String get privacyNoticeRequired =>
      'You must accept the privacy notice to continue';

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
}

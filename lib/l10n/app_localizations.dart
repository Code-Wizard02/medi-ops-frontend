import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
  ];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'MediOps'**
  String get appName;

  /// No description provided for @signInTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome Back'**
  String get signInTitle;

  /// No description provided for @signUpTitle.
  ///
  /// In en, this message translates to:
  /// **'Create your account'**
  String get signUpTitle;

  /// No description provided for @signInSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome Back, Please enter Your details'**
  String get signInSubtitle;

  /// No description provided for @signUpSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign up to start using MediOps.'**
  String get signUpSubtitle;

  /// No description provided for @signInTab.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get signInTab;

  /// No description provided for @signUpTab.
  ///
  /// In en, this message translates to:
  /// **'Signup'**
  String get signUpTab;

  /// No description provided for @emailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email Address'**
  String get emailLabel;

  /// No description provided for @emailHint.
  ///
  /// In en, this message translates to:
  /// **'name@company.com'**
  String get emailHint;

  /// No description provided for @emailErrorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address'**
  String get emailErrorEmpty;

  /// No description provided for @fullNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get fullNameLabel;

  /// No description provided for @fullNameHint.
  ///
  /// In en, this message translates to:
  /// **'Dr. Laura Lopez'**
  String get fullNameHint;

  /// No description provided for @fullNameErrorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter your full name'**
  String get fullNameErrorEmpty;

  /// No description provided for @passwordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// No description provided for @passwordHint.
  ///
  /// In en, this message translates to:
  /// **'••••••••'**
  String get passwordHint;

  /// No description provided for @passwordErrorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get passwordErrorEmpty;

  /// No description provided for @passwordErrorLength.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 6 characters'**
  String get passwordErrorLength;

  /// No description provided for @continueButton.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueButton;

  /// No description provided for @signUpButton.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get signUpButton;

  /// No description provided for @registrationSuccess.
  ///
  /// In en, this message translates to:
  /// **'Registration successful. Check your email to verify your account.'**
  String get registrationSuccess;

  /// No description provided for @orContinueWith.
  ///
  /// In en, this message translates to:
  /// **'OR CONTINUE WITH'**
  String get orContinueWith;

  /// No description provided for @forgotPasswordLink.
  ///
  /// In en, this message translates to:
  /// **'Forgot your password?'**
  String get forgotPasswordLink;

  /// No description provided for @forgotPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset Password'**
  String get forgotPasswordTitle;

  /// No description provided for @forgotPasswordSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter your email to receive a recovery code'**
  String get forgotPasswordSubtitle;

  /// No description provided for @sendCodeButton.
  ///
  /// In en, this message translates to:
  /// **'Send code'**
  String get sendCodeButton;

  /// No description provided for @resetPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'New Password'**
  String get resetPasswordTitle;

  /// No description provided for @resetPasswordSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter the code we sent to your email and your new password'**
  String get resetPasswordSubtitle;

  /// No description provided for @codeLabel.
  ///
  /// In en, this message translates to:
  /// **'Verification code'**
  String get codeLabel;

  /// No description provided for @codeHint.
  ///
  /// In en, this message translates to:
  /// **'123456'**
  String get codeHint;

  /// No description provided for @codeErrorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter the code'**
  String get codeErrorEmpty;

  /// No description provided for @newPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'New Password'**
  String get newPasswordLabel;

  /// No description provided for @resetButton.
  ///
  /// In en, this message translates to:
  /// **'Reset Password'**
  String get resetButton;

  /// No description provided for @resetSuccess.
  ///
  /// In en, this message translates to:
  /// **'Password reset successfully. Sign in with your new password.'**
  String get resetSuccess;

  /// No description provided for @verifyEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify your email'**
  String get verifyEmailTitle;

  /// No description provided for @verifyEmailSubtitle.
  ///
  /// In en, this message translates to:
  /// **'We have sent a code to {email}'**
  String verifyEmailSubtitle(String email);

  /// No description provided for @privacyNoticeTitle.
  ///
  /// In en, this message translates to:
  /// **'Privacy Notice'**
  String get privacyNoticeTitle;

  /// No description provided for @privacyNoticeCheckbox.
  ///
  /// In en, this message translates to:
  /// **'I have read and accept the'**
  String get privacyNoticeCheckbox;

  /// No description provided for @privacyNoticeLink.
  ///
  /// In en, this message translates to:
  /// **'Privacy Notice'**
  String get privacyNoticeLink;

  /// No description provided for @privacyNoticeRequired.
  ///
  /// In en, this message translates to:
  /// **'You must accept the privacy notice to continue'**
  String get privacyNoticeRequired;

  /// No description provided for @signInHeading.
  ///
  /// In en, this message translates to:
  /// **'Sign in to your account'**
  String get signInHeading;

  /// No description provided for @signInHelp.
  ///
  /// In en, this message translates to:
  /// **'Use the email you signed up with.'**
  String get signInHelp;

  /// No description provided for @signInButton.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signInButton;

  /// No description provided for @signInErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t sign you in'**
  String get signInErrorTitle;

  /// No description provided for @emailPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'name@email.com'**
  String get emailPlaceholder;

  /// No description provided for @showPassword.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get showPassword;

  /// No description provided for @hidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get hidePassword;

  /// No description provided for @orSeparator.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get orSeparator;

  /// No description provided for @continueWithGoogle.
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get continueWithGoogle;

  /// No description provided for @googleSignInFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t sign in with Google'**
  String get googleSignInFailedTitle;

  /// No description provided for @googleSignInFailedBody.
  ///
  /// In en, this message translates to:
  /// **'Check your connection and try again.'**
  String get googleSignInFailedBody;

  /// No description provided for @firstTimePrompt.
  ///
  /// In en, this message translates to:
  /// **'New to MediOps?'**
  String get firstTimePrompt;

  /// No description provided for @createAccountLink.
  ///
  /// In en, this message translates to:
  /// **'Create an account'**
  String get createAccountLink;

  /// No description provided for @haveAccountPrompt.
  ///
  /// In en, this message translates to:
  /// **'Already have an account?'**
  String get haveAccountPrompt;

  /// No description provided for @themeDarkAction.
  ///
  /// In en, this message translates to:
  /// **'Dark theme'**
  String get themeDarkAction;

  /// No description provided for @themeLightAction.
  ///
  /// In en, this message translates to:
  /// **'Light theme'**
  String get themeLightAction;

  /// No description provided for @languageName.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageName;

  /// No description provided for @mfaTitle.
  ///
  /// In en, this message translates to:
  /// **'Two-step verification'**
  String get mfaTitle;

  /// No description provided for @mfaCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get mfaCodeLabel;

  /// No description provided for @mfaCodeHelp.
  ///
  /// In en, this message translates to:
  /// **'It changes every 30 seconds. You can paste it whole.'**
  String get mfaCodeHelp;

  /// No description provided for @mfaVerify.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get mfaVerify;

  /// No description provided for @mfaUseAnotherAccount.
  ///
  /// In en, this message translates to:
  /// **'Use another account'**
  String get mfaUseAnotherAccount;

  /// No description provided for @mfaErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'That code didn\'t work'**
  String get mfaErrorTitle;

  /// No description provided for @brandHeadline.
  ///
  /// In en, this message translates to:
  /// **'Your practice, your patients and your team in one place.'**
  String get brandHeadline;

  /// No description provided for @brandAgendaTitle.
  ///
  /// In en, this message translates to:
  /// **'Schedule and appointments'**
  String get brandAgendaTitle;

  /// No description provided for @brandAgendaText.
  ///
  /// In en, this message translates to:
  /// **'In person and by video, with reminders.'**
  String get brandAgendaText;

  /// No description provided for @brandRecordTitle.
  ///
  /// In en, this message translates to:
  /// **'Shared medical record'**
  String get brandRecordTitle;

  /// No description provided for @brandRecordText.
  ///
  /// In en, this message translates to:
  /// **'Notes, vital signs and prescriptions with controlled access.'**
  String get brandRecordText;

  /// No description provided for @brandSecurityTitle.
  ///
  /// In en, this message translates to:
  /// **'Protected data'**
  String get brandSecurityTitle;

  /// No description provided for @brandSecurityText.
  ///
  /// In en, this message translates to:
  /// **'Every access is recorded in the audit log.'**
  String get brandSecurityText;

  /// No description provided for @brandDisclaimer.
  ///
  /// In en, this message translates to:
  /// **'MediOps does not replace emergency services.'**
  String get brandDisclaimer;

  /// No description provided for @mfaHelp.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code from your authenticator app for {email}.'**
  String mfaHelp(String email);

  /// No description provided for @mfaMissingDigits.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 digit missing} other{{count} digits missing}}'**
  String mfaMissingDigits(int count);

  /// No description provided for @passwordRulesHelp.
  ///
  /// In en, this message translates to:
  /// **'At least 8 characters, with uppercase, lowercase and a number.'**
  String get passwordRulesHelp;

  /// No description provided for @signUpErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t create your account'**
  String get signUpErrorTitle;

  /// No description provided for @privacyLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the privacy notice'**
  String get privacyLoadErrorTitle;

  /// No description provided for @privacyLoadingReason.
  ///
  /// In en, this message translates to:
  /// **'Loading the privacy notice…'**
  String get privacyLoadingReason;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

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
  /// **'To book appointments, see your record or care for your patients.'**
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
  /// **'First and last name'**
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
  /// **'Check your email'**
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
  /// **'Privacy notice'**
  String get privacyNoticeLink;

  /// No description provided for @privacyNoticeRequired.
  ///
  /// In en, this message translates to:
  /// **'Accept the notice to create your account.'**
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

  /// No description provided for @passwordRuleLength.
  ///
  /// In en, this message translates to:
  /// **'8 characters or more'**
  String get passwordRuleLength;

  /// No description provided for @passwordRuleUpper.
  ///
  /// In en, this message translates to:
  /// **'One uppercase letter'**
  String get passwordRuleUpper;

  /// No description provided for @passwordRuleLower.
  ///
  /// In en, this message translates to:
  /// **'One lowercase letter'**
  String get passwordRuleLower;

  /// No description provided for @passwordRuleNumber.
  ///
  /// In en, this message translates to:
  /// **'One number'**
  String get passwordRuleNumber;

  /// No description provided for @passwordRulesMissing.
  ///
  /// In en, this message translates to:
  /// **'The password is missing something'**
  String get passwordRulesMissing;

  /// No description provided for @privacyFullDocument.
  ///
  /// In en, this message translates to:
  /// **'Full document'**
  String get privacyFullDocument;

  /// No description provided for @privacyFullDocumentHint.
  ///
  /// In en, this message translates to:
  /// **'PDF · opens in a new tab'**
  String get privacyFullDocumentHint;

  /// No description provided for @privacyAcceptNotice.
  ///
  /// In en, this message translates to:
  /// **'Accept the notice'**
  String get privacyAcceptNotice;

  /// No description provided for @privacyContentUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The notice text isn\'t available. Open the full document or contact support.'**
  String get privacyContentUnavailable;

  /// No description provided for @closeAction.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeAction;

  /// No description provided for @codeFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'6-digit code'**
  String get codeFieldLabel;

  /// No description provided for @codeMissingAll.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6 digits'**
  String get codeMissingAll;

  /// No description provided for @verifyEmailCodeHelp.
  ///
  /// In en, this message translates to:
  /// **'You can paste it whole. If you don\'t see it, check your spam folder.'**
  String get verifyEmailCodeHelp;

  /// No description provided for @verifyEmailButton.
  ///
  /// In en, this message translates to:
  /// **'Verify email'**
  String get verifyEmailButton;

  /// No description provided for @verifyEmailResendPrompt.
  ///
  /// In en, this message translates to:
  /// **'Didn\'t get it?'**
  String get verifyEmailResendPrompt;

  /// No description provided for @verifyEmailResend.
  ///
  /// In en, this message translates to:
  /// **'Send another code'**
  String get verifyEmailResend;

  /// No description provided for @verifyEmailResent.
  ///
  /// In en, this message translates to:
  /// **'We sent you a new code'**
  String get verifyEmailResent;

  /// No description provided for @verifyEmailResendFailed.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t send the code'**
  String get verifyEmailResendFailed;

  /// No description provided for @verifyEmailWrongPrompt.
  ///
  /// In en, this message translates to:
  /// **'Typed the wrong email?'**
  String get verifyEmailWrongPrompt;

  /// No description provided for @verifyEmailWrongLink.
  ///
  /// In en, this message translates to:
  /// **'Sign up with another'**
  String get verifyEmailWrongLink;

  /// No description provided for @verifyEmailPendingTitle.
  ///
  /// In en, this message translates to:
  /// **'Your email isn\'t verified yet'**
  String get verifyEmailPendingTitle;

  /// No description provided for @verifyEmailPendingBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the code we sent when you signed up, or request a new one.'**
  String get verifyEmailPendingBody;

  /// No description provided for @verifyEmailBack.
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get verifyEmailBack;

  /// No description provided for @emailVerifiedTitle.
  ///
  /// In en, this message translates to:
  /// **'Email verified'**
  String get emailVerifiedTitle;

  /// No description provided for @emailVerifiedBody.
  ///
  /// In en, this message translates to:
  /// **'Sign in with your password to get started.'**
  String get emailVerifiedBody;

  /// No description provided for @routeTitle.
  ///
  /// In en, this message translates to:
  /// **'How will you use MediOps?'**
  String get routeTitle;

  /// No description provided for @routeHelp.
  ///
  /// In en, this message translates to:
  /// **'Choose what describes you; we\'ll set up your home with it.'**
  String get routeHelp;

  /// No description provided for @routeGroupCare.
  ///
  /// In en, this message translates to:
  /// **'To get care'**
  String get routeGroupCare;

  /// No description provided for @routeGroupWork.
  ///
  /// In en, this message translates to:
  /// **'To work in healthcare'**
  String get routeGroupWork;

  /// No description provided for @routePatient.
  ///
  /// In en, this message translates to:
  /// **'Patient'**
  String get routePatient;

  /// No description provided for @routePatientHelp.
  ///
  /// In en, this message translates to:
  /// **'Book appointments and see my record'**
  String get routePatientHelp;

  /// No description provided for @routeGuardian.
  ///
  /// In en, this message translates to:
  /// **'Guardian or representative'**
  String get routeGuardian;

  /// No description provided for @routeGuardianHelp.
  ///
  /// In en, this message translates to:
  /// **'Manage the care of a minor or someone in my charge'**
  String get routeGuardianHelp;

  /// No description provided for @routeDoctor.
  ///
  /// In en, this message translates to:
  /// **'Independent doctor'**
  String get routeDoctor;

  /// No description provided for @routeDoctorHelp.
  ///
  /// In en, this message translates to:
  /// **'My practice, my schedule and my patients'**
  String get routeDoctorHelp;

  /// No description provided for @routeOrganization.
  ///
  /// In en, this message translates to:
  /// **'Create a clinic'**
  String get routeOrganization;

  /// No description provided for @routeOrganizationHelp.
  ///
  /// In en, this message translates to:
  /// **'Register it and invite its team'**
  String get routeOrganizationHelp;

  /// No description provided for @routeInvited.
  ///
  /// In en, this message translates to:
  /// **'A clinic invited me'**
  String get routeInvited;

  /// No description provided for @routeInvitedHelp.
  ///
  /// In en, this message translates to:
  /// **'Join with the invitation I received'**
  String get routeInvitedHelp;

  /// No description provided for @routeContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get routeContinue;

  /// No description provided for @routeContinuePatient.
  ///
  /// In en, this message translates to:
  /// **'Continue as a patient'**
  String get routeContinuePatient;

  /// No description provided for @routeContinueGuardian.
  ///
  /// In en, this message translates to:
  /// **'Continue as a guardian'**
  String get routeContinueGuardian;

  /// No description provided for @routeContinueDoctor.
  ///
  /// In en, this message translates to:
  /// **'Continue as an independent doctor'**
  String get routeContinueDoctor;

  /// No description provided for @routeContinueOrganization.
  ///
  /// In en, this message translates to:
  /// **'Create my clinic'**
  String get routeContinueOrganization;

  /// No description provided for @routeContinueInvited.
  ///
  /// In en, this message translates to:
  /// **'Find my invitation'**
  String get routeContinueInvited;

  /// No description provided for @routePickOne.
  ///
  /// In en, this message translates to:
  /// **'Choose an option'**
  String get routePickOne;

  /// No description provided for @routeErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t save your choice'**
  String get routeErrorTitle;

  /// No description provided for @signOutAction.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOutAction;

  /// No description provided for @consentTitle.
  ///
  /// In en, this message translates to:
  /// **'Privacy notice'**
  String get consentTitle;

  /// No description provided for @consentHelp.
  ///
  /// In en, this message translates to:
  /// **'Read it to the end and accept it to keep using MediOps.'**
  String get consentHelp;

  /// No description provided for @consentAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept and continue'**
  String get consentAccept;

  /// No description provided for @consentScrollReason.
  ///
  /// In en, this message translates to:
  /// **'Reach the end of the notice to accept it'**
  String get consentScrollReason;

  /// No description provided for @consentSignOut.
  ///
  /// In en, this message translates to:
  /// **'Not now, sign out'**
  String get consentSignOut;

  /// No description provided for @consentErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t accept the notice'**
  String get consentErrorTitle;

  /// No description provided for @privacyNoticeVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version} · in effect since {date}'**
  String privacyNoticeVersion(String version, String date);

  /// No description provided for @verifyEmailHelp.
  ///
  /// In en, this message translates to:
  /// **'We sent a 6-digit code to {email}.'**
  String verifyEmailHelp(String email);

  /// No description provided for @verifyEmailResendIn.
  ///
  /// In en, this message translates to:
  /// **'Request another in {time}'**
  String verifyEmailResendIn(String time);

  /// No description provided for @signedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {email}.'**
  String signedInAs(String email);

  /// No description provided for @forgotHeading.
  ///
  /// In en, this message translates to:
  /// **'Recover your password'**
  String get forgotHeading;

  /// No description provided for @forgotHelp.
  ///
  /// In en, this message translates to:
  /// **'Enter your account email and we\'ll send you a code to create a new one.'**
  String get forgotHelp;

  /// No description provided for @forgotGoogleNote.
  ///
  /// In en, this message translates to:
  /// **'If you always sign in with Google, your account has no password: go back and choose “Continue with Google”.'**
  String get forgotGoogleNote;

  /// No description provided for @forgotRememberedPrompt.
  ///
  /// In en, this message translates to:
  /// **'Remembered it?'**
  String get forgotRememberedPrompt;

  /// No description provided for @forgotBack.
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get forgotBack;

  /// No description provided for @forgotLimitTitle.
  ///
  /// In en, this message translates to:
  /// **'You asked for several codes in a row'**
  String get forgotLimitTitle;

  /// No description provided for @forgotLimitBody.
  ///
  /// In en, this message translates to:
  /// **'Wait a few minutes before asking for another one. If one already arrived, use it.'**
  String get forgotLimitBody;

  /// No description provided for @forgotHaveCode.
  ///
  /// In en, this message translates to:
  /// **'I already have a code'**
  String get forgotHaveCode;

  /// No description provided for @forgotLimitReason.
  ///
  /// In en, this message translates to:
  /// **'Try again in a few minutes'**
  String get forgotLimitReason;

  /// No description provided for @forgotErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t send the code'**
  String get forgotErrorTitle;

  /// No description provided for @offlineTitle.
  ///
  /// In en, this message translates to:
  /// **'No connection'**
  String get offlineTitle;

  /// No description provided for @offlineBody.
  ///
  /// In en, this message translates to:
  /// **'Check your internet and try again.'**
  String get offlineBody;

  /// No description provided for @serverErrorBody.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong on our side. Try again in a few minutes.'**
  String get serverErrorBody;

  /// No description provided for @resetHeading.
  ///
  /// In en, this message translates to:
  /// **'Create your new password'**
  String get resetHeading;

  /// No description provided for @resetHelp.
  ///
  /// In en, this message translates to:
  /// **'Enter the code we sent to {email} and choose a new password.'**
  String resetHelp(String email);

  /// No description provided for @resetCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'6-digit code'**
  String get resetCodeLabel;

  /// No description provided for @resetCodeHelp.
  ///
  /// In en, this message translates to:
  /// **'You can paste it whole. Check your spam folder too.'**
  String get resetCodeHelp;

  /// No description provided for @resetCodeWrong.
  ///
  /// In en, this message translates to:
  /// **'The code doesn\'t match. Use the one from the last email we sent you.'**
  String get resetCodeWrong;

  /// No description provided for @resetNewPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get resetNewPassword;

  /// No description provided for @resetRepeatPassword.
  ///
  /// In en, this message translates to:
  /// **'Repeat the new password'**
  String get resetRepeatPassword;

  /// No description provided for @resetMismatch.
  ///
  /// In en, this message translates to:
  /// **'Doesn\'t match the new password'**
  String get resetMismatch;

  /// No description provided for @resetSave.
  ///
  /// In en, this message translates to:
  /// **'Save password'**
  String get resetSave;

  /// No description provided for @resetWrongEmailPrompt.
  ///
  /// In en, this message translates to:
  /// **'Not your email?'**
  String get resetWrongEmailPrompt;

  /// No description provided for @resetWrongEmailLink.
  ///
  /// In en, this message translates to:
  /// **'Use another'**
  String get resetWrongEmailLink;

  /// No description provided for @resetExpiredTitle.
  ///
  /// In en, this message translates to:
  /// **'The code expired'**
  String get resetExpiredTitle;

  /// No description provided for @resetExpiredBody.
  ///
  /// In en, this message translates to:
  /// **'For security, each code lasts a short time. Ask for another one; your new password stays typed.'**
  String get resetExpiredBody;

  /// No description provided for @resetSendNew.
  ///
  /// In en, this message translates to:
  /// **'Send a new code'**
  String get resetSendNew;

  /// No description provided for @resetLimitTitle.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts'**
  String get resetLimitTitle;

  /// No description provided for @resetLimitBody.
  ///
  /// In en, this message translates to:
  /// **'For security we paused attempts with this email. Wait a few minutes and try again.'**
  String get resetLimitBody;

  /// No description provided for @resetUnknownTitle.
  ///
  /// In en, this message translates to:
  /// **'There\'s no account with this email'**
  String get resetUnknownTitle;

  /// No description provided for @resetUnknownBody.
  ///
  /// In en, this message translates to:
  /// **'Check that it\'s spelled right or use another one.'**
  String get resetUnknownBody;

  /// No description provided for @resetErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t save your password'**
  String get resetErrorTitle;

  /// No description provided for @resetReasonEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter the code and your new password'**
  String get resetReasonEmpty;

  /// No description provided for @resetReasonCode.
  ///
  /// In en, this message translates to:
  /// **'Fix the code'**
  String get resetReasonCode;

  /// No description provided for @resetReasonExpired.
  ///
  /// In en, this message translates to:
  /// **'Ask for a new code'**
  String get resetReasonExpired;

  /// No description provided for @resetReasonLimit.
  ///
  /// In en, this message translates to:
  /// **'Wait a few minutes'**
  String get resetReasonLimit;

  /// No description provided for @resetReasonRules.
  ///
  /// In en, this message translates to:
  /// **'The password is missing something from the list'**
  String get resetReasonRules;

  /// No description provided for @resetReasonMismatch.
  ///
  /// In en, this message translates to:
  /// **'Both passwords must match'**
  String get resetReasonMismatch;

  /// No description provided for @resetReasonRulesMismatch.
  ///
  /// In en, this message translates to:
  /// **'Complete the list and make both match'**
  String get resetReasonRulesMismatch;

  /// No description provided for @resetCodeSent.
  ///
  /// In en, this message translates to:
  /// **'We sent you a new code'**
  String get resetCodeSent;

  /// No description provided for @passwordChangedTitle.
  ///
  /// In en, this message translates to:
  /// **'Done, your password changed'**
  String get passwordChangedTitle;

  /// No description provided for @passwordChangedBody.
  ///
  /// In en, this message translates to:
  /// **'Sign in with the new one. If you have two-step verification, we\'ll also ask for the code.'**
  String get passwordChangedBody;

  /// No description provided for @googleLoadingTitle.
  ///
  /// In en, this message translates to:
  /// **'Signing in with Google'**
  String get googleLoadingTitle;

  /// No description provided for @googleLoadingBody.
  ///
  /// In en, this message translates to:
  /// **'One moment: we\'re confirming your account.'**
  String get googleLoadingBody;

  /// No description provided for @googleLoadingFoot.
  ///
  /// In en, this message translates to:
  /// **'This takes a few seconds'**
  String get googleLoadingFoot;

  /// No description provided for @googleLinkingTitle.
  ///
  /// In en, this message translates to:
  /// **'Linking Google to your account'**
  String get googleLinkingTitle;

  /// No description provided for @googleLinkingBody.
  ///
  /// In en, this message translates to:
  /// **'You already had an account with this email. From now on you can sign in with your password or with Google.'**
  String get googleLinkingBody;

  /// No description provided for @googleLinkingFoot.
  ///
  /// In en, this message translates to:
  /// **'Going back to Google to finish…'**
  String get googleLinkingFoot;

  /// No description provided for @googleCancelledTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign-in cancelled'**
  String get googleCancelledTitle;

  /// No description provided for @googleCancelledBody.
  ///
  /// In en, this message translates to:
  /// **'You closed the Google window before choosing an account. Nothing happened: you can try again.'**
  String get googleCancelledBody;

  /// No description provided for @googleRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again with Google'**
  String get googleRetry;

  /// No description provided for @googleWithEmail.
  ///
  /// In en, this message translates to:
  /// **'Sign in with email and password'**
  String get googleWithEmail;

  /// No description provided for @googlePendingTitle.
  ///
  /// In en, this message translates to:
  /// **'Your email isn\'t verified yet'**
  String get googlePendingTitle;

  /// No description provided for @googlePendingBody.
  ///
  /// In en, this message translates to:
  /// **'There\'s already a MediOps account with this email, but it isn\'t verified yet. Sign in with your password: we\'ll ask for the code we sent you and then you can use Google too.'**
  String get googlePendingBody;

  /// No description provided for @googleWithPassword.
  ///
  /// In en, this message translates to:
  /// **'Sign in with password'**
  String get googleWithPassword;

  /// No description provided for @googleOtherTitle.
  ///
  /// In en, this message translates to:
  /// **'Use another Google account'**
  String get googleOtherTitle;

  /// No description provided for @googleOtherBody.
  ///
  /// In en, this message translates to:
  /// **'Google hasn\'t confirmed that account\'s email, so we can\'t use it to sign in.'**
  String get googleOtherBody;

  /// No description provided for @googleChooseOther.
  ///
  /// In en, this message translates to:
  /// **'Choose another Google account'**
  String get googleChooseOther;

  /// No description provided for @googleExistsTitle.
  ///
  /// In en, this message translates to:
  /// **'You already have an account with this email'**
  String get googleExistsTitle;

  /// No description provided for @googleExistsBody.
  ///
  /// In en, this message translates to:
  /// **'Sign in with your email and password. If you don\'t remember it, you can create a new one.'**
  String get googleExistsBody;

  /// No description provided for @googleDisabledTitle.
  ///
  /// In en, this message translates to:
  /// **'Your account is disabled'**
  String get googleDisabledTitle;

  /// No description provided for @googleDisabledBody.
  ///
  /// In en, this message translates to:
  /// **'You can\'t sign in with this account. Contact support if you think it\'s a mistake.'**
  String get googleDisabledBody;

  /// No description provided for @googleErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong with Google'**
  String get googleErrorTitle;

  /// No description provided for @googleErrorBody.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t confirm your account. Try again; if it keeps happening, sign in with your email and password.'**
  String get googleErrorBody;

  /// No description provided for @googleOfflineBody.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t confirm your account because there\'s no connection. Check your internet and try again.'**
  String get googleOfflineBody;

  /// No description provided for @rxVerifyTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify a prescription'**
  String get rxVerifyTitle;

  /// No description provided for @rxVerifyHelp.
  ///
  /// In en, this message translates to:
  /// **'Check whether a prescription was issued in MediOps and is still valid.'**
  String get rxVerifyHelp;

  /// No description provided for @rxVerifyResultHelp.
  ///
  /// In en, this message translates to:
  /// **'Result for the code you opened.'**
  String get rxVerifyResultHelp;

  /// No description provided for @rxCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Prescription code'**
  String get rxCodeLabel;

  /// No description provided for @rxCodeHint.
  ///
  /// In en, this message translates to:
  /// **'For example, KPT8-JJKR-GJZK'**
  String get rxCodeHint;

  /// No description provided for @rxCodeHelp.
  ///
  /// In en, this message translates to:
  /// **'It\'s at the bottom of the prescription, next to the QR code. You can type it with or without dashes.'**
  String get rxCodeHelp;

  /// No description provided for @rxCodeMissing.
  ///
  /// In en, this message translates to:
  /// **'Enter the whole code'**
  String get rxCodeMissing;

  /// No description provided for @rxVerifyButton.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get rxVerifyButton;

  /// No description provided for @rxTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get rxTryAgain;

  /// No description provided for @rxNotFound.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t find a prescription with this code. Check that it\'s complete: it\'s 12 letters and numbers.'**
  String get rxNotFound;

  /// No description provided for @rxNotFoundHint.
  ///
  /// In en, this message translates to:
  /// **'If the code is spelled right and doesn\'t show up, the prescription wasn\'t issued in MediOps. Ask whoever signed it.'**
  String get rxNotFoundHint;

  /// No description provided for @rxOfflineBody.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t look up the prescription. Check your internet and try again.'**
  String get rxOfflineBody;

  /// No description provided for @rxErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t look up the prescription'**
  String get rxErrorTitle;

  /// No description provided for @rxValid.
  ///
  /// In en, this message translates to:
  /// **'Valid prescription'**
  String get rxValid;

  /// No description provided for @rxValidBody.
  ///
  /// In en, this message translates to:
  /// **'It was issued in MediOps and hasn\'t been cancelled.'**
  String get rxValidBody;

  /// No description provided for @rxCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled prescription'**
  String get rxCancelled;

  /// No description provided for @rxCancelledBody.
  ///
  /// In en, this message translates to:
  /// **'Whoever issued it cancelled it: it must not be used anymore.'**
  String get rxCancelledBody;

  /// No description provided for @rxCode.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get rxCode;

  /// No description provided for @rxIssued.
  ///
  /// In en, this message translates to:
  /// **'Issued'**
  String get rxIssued;

  /// No description provided for @rxClinic.
  ///
  /// In en, this message translates to:
  /// **'Clinic'**
  String get rxClinic;

  /// No description provided for @rxDoctor.
  ///
  /// In en, this message translates to:
  /// **'Doctor'**
  String get rxDoctor;

  /// No description provided for @rxLicense.
  ///
  /// In en, this message translates to:
  /// **'Professional license'**
  String get rxLicense;

  /// No description provided for @rxPrivacy.
  ///
  /// In en, this message translates to:
  /// **'For privacy we don\'t show the patient or the medications. Compare the code, the date and the doctor with the printed prescription.'**
  String get rxPrivacy;

  /// No description provided for @rxVerifyOther.
  ///
  /// In en, this message translates to:
  /// **'Verify another code'**
  String get rxVerifyOther;

  /// No description provided for @rxGoToApp.
  ///
  /// In en, this message translates to:
  /// **'Sign in to MediOps'**
  String get rxGoToApp;

  /// No description provided for @rxPanelHeadline.
  ///
  /// In en, this message translates to:
  /// **'Confirm that a prescription was issued in MediOps.'**
  String get rxPanelHeadline;

  /// No description provided for @rxPanelScanTitle.
  ///
  /// In en, this message translates to:
  /// **'Scan the QR or type the code'**
  String get rxPanelScanTitle;

  /// No description provided for @rxPanelScanText.
  ///
  /// In en, this message translates to:
  /// **'Both are at the bottom of the printed prescription.'**
  String get rxPanelScanText;

  /// No description provided for @rxPanelStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Valid or cancelled'**
  String get rxPanelStatusTitle;

  /// No description provided for @rxPanelStatusText.
  ///
  /// In en, this message translates to:
  /// **'We tell you if it\'s still valid, when it was issued and who signed it.'**
  String get rxPanelStatusText;

  /// No description provided for @rxPanelPrivacyTitle.
  ///
  /// In en, this message translates to:
  /// **'No patient data'**
  String get rxPanelPrivacyTitle;

  /// No description provided for @rxPanelPrivacyText.
  ///
  /// In en, this message translates to:
  /// **'For privacy, the patient and the medications aren\'t shown here.'**
  String get rxPanelPrivacyText;

  /// No description provided for @rxPanelDisclaimer.
  ///
  /// In en, this message translates to:
  /// **'MediOps prescriptions are informational, with no official validity.'**
  String get rxPanelDisclaimer;

  /// No description provided for @splashLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading MediOps'**
  String get splashLoading;

  /// No description provided for @splashOfflineBody.
  ///
  /// In en, this message translates to:
  /// **'Check your internet. Your session is still saved on this device; as soon as the connection is back, we\'ll continue.'**
  String get splashOfflineBody;

  /// No description provided for @splashAutoRetry.
  ///
  /// In en, this message translates to:
  /// **'We retry on our own every 10 seconds.'**
  String get splashAutoRetry;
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

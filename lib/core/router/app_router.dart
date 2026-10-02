import 'package:go_router/go_router.dart';

import '../../app/di/service_locator.dart';
import '../../features/auth/presentation/cubits/auth_cubit.dart';
import '../../features/auth/presentation/cubits/auth_state.dart';
import '../../features/auth/presentation/pages/forgot_password_page.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/auth/presentation/pages/reset_password_page.dart';
import '../../features/auth/presentation/pages/verify_email_page.dart';
import '../../features/doctors/presentation/pages/independent_doctor_page.dart';
import '../../features/doctors/presentation/pages/request_membership_page.dart';
import '../../features/home/presentation/pages/home_page.dart';
import '../../features/invitations/presentation/pages/accept_invitation_page.dart';
import '../../features/invitations/presentation/pages/invitation_resolution_page.dart';
import '../../features/onboarding/presentation/pages/route_selection_page.dart';
import '../../features/organizations/presentation/pages/create_organization_page.dart';
import '../../features/privacy/presentation/pages/privacy_consent_page.dart';
import 'go_router_refresh_stream.dart';

final AuthCubit _authCubit = serviceLocator<AuthCubit>();

final appRouter = GoRouter(
  initialLocation: '/',
  refreshListenable: GoRouterRefreshStream(_authCubit.stream),
  redirect: (context, state) {
    final authState = _authCubit.state;
    final isLoggedIn = authState is Authenticated;
    final isPrivacyPending = authState is PrivacyConsentRequired;
    final isOnboardingPending = authState is OnboardingRequired;
    final isPublicRoute = [
          '/',
          '/forgot-password',
          '/reset-password',
          '/verify-email',
        ].contains(state.matchedLocation) ||
        state.matchedLocation.startsWith('/invitaciones/');

    if (isPrivacyPending && state.matchedLocation != '/privacy-consent') {
      return '/privacy-consent';
    }

    if (isOnboardingPending &&
        !state.matchedLocation.startsWith('/onboarding')) {
      return '/onboarding/route-selection';
    }

    if (!isLoggedIn &&
        !isPublicRoute &&
        !isPrivacyPending &&
        !isOnboardingPending) return '/';
    
    if (isLoggedIn) {
      if (state.matchedLocation == '/' ||
          state.matchedLocation == '/privacy-consent' ||
          state.matchedLocation.startsWith('/onboarding')) {
        return '/home';
      }
    }
    
    return null;
  },
  routes: [
    GoRoute(
      path: '/privacy-consent',
      builder: (context, state) => const PrivacyConsentPage(),
    ),
    GoRoute(
      path: '/onboarding/route-selection',
      builder: (context, state) => const RouteSelectionPage(),
    ),
    GoRoute(
      path: '/',
      builder: (context, state) => const LoginPage(),
    ),
    GoRoute(
      path: '/forgot-password',
      builder: (context, state) => const ForgotPasswordPage(),
    ),
    GoRoute(
      path: '/reset-password',
      builder: (context, state) {
        final email = state.extra as String? ?? '';
        return ResetPasswordPage(email: email);
      },
    ),
    GoRoute(
      path: '/verify-email',
      builder: (context, state) {
        final email = state.extra as String? ?? '';
        return VerifyEmailPage(email: email);
      },
    ),
    GoRoute(
      path: '/home',
      builder: (context, state) => const HomePage(),
    ),
    GoRoute(
      path: '/onboarding/independent-doctor',
      builder: (context, state) => const IndependentDoctorPage(),
    ),
    GoRoute(
      path: '/onboarding/request-membership',
      builder: (context, state) => const RequestMembershipPage(),
    ),
    GoRoute(
      path: '/onboarding/create-organization',
      builder: (context, state) => const CreateOrganizationPage(),
    ),
    GoRoute(
      path: '/onboarding/accept-invitation',
      builder: (context, state) => const AcceptInvitationPage(),
    ),
    GoRoute(
      path: '/invitaciones/:token',
      builder: (context, state) {
        final token = state.pathParameters['token']!;
        return InvitationResolutionPage(token: token);
      },
    ),
  ],
);
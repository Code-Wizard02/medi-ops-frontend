import 'package:flutter/foundation.dart' show ValueKey;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../app/di/service_locator.dart';
import '../../features/auth/infrastructure/federated/google_sign_in_service.dart';
import '../../features/auth/presentation/cubits/auth_cubit.dart';
import '../../features/auth/presentation/pages/auth_callback_page.dart';
import '../../features/auth/presentation/cubits/auth_state.dart';
import '../../features/auth/presentation/pages/forgot_password_page.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/auth/presentation/pages/mfa_security_page.dart';
import '../../features/auth/presentation/pages/reset_password_page.dart';
import '../../features/auth/presentation/pages/verify_email_page.dart';
import '../../features/clinical/presentation/pages/access_inbox_page.dart';
import '../../features/clinical/presentation/pages/my_patients_page.dart';
import '../../features/clinical/presentation/pages/represented_clinical_page.dart';
import '../../features/doctors/presentation/pages/independent_doctor_page.dart';
import '../../features/home/presentation/pages/home_page.dart';
import '../../features/invitations/presentation/pages/accept_invitation_page.dart';
import '../../features/invitations/presentation/pages/invitation_resolution_page.dart';
import '../../features/invitations/presentation/pages/my_invitations_page.dart';
import '../../features/memberships/presentation/cubits/members_cubit.dart';
import '../../features/memberships/presentation/pages/memberships_page.dart';
import '../../features/onboarding/presentation/pages/route_selection_page.dart';
import '../../features/organizations/presentation/pages/create_organization_page.dart';
import '../../features/patients/domain/patient_models.dart' show Guardian;
import '../../features/patients/presentation/pages/my_data_page.dart';
import '../../features/patients/presentation/pages/my_patient_page.dart';
import '../../features/patients/presentation/pages/org_directory_page.dart';
import '../../features/patients/presentation/pages/patient_detail_page.dart';
import '../../features/patients/presentation/pages/patient_join_requests_page.dart';
import '../../features/patients/presentation/pages/patients_page.dart';
import '../../features/patients/presentation/pages/represented_page.dart';
import '../../features/privacy/presentation/pages/privacy_consent_page.dart';
import '../../features/profile/domain/entities/organization_context.dart';
import '../../features/profile/presentation/pages/account_settings_page.dart';
import '../../features/profile/presentation/pages/appearance_settings_page.dart';
import '../../features/profile/presentation/pages/privacy_history_page.dart';
import '../../features/profile/presentation/pages/professional_info_page.dart';
import '../../features/profile/presentation/pages/profile_page.dart';
import '../../features/scheduling/presentation/pages/agenda_page.dart';
import '../../features/scheduling/presentation/pages/availability_page.dart';
import '../../features/scheduling/presentation/components/appointment_widgets.dart'
    show SubjectAppointmentArgs;
import '../../features/scheduling/presentation/pages/my_appointments_page.dart';
import '../../features/scheduling/presentation/pages/subject_appointment_page.dart';
import '../../features/scheduling/presentation/pages/subject_booking_page.dart';
import '../../features/scheduling/presentation/pages/services_page.dart';
import '../../shared/presentation/layouts/main_layout.dart';
import '../../shared/presentation/pages/splash_page.dart';
import 'back_navigation.dart';
import 'go_router_refresh_stream.dart';
import '../../features/prescriptions/presentation/pages/issued_prescriptions_page.dart';
import '../../features/prescriptions/presentation/pages/verify_prescription_page.dart';
import '../../features/panic/presentation/pages/panic_inbox_page.dart';
import '../../features/panic/presentation/pages/panic_recipients_page.dart';
import '../../features/telemedicine/presentation/pages/referrals_inbox_page.dart';
import '../../features/telemedicine/domain/telemedicine_models.dart' show Referral;
import '../../features/administration/presentation/pages/audit_page.dart';
import '../../features/administration/presentation/pages/indicators_page.dart';
import '../../features/notifications/domain/notifications_models.dart' show NotificationCaps;
import '../../features/notifications/presentation/components/notification_delivery_detail.dart';
import '../../features/notifications/presentation/pages/notification_preferences_page.dart';
import '../../features/notifications/presentation/pages/notifications_console_page.dart';
import '../../features/organizations/presentation/cubits/organizations_cubit.dart';
import '../../features/organizations/presentation/cubits/organizations_state.dart';
import '../../features/payments/domain/payments_models.dart' show hasAnyPaymentCapability;
import '../../features/payments/presentation/pages/mock_checkout_page.dart';
import '../../features/payments/presentation/pages/my_payments_page.dart';
import '../../features/payments/presentation/pages/org_payments_page.dart';
import '../../features/payments/presentation/pages/payment_result_page.dart';

final AuthCubit _authCubit = serviceLocator<AuthCubit>();

final _popups = PopupTracker();

/// El retroceso nativo con historial y la pregunta antes de salir.
final appBackButtonDispatcher = AppBackButtonDispatcher(appRouter, _popups);

final appRouter = GoRouter(
  initialLocation: '/',
  observers: [_popups.observer()],
  refreshListenable: GoRouterRefreshStream(_authCubit.stream),
  redirect: (context, state) {
    final authState = _authCubit.state;
    final isLoggedIn = authState is Authenticated;
    final isPrivacyPending = authState is PrivacyConsentRequired;
    final isOnboardingPending = authState is OnboardingRequired;
    final returnTo = state.uri.queryParameters['returnTo'];
    final isInvitationRoute = state.uri.path.startsWith('/invitaciones/');
    final isGoingToInvitation =
        isInvitationRoute || (returnTo != null && returnTo.startsWith('/invitaciones/'));
    final isPublicRoute =
        [
          '/',
          '/splash',
          '/forgot-password',
          '/reset-password',
          '/verify-email',
        ].contains(state.uri.path) ||
        isInvitationRoute;

    String appendReturnTo(String path) {
      if (returnTo == null) return path;
      return '$path?returnTo=${Uri.encodeComponent(returnTo)}';
    }

    // El regreso de Google resuelve la sesión por su cuenta y luego navega (HU-001a).
    if (state.uri.path == GoogleSignInService.callbackPath) return null;
    // La verificación pública de recetas no depende de la sesión (HU-039, §9.15).
    if (state.uri.path == '/verificar' || state.uri.path.startsWith('/verificar/')) {
      return null;
    }

    // Sin conexión con la sesión guardada se queda en la carga (que lo dice y reintenta)
    // en vez de caer al ingreso como si no hubiera sesión.
    final isCheckingAuth =
        authState is AuthInitial || authState is AuthLoading || authState is AuthOffline;

    if (isCheckingAuth) {
      if (state.uri.path == '/splash') return null;
      // Conserva el destino (p. ej. el enlace de una invitación) mientras se
      // resuelve la sesión.
      final target = returnTo ?? (state.uri.path == '/' ? null : state.uri.toString());
      return target == null ? '/splash' : '/splash?returnTo=${Uri.encodeComponent(target)}';
    }

    if (state.uri.path == '/splash') {
      if (isLoggedIn) return appendReturnTo('/home');
      if (!isPrivacyPending && !isOnboardingPending) {
        return appendReturnTo('/');
      }
    }

    if (isPrivacyPending && state.uri.path != '/privacy-consent') {
      return appendReturnTo('/privacy-consent');
    }

    if (isOnboardingPending) {
      if (isGoingToInvitation) {
        final token = isInvitationRoute
            ? state.uri.pathSegments.last
            : Uri.parse(returnTo!).pathSegments.last;
        return '/onboarding/accept-invitation?token=$token';
      }

      if (!state.uri.path.startsWith('/onboarding')) {
        return appendReturnTo('/onboarding/route-selection');
      }
    }

    if (!isLoggedIn && !isPublicRoute && !isPrivacyPending && !isOnboardingPending) {
      return '/';
    }

    if (isLoggedIn) {
      if (returnTo != null) {
        return returnTo;
      }
      if (state.uri.path == '/' ||
          state.uri.path == '/privacy-consent' ||
          state.uri.path.startsWith('/onboarding')) {
        return '/home';
      }
    }

    return null;
  },
  routes: [
    GoRoute(
      path: GoogleSignInService.callbackPath,
      builder: (context, state) => AuthCallbackPage(query: state.uri.queryParameters),
    ),
    GoRoute(
      path: '/verificar',
      builder: (context, state) => const VerifyPrescriptionPage(),
      routes: [
        GoRoute(
          path: ':code',
          builder: (context, state) => VerifyPrescriptionPage(code: state.pathParameters['code']),
        ),
      ],
    ),
    GoRoute(path: '/splash', builder: (context, state) => const SplashPage()),
    GoRoute(path: '/privacy-consent', builder: (context, state) => const PrivacyConsentPage()),
    GoRoute(
      path: '/onboarding/route-selection',
      builder: (context, state) => const RouteSelectionPage(),
    ),
    GoRoute(
      path: '/',
      builder: (context, state) => LoginPage(
        register: state.uri.queryParameters['registro'] == '1',
        verifiedEmail: switch (state.extra) {
          VerifiedEmail(:final email) => email,
          _ => null,
        },
        passwordChangedEmail: switch (state.extra) {
          PasswordChanged(:final email) => email,
          _ => null,
        },
      ),
    ),
    GoRoute(
      path: '/forgot-password',
      builder: (context, state) => ForgotPasswordPage(email: state.extra as String?),
    ),
    GoRoute(
      path: '/reset-password',
      builder: (context, state) => switch (state.extra) {
        ResetPasswordArgs(:final email, :final codeSent) => ResetPasswordPage(
          email: email,
          codeSent: codeSent,
        ),
        String() => ResetPasswordPage(email: state.extra! as String),
        _ => const ResetPasswordPage(email: ''),
      },
    ),
    GoRoute(
      path: '/verify-email',
      builder: (context, state) {
        final extra = state.extra;
        return switch (extra) {
          VerifyEmailArgs() => VerifyEmailPage(email: extra.email, fromSignIn: extra.fromSignIn),
          String() => VerifyEmailPage(email: extra),
          _ => const VerifyEmailPage(email: ''),
        };
      },
    ),
    ShellRoute(
      observers: [_popups.observer()],
      builder: (context, state, child) {
        return MainLayout(child: child);
      },
      routes: [
        GoRoute(path: '/home', builder: (context, state) => const HomePage()),
        GoRoute(
          path: '/profile',
          builder: (context, state) => const ProfilePage(),
          routes: [
            GoRoute(
              path: 'account-settings',
              builder: (context, state) => const AccountSettingsPage(),
            ),
            GoRoute(
              path: 'seguridad',
              builder: (context, state) =>
                  MfaSecurityPage(requiredByPolicy: state.uri.queryParameters['required'] == '1'),
            ),
            GoRoute(
              path: 'professional-info',
              builder: (context, state) => const ProfessionalInfoPage(),
            ),
            GoRoute(
              path: 'privacy-history',
              builder: (context, state) => const PrivacyHistoryPage(),
            ),
            GoRoute(
              path: 'appearance-settings',
              builder: (context, state) => const AppearanceSettingsPage(),
            ),
            GoRoute(path: 'invitations', builder: (context, state) => const MyInvitationsPage()),
            GoRoute(
              path: 'patient',
              builder: (context, state) =>
                  MyPatientPage(initialTab: RecordTab.parse(state.uri.queryParameters['ver'])),
              routes: [
                GoRoute(
                  path: 'datos',
                  builder: (context, state) => const MyDataPage(),
                  routes: [
                    GoRoute(
                      path: 'avisos',
                      builder: (context, state) => const MyDataSettingPage.notifications(),
                    ),
                    GoRoute(
                      path: 'panico',
                      builder: (context, state) => const MyDataSettingPage.panic(),
                    ),
                  ],
                ),
              ],
            ),
            GoRoute(
              path: 'represented',
              builder: (context, state) => const RepresentedPage(),
              routes: [
                GoRoute(
                  path: ':patientId',
                  builder: (context, state) => RepresentedClinicalPage(
                    // Otra persona es otra página: no se reusa lo cargado de la anterior.
                    key: ValueKey(state.pathParameters['patientId']),
                    patientId: state.pathParameters['patientId']!,
                    guardian: state.extra is Guardian ? state.extra as Guardian : null,
                    initialTab: RepresentedTab.parse(state.uri.queryParameters['ver']),
                  ),
                ),
              ],
            ),
          ],
        ),
        GoRoute(
          path: '/patients',
          builder: (context, state) => const PatientsPage(),
          routes: [
            GoRoute(
              path: 'join-requests',
              builder: (context, state) => const PatientJoinRequestsPage(),
            ),
            GoRoute(
              path: ':patientId',
              builder: (context, state) => PatientDetailPage(
                patientId: state.pathParameters['patientId']!,
                backLabel: state.extra is String ? state.extra as String : null,
              ),
            ),
          ],
        ),
        GoRoute(
          path: '/directorio',
          builder: (context, state) => OrgDirectoryPage(
            initialTab: state.uri.queryParameters['tab'] == 'mis'
                ? DirectoryTab.mine
                : DirectoryTab.search,
          ),
        ),
        GoRoute(
          path: '/agenda',
          builder: (context, state) => const AgendaPage(),
          routes: [
            GoRoute(
              path: 'disponibilidad',
              builder: (context, state) =>
                  AvailabilityPage(doctorUserId: state.uri.queryParameters['doctor'] ?? ''),
            ),
            GoRoute(path: 'servicios', builder: (context, state) => const ServicesPage()),
            GoRoute(
              path: 'cita/:appointmentId',
              builder: (context, state) => AppointmentPage(
                appointmentId: state.pathParameters['appointmentId']!,
                args: state.extra is AppointmentRouteArgs
                    ? state.extra! as AppointmentRouteArgs
                    : null,
              ),
            ),
          ],
        ),
        GoRoute(
          path: '/citas',
          builder: (context, state) => const MyAppointmentsPage(),
          routes: [
            GoRoute(
              path: 'agendar',
              builder: (context, state) =>
                  SubjectBookingPage(patientId: state.uri.queryParameters['para']),
            ),
            GoRoute(
              path: 'agendada',
              builder: (context, state) =>
                  BookedPage(args: state.extra is BookedArgs ? state.extra! as BookedArgs : null),
            ),
            GoRoute(
              path: 'cita/:appointmentId',
              builder: (context, state) => SubjectAppointmentPage(
                appointmentId: state.pathParameters['appointmentId']!,
                patientId: state.uri.queryParameters['para'],
                args: state.extra is SubjectAppointmentArgs
                    ? state.extra! as SubjectAppointmentArgs
                    : null,
              ),
              routes: [
                GoRoute(
                  path: 'cambiar',
                  builder: (context, state) => SubjectReschedulePage(
                    appointmentId: state.pathParameters['appointmentId']!,
                    args: state.extra is SubjectAppointmentArgs
                        ? state.extra! as SubjectAppointmentArgs
                        : null,
                  ),
                ),
              ],
            ),
          ],
        ),
        GoRoute(path: '/recetas', builder: (context, state) => const IssuedPrescriptionsPage()),
        GoRoute(path: '/indicadores', builder: (context, state) => const IndicatorsPage()),
        GoRoute(path: '/auditoria', builder: (context, state) => const AuditTrailPage()),
        // Épica 11: pagos electrónicos de la organización (HU-054..HU-061, D-03/D-07).
        GoRoute(
          path: '/pagos',
          redirect: (context, state) {
            final auth = _authCubit.state;
            if (auth is! Authenticated) return null;
            final orgState = context.read<OrganizationsCubit>().state;
            final activeOrgId = switch (orgState) {
              ActiveOrganizationLoaded(organizationId: final id) => id,
              OrganizationLoaded(organization: final org) => org.id,
              _ => auth.profile.activeOrganizationId,
            };
            if (activeOrgId == null) {
              final hasAny = auth.profile.memberships.any(
                (m) => m.status == 'ACTIVE' && hasAnyPaymentCapability(m.effectiveCapabilities),
              );
              return hasAny ? null : '/home';
            }
            final membership = auth.profile.memberships
                .where((m) => m.organizationId == activeOrgId && m.status == 'ACTIVE')
                .firstOrNull;
            if (membership == null || !hasAnyPaymentCapability(membership.effectiveCapabilities)) {
              return '/home';
            }
            return null;
          },
          builder: (context, state) => OrgPaymentsPage(
            initialTab: state.uri.queryParameters['tab'],
            autoRefresh: state.uri.queryParameters['refresh'] == '1',
          ),
        ),
        // Un pago de la clínica a pantalla completa en el teléfono (HU-058, HU-059).
        GoRoute(
          path: '/pagos/pago/:paymentId',
          builder: (context, state) => OrgPaymentPage(
            paymentId: state.pathParameters['paymentId']!,
            args: state.extra is OrgPaymentArgs ? state.extra! as OrgPaymentArgs : null,
          ),
        ),
        // Retorno y verificación de pago (D-18: siempre consulta estado real al servidor).
        GoRoute(
          path: '/pagos/resultado',
          builder: (context, state) => PaymentResultPage(
            paymentId: state.uri.queryParameters['paymentId'],
            appointmentId: state.uri.queryParameters['appointmentId'],
            patientId: state.uri.queryParameters['patientId'],
          ),
        ),
        // Auxiliar de desarrollo cuando PAYMENT_PROVIDER=mock.
        GoRoute(
          path: '/pagos/mock-checkout',
          builder: (context, state) => MockCheckoutPage(
            paymentId: state.uri.queryParameters['paymentId'],
            appointmentId: state.uri.queryParameters['appointmentId'],
            patientId: state.uri.queryParameters['patientId'],
          ),
        ),
        // Historial de pagos del paciente o tutor como pagador (HU-058).
        GoRoute(
          path: '/mis-pagos',
          builder: (context, state) => const MyPaymentsPage(),
          routes: [
            GoRoute(
              path: 'pago/:paymentId',
              builder: (context, state) => PaymentReceiptPage(
                paymentId: state.pathParameters['paymentId']!,
                args: state.extra is PaymentReceiptArgs ? state.extra! as PaymentReceiptArgs : null,
              ),
            ),
          ],
        ),
        GoRoute(path: '/clinical/my-patients', builder: (context, state) => const MyPatientsPage()),
        GoRoute(
          path: '/clinical/access-requests',
          builder: (context, state) => const AccessInboxPage(),
        ),
        GoRoute(
          path: '/memberships',
          builder: (context, state) => BlocProvider(
            create: (_) => serviceLocator<MembersCubit>(),
            child: MembershipsPage(settings: state.uri.queryParameters['tab'] == 'configuracion'),
          ),
        ),
        GoRoute(path: '/alertas', builder: (context, state) => const PanicInboxPage()),
        GoRoute(path: '/alertas/avisos', builder: (context, state) => const PanicRecipientsPage()),
        GoRoute(
          path: '/alertas/:alertId',
          builder: (context, state) => PanicAlertPage(
            alertId: state.pathParameters['alertId']!,
            args: state.extra is PanicAlertArgs ? state.extra! as PanicAlertArgs : null,
          ),
        ),
        GoRoute(path: '/interconsultas', builder: (context, state) => const ReferralsInboxPage()),
        GoRoute(
          path: '/interconsultas/:referralId',
          builder: (context, state) => ReferralDetailPage(
            referralId: state.pathParameters['referralId']!,
            referral: state.extra is Referral ? state.extra! as Referral : null,
          ),
        ),
        GoRoute(
          path: '/notificaciones',
          redirect: (context, state) {
            if (state.uri.path != '/notificaciones') return null;
            final auth = _authCubit.state;
            if (auth is! Authenticated) return null;
            final orgState = context.read<OrganizationsCubit>().state;
            final activeOrgId = switch (orgState) {
              ActiveOrganizationLoaded(organizationId: final id) => id,
              OrganizationLoaded(organization: final org) => org.id,
              _ => auth.profile.activeOrganizationId,
            };
            // La dueña y la dirección la ven siempre; el resto, con notifications.read.
            bool reads(OrganizationContext m) =>
                m.status == 'ACTIVE' &&
                (m.governanceRole == 'OWNER' ||
                    m.governanceRole == 'ADMIN' ||
                    m.effectiveCapabilities.contains(NotificationCaps.read));
            final canRead = activeOrgId == null
                ? auth.profile.memberships.any(reads)
                : auth.profile.memberships.any((m) => m.organizationId == activeOrgId && reads(m));
            return canRead ? null : '/home';
          },
          builder: (context, state) => const NotificationsConsolePage(),
          routes: [
            GoRoute(
              path: 'preferencias',
              builder: (context, state) =>
                  NotificationPreferencesPage(account: state.uri.queryParameters['cuenta'] == '1'),
            ),
            GoRoute(
              path: 'envio',
              builder: (context, state) => NotificationDeliveryPage(
                args: state.extra is DeliveryDetailArgs ? state.extra! as DeliveryDetailArgs : null,
              ),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/onboarding/independent-doctor',
      builder: (context, state) => const IndependentDoctorPage(),
    ),
    GoRoute(
      path: '/onboarding/create-organization',
      builder: (context, state) => const CreateOrganizationPage(),
    ),
    GoRoute(
      path: '/onboarding/accept-invitation',
      builder: (context, state) {
        final token = state.uri.queryParameters['token'];
        return AcceptInvitationPage(initialToken: token);
      },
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

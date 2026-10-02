import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_loading.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../onboarding/presentation/cubits/onboarding_cubit.dart';
import '../../../onboarding/presentation/cubits/onboarding_state.dart';
import '../cubits/privacy_config_cubit.dart';
import '../cubits/privacy_config_state.dart';
import '../cubits/privacy_consent_cubit.dart';
import '../cubits/privacy_consent_state.dart';
import '../widgets/scrollable_consent_body.dart';

class PrivacyConsentPage extends StatefulWidget {
  const PrivacyConsentPage({super.key});

  @override
  State<PrivacyConsentPage> createState() => _PrivacyConsentPageState();
}

class _PrivacyConsentPageState extends State<PrivacyConsentPage> {
  bool _hasScrolledToEnd = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = AppColors.of(context);

    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) =>
              serviceLocator<PrivacyConfigCubit>()..fetchCurrentConfig(),
        ),
        BlocProvider(
          create: (_) => serviceLocator<PrivacyConsentCubit>(),
        ),
        BlocProvider(
          create: (_) => serviceLocator<OnboardingCubit>(),
        ),
      ],
      child: Scaffold(
        backgroundColor: colors.background,
        body: SafeArea(
          child: MultiBlocListener(
            listeners: [
              BlocListener<PrivacyConsentCubit, PrivacyConsentState>(
                listener: (context, consentState) {
                  if (consentState is PrivacyConsentFailure) {
                    ShadToaster.of(context).show(
                      ShadToast.destructive(
                        title: const Text('Error'),
                        description: Text(consentState.message),
                      ),
                    );
                  } else if (consentState is PrivacyConsentAccepted) {
                    context.read<AuthCubit>().initialize();
                  }
                },
              ),
            ],
            child: BlocBuilder<PrivacyConsentCubit, PrivacyConsentState>(
              builder: (context, consentState) {
                final isOnboardingLoading = context.select(
                    (OnboardingCubit cubit) =>
                        cubit.state is OnboardingLoading);
                final isAccepting = consentState is PrivacyConsentLoading ||
                    isOnboardingLoading;

                return Column(
                  children: [
                    _buildHeader(context),
                    Expanded(
                      child:
                          BlocBuilder<PrivacyConfigCubit, PrivacyConfigState>(
                        builder: (context, configState) {
                          if (configState is PrivacyConfigLoading ||
                              configState is PrivacyConfigInitial) {
                            return const AppLoading.page(
                                message: 'Cargando aviso de privacidad...');
                          }

                          if (configState is PrivacyConfigFailure) {
                            return _buildErrorState(
                                context, configState.message);
                          }

                          if (configState is PrivacyConfigLoaded) {
                            return ScrollableConsentBody(
                              markdownContent: configState
                                      .config.contenidoMarkdown ??
                                  '**Contenido no disponible.** \n\nPor favor, contacte a soporte si el problema persiste.',
                              onScrolledToEnd: (value) {
                                setState(() {
                                  _hasScrolledToEnd = value;
                                });
                              },
                            );
                          }

                          return const SizedBox.shrink();
                        },
                      ),
                    ),
                    _buildFooter(context, isAccepting, l10n),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final colors = AppColors.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.space24,
        vertical: AppDimensions.space32,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(AppDimensions.space10),
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: AppDimensions.borderRadiusLg,
            ),
            child: Icon(LucideIcons.shieldCheck,
                size: AppDimensions.iconXl, color: colors.primary),
          ),
          AppDimensions.gap16,
          Text(
            'Bienvenido a MediOps',
            style: AppTypography.heading1(context),
          ),
          AppDimensions.gap8,
          Text(
            'Para continuar usando la plataforma, por favor lee y acepta nuestro Aviso de Privacidad vigente.',
            style: AppTypography.bodyMedium(context).copyWith(
              color: colors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(
      BuildContext context, bool isAccepting, AppLocalizations l10n) {
    final colors = AppColors.of(context);

    return Container(
      width: double.infinity,
      padding: AppDimensions.paddingCard,
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: BlocBuilder<PrivacyConfigCubit, PrivacyConfigState>(
        builder: (context, configState) {
          final config =
              configState is PrivacyConfigLoaded ? configState.config : null;
          final isEnabled = _hasScrolledToEnd && !isAccepting && config != null;

          return ShadButton(
            width: double.infinity,
            enabled: isEnabled,
            onPressed: () {
              if (config != null) {
                context.read<PrivacyConsentCubit>().acceptConsent(
                      version: config.version,
                      mecanismo: 'APP_SCROLL_BUTTON',
                    );
              }
            },
            child: isAccepting
                ? const AppLoading(
                    size: 16,
                    color: Colors.white,
                  )
                : const Text('Aceptar y Continuar'),
          );
        },
      ),
    );
  }

  Widget _buildErrorState(BuildContext context, String message) {
    final colors = AppColors.of(context);

    return Center(
      child: Padding(
        padding: AppDimensions.paddingPage,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(AppDimensions.space16),
              decoration: BoxDecoration(
                color: colors.errorContainer,
                borderRadius: AppDimensions.borderRadiusXl,
              ),
              child: Icon(LucideIcons.alertCircle,
                  size: AppDimensions.iconXl, color: colors.error),
            ),
            AppDimensions.gap16,
            Text(
              'Ocurrió un error al cargar el aviso de privacidad',
              style: AppTypography.heading3(context),
              textAlign: TextAlign.center,
            ),
            AppDimensions.gap8,
            Text(
              message,
              style: AppTypography.bodyMedium(context).copyWith(
                color: colors.textMuted,
              ),
              textAlign: TextAlign.center,
            ),
            AppDimensions.gap24,
            ShadButton.outline(
              onPressed: () {
                context.read<PrivacyConfigCubit>().fetchCurrentConfig();
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.refreshCw,
                      size: AppDimensions.iconSm, color: colors.primary),
                  AppDimensions.hGap8,
                  const Text('Reintentar'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
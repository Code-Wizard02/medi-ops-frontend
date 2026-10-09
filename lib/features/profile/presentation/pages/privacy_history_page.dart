import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../privacy/presentation/cubits/privacy_consent_cubit.dart';
import '../../../privacy/presentation/cubits/privacy_consent_state.dart';

class PrivacyHistoryPage extends StatelessWidget {
  const PrivacyHistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return BlocProvider(
      create: (_) =>
          serviceLocator<PrivacyConsentCubit>()..loadConsentHistory(),
      child: Scaffold(
        backgroundColor: colors.surface,
        appBar: AppBar(
          backgroundColor: colors.surface,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            icon: Icon(LucideIcons.arrowLeft, color: colors.textHeading),
            onPressed: () => context.pop(),
          ),
          title: Text('Acuerdos de Privacidad',
              style: AppTypography.heading3(context)),
        ),
        body: SingleChildScrollView(
          padding: AppDimensions.paddingPage,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildSection(
                context: context,
                title: 'Historial de Privacidad',
                child: BlocBuilder<PrivacyConsentCubit, PrivacyConsentState>(
                  builder: (context, state) {
                    if (state is PrivacyConsentLoading) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (state is PrivacyConsentFailure) {
                      return Text('Error: ${state.message}',
                          style: TextStyle(color: colors.error));
                    }
                    if (state is PrivacyConsentHistoryLoaded) {
                      final consents = state.consents;
                      if (consents.isEmpty) {
                        return const Text('No hay registros de privacidad.');
                      }
                      return Column(
                        children: consents.map((consent) {
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              'Versión ${consent.version}',
                              style: AppTypography.bodySmall(context).copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              'Aceptado: ${consent.acceptedAt.toLocal().toString().split('.')[0]}\nIP: ${consent.ipAddress ?? "N/A"}',
                              style: AppTypography.bodySmall(context).copyWith(
                                color: colors.textMuted,
                              ),
                            ),
                          );
                        }).toList(),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSection({
    required BuildContext context,
    required String title,
    required Widget child,
  }) {
    final colors = AppColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppDimensions.borderRadiusMd,
        border: Border.all(color: colors.border),
      ),
      padding: const EdgeInsets.all(AppDimensions.space16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: AppTypography.heading3(context)),
          AppDimensions.gap16,
          child,
        ],
      ),
    );
  }
}
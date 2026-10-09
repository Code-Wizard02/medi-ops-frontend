import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';

class ProfessionalInfoPage extends StatelessWidget {
  const ProfessionalInfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(LucideIcons.arrowLeft, color: colors.textHeading),
          onPressed: () => context.pop(),
        ),
        title: Text('Información Profesional',
            style: AppTypography.heading3(context)),
      ),
      body: BlocBuilder<AuthCubit, AuthState>(
        builder: (context, state) {
          if (state is! Authenticated) {
            return const Center(child: Text('Sesión no encontrada.'));
          }

          final doctor = state.profile.doctorProfile;
          if (doctor == null) {
            return const Center(
                child: Text('No hay perfil profesional registrado.'));
          }

          return SingleChildScrollView(
            padding: AppDimensions.paddingPage,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSection(
                  context: context,
                  title: 'Perfil Profesional',
                  child: Column(
                    children: [
                      _infoRow('Cédula', doctor.licenseNumber, context),
                      _infoRow('Especialidad', doctor.specialty, context),
                      _infoRow('Estado', doctor.verificationStatus, context),
                      if (doctor.bio != null && doctor.bio!.isNotEmpty)
                        _infoRow('Biografía', doctor.bio!, context),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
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

  Widget _infoRow(String label, String value, BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: AppTypography.bodySmall(context).copyWith(
                fontWeight: FontWeight.w600,
                color: colors.textMuted,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: AppTypography.bodySmall(context),
            ),
          ),
        ],
      ),
    );
  }
}
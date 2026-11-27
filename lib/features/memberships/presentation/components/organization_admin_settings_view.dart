import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_card.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/domain/entities/mfa_models.dart';
import '../../../auth/infrastructure/repositories/mfa_repository.dart';
import '../../../organizations/domain/repositories/organization_repository.dart';
import '../../../patients/infrastructure/directory_repository.dart';

/// Configuración administrativa de la organización (`org.admin`):
/// - Visibilidad en el directorio público y ciudad (HU-008d, AP-141).
/// - Política de autenticación en dos pasos MFA (HU-002d, AP-12).
class OrganizationAdminSettingsView extends StatefulWidget {
  const OrganizationAdminSettingsView({
    super.key,
    required this.organizationId,
  });

  final String organizationId;

  @override
  State<OrganizationAdminSettingsView> createState() =>
      _OrganizationAdminSettingsViewState();
}

class _OrganizationAdminSettingsViewState
    extends State<OrganizationAdminSettingsView> {
  final _orgRepo = serviceLocator<OrganizationRepository>();
  final _directoryRepo = serviceLocator<DirectoryRepository>();
  final _mfaRepo = serviceLocator<MfaRepository>();
  final _cityCtrl = TextEditingController();

  bool _loading = true;
  bool _savingDirectory = false;
  bool _savingMfa = false;
  bool _inDirectory = false;
  String _mfaPolicy = MfaPolicyValues.optional;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant OrganizationAdminSettingsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.organizationId != widget.organizationId) {
      _load();
    }
  }

  @override
  void dispose() {
    _cityCtrl.dispose();
    super.dispose();
  }

  void _toast(String message, {bool error = false}) {
    showUiToast(
      context,
      message,
      icon: error ? Icons.error_outline_rounded : Icons.check_rounded,
      accent: error ? context.ui.colors.danger : null,
    );
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final res = await _orgRepo.getOrganization(widget.organizationId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (res) {
        case Success(value: final org):
          _inDirectory = org.inDirectory ?? (org.type != 'SOLO_PRACTICE');
          _cityCtrl.text = org.city ?? '';
          _mfaPolicy = MfaPolicyValues.all.contains(org.mfaPolicy)
              ? org.mfaPolicy!
              : MfaPolicyValues.optional;
        case FailureResult(failure: final f):
          _loadError = f.message;
      }
    });
  }

  Future<void> _saveDirectory() async {
    setState(() => _savingDirectory = true);
    final res = await _directoryRepo.updateOrganizationDirectory(
      widget.organizationId,
      inDirectory: _inDirectory,
      city: _cityCtrl.text,
    );
    if (!mounted) return;
    setState(() => _savingDirectory = false);
    switch (res) {
      case Success(value: final updated):
        setState(() {
          _inDirectory = updated.inDirectory;
          _cityCtrl.text = updated.city ?? '';
        });
        _toast(
          updated.inDirectory
              ? 'Organización visible en el directorio público.'
              : 'Organización oculta del directorio público.',
        );
      case FailureResult(failure: final f):
        _toast(f.message, error: true);
    }
  }

  Future<void> _saveMfaPolicy() async {
    setState(() => _savingMfa = true);
    final res = await _mfaRepo.updateOrganizationMfaPolicy(
      widget.organizationId,
      mfaPolicy: _mfaPolicy,
    );
    if (!mounted) return;
    setState(() => _savingMfa = false);
    switch (res) {
      case Success(value: final updated):
        setState(() => _mfaPolicy = updated.mfaPolicy);
        _toast('Política de MFA actualizada.');
      case FailureResult(failure: final f):
        _toast(f.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: AppDimensions.paddingPage,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_loadError!, style: TextStyle(color: colors.error)),
              AppDimensions.gap12,
              ShadButton.outline(
                onPressed: _load,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppDimensions.space16,
        0,
        AppDimensions.space16,
        AppDimensions.space24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Directorio público (HU-008d)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.globe, color: colors.primary, size: 20),
                    AppDimensions.hGap8,
                    Expanded(
                      child: Text(
                        'Directorio público (HU-008d)',
                        style: AppTypography.heading3(context),
                      ),
                    ),
                  ],
                ),
                AppDimensions.gap8,
                Text(
                  'Controla si los pacientes pueden encontrar esta organización '
                  'en el directorio público para enviar solicitudes de alta.',
                  style: AppTypography.bodySmall(context)
                      .copyWith(color: colors.textMuted),
                ),
                AppDimensions.gap16,
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Visible en el directorio público',
                    style: AppTypography.labelLarge(context),
                  ),
                  subtitle: Text(
                    _inDirectory
                        ? 'Aparece en las búsquedas de pacientes.'
                        : 'Oculta del directorio público.',
                    style: AppTypography.bodySmall(context)
                        .copyWith(color: colors.textMuted),
                  ),
                  value: _inDirectory,
                  onChanged: _savingDirectory
                      ? null
                      : (v) => setState(() => _inDirectory = v),
                ),
                AppDimensions.gap12,
                Text('Ciudad (opcional)', style: AppTypography.labelMedium(context)),
                AppDimensions.gap8,
                ShadInput(
                  controller: _cityCtrl,
                  placeholder: const Text('Ej. Ciudad de México, Guadalajara'),
                ),
                AppDimensions.gap16,
                Align(
                  alignment: Alignment.centerRight,
                  child: ShadButton(
                    onPressed: _savingDirectory ? null : _saveDirectory,
                    child: Text(
                      _savingDirectory ? 'Guardando...' : 'Guardar directorio',
                    ),
                  ),
                ),
              ],
            ),
          ),

          AppDimensions.gap16,

          // Política MFA organizacional (HU-002d)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      LucideIcons.shieldCheck,
                      color: colors.primary,
                      size: 20,
                    ),
                    AppDimensions.hGap8,
                    Expanded(
                      child: Text(
                        'Política de verificación en dos pasos (MFA)',
                        style: AppTypography.heading3(context),
                      ),
                    ),
                  ],
                ),
                AppDimensions.gap8,
                Text(
                  'Define quién debe tener activo un autenticador TOTP para '
                  'acceder a los módulos de esta organización.',
                  style: AppTypography.bodySmall(context)
                      .copyWith(color: colors.textMuted),
                ),
                AppDimensions.gap16,
                for (final policy in MfaPolicyValues.all)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppDimensions.space8),
                    child: InkWell(
                      borderRadius: AppDimensions.borderRadiusMd,
                      onTap: _savingMfa
                          ? null
                          : () => setState(() => _mfaPolicy = policy),
                      child: Container(
                        padding: const EdgeInsets.all(AppDimensions.space12),
                        decoration: BoxDecoration(
                          color: _mfaPolicy == policy
                              ? colors.primaryContainer.withValues(alpha: 0.35)
                              : colors.surfaceSubtle,
                          borderRadius: AppDimensions.borderRadiusMd,
                          border: Border.all(
                            color: _mfaPolicy == policy
                                ? colors.primary
                                : colors.border,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              _mfaPolicy == policy
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                              size: 20,
                              color: _mfaPolicy == policy
                                  ? colors.primary
                                  : colors.textMuted,
                            ),
                            AppDimensions.hGap12,
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    mfaPolicyLabel(policy),
                                    style: AppTypography.labelLarge(context),
                                  ),
                                  AppDimensions.gap4,
                                  Text(
                                    mfaPolicyDescription(policy),
                                    style: AppTypography.bodySmall(context)
                                        .copyWith(color: colors.textMuted),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                AppDimensions.gap12,
                Align(
                  alignment: Alignment.centerRight,
                  child: ShadButton(
                    onPressed: _savingMfa ? null : _saveMfaPolicy,
                    child: Text(
                      _savingMfa ? 'Guardando...' : 'Guardar política MFA',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

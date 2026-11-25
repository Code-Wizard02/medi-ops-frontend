import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_card.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../domain/entities/mfa_models.dart';
import '../../infrastructure/repositories/mfa_repository.dart';

/// Configuración de autenticación en dos pasos TOTP (HU-002d, AP-12).
///
/// Accesible desde Perfil y Cuenta y Seguridad, y como destino cuando una
/// organización devuelve `403 MFA_REQUERIDO` sin cerrar la sesión.
class MfaSecurityPage extends StatefulWidget {
  const MfaSecurityPage({super.key, this.requiredByPolicy = false});

  final bool requiredByPolicy;

  @override
  State<MfaSecurityPage> createState() => _MfaSecurityPageState();
}

class _MfaSecurityPageState extends State<MfaSecurityPage> {
  final _repo = serviceLocator<MfaRepository>();
  final _verifyCode = TextEditingController();
  final _deviceName = TextEditingController();

  MfaStatus? _status;
  TotpAssociation? _association;
  String? _error;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _verifyCode.dispose();
    _deviceName.dispose();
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

  Future<void> _loadStatus() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await _repo.getStatus();
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case Success(value: final status):
          _status = status;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  Future<void> _startSetup() async {
    setState(() => _busy = true);
    final result = await _repo.associateTotp();
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Success(value: final assoc):
        _verifyCode.clear();
        setState(() => _association = assoc);
      case FailureResult(failure: final f):
        _toast(f.message, error: true);
    }
  }

  Future<void> _verifyAndEnable() async {
    final code = _verifyCode.text.trim();
    if (!isValidTotpCode(code)) {
      _toast('Ingresa un código numérico de 6 dígitos.', error: true);
      return;
    }
    setState(() => _busy = true);
    final result = await _repo.verifyTotp(
      code: code,
      deviceName: _deviceName.text,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Success():
        _verifyCode.clear();
        _deviceName.clear();
        setState(() => _association = null);
        _toast('Verificación en dos pasos activada.');
        await _loadStatus();
      case FailureResult(failure: final f):
        _toast(f.message, error: true);
    }
  }

  Future<void> _confirmDisable() async {
    final codeCtrl = TextEditingController();
    final requiresMfa = _status?.isRequiredByAnyOrganization ?? false;
    final entered = await showShadDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => ShadDialog(
          title: const Text('Desactivar verificación en dos pasos'),
          description: Text(
            requiresMfa
                ? 'Al menos una de tus organizaciones exige MFA. Si la desactivas '
                    'deberás volver a configurarla para acceder a sus módulos.'
                : 'Ingresa el código actual de 6 dígitos de tu autenticador para confirmar.',
          ),
          actions: [
            ShadButton.outline(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            ShadButton.destructive(
              onPressed: isValidTotpCode(codeCtrl.text)
                  ? () => Navigator.of(dialogContext).pop(codeCtrl.text.trim())
                  : null,
              child: const Text('Desactivar'),
            ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppDimensions.space12),
            child: ShadInput(
              controller: codeCtrl,
              placeholder: const Text('Código de 6 dígitos'),
              keyboardType: TextInputType.number,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setDialogState(() {}),
            ),
          ),
        ),
      ),
    );
    codeCtrl.dispose();
    if (entered == null || !mounted) return;

    setState(() => _busy = true);
    final result = await _repo.disableTotp(code: entered);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Success():
        _toast('Verificación en dos pasos desactivada.');
        await _loadStatus();
      case FailureResult(failure: final f):
        _toast(f.message, error: true);
    }
  }

  Future<void> _copy(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    _toast('$label copiado al portapapeles.');
  }

  Future<void> _openOtpAuthUri(String uriString) async {
    final uri = Uri.tryParse(uriString);
    if (uri == null) return;
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      _toast(
        'No se pudo abrir una app autenticadora automáticamente. Copia la clave manual.',
        error: true,
      );
    }
  }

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
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/profile'),
        ),
        title: Text(
          'Seguridad y verificación en dos pasos',
          style: AppTypography.heading3(context),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _status == null
              ? _buildError(context)
              : _buildContent(context),
    );
  }

  Widget _buildError(BuildContext context) {
    final colors = AppColors.of(context);
    return Center(
      child: Padding(
        padding: AppDimensions.paddingPage,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.alertCircle, color: colors.error, size: 36),
            AppDimensions.gap12,
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: AppTypography.bodyMedium(context),
            ),
            AppDimensions.gap16,
            ShadButton.outline(
              onPressed: _loadStatus,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final colors = AppColors.of(context);
    final status = _status!;
    final showRequiredBanner =
        !status.mfaEnabled &&
        (widget.requiredByPolicy || status.isRequiredByAnyOrganization);

    return SingleChildScrollView(
      padding: AppDimensions.paddingPage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showRequiredBanner) ...[
            Container(
              padding: const EdgeInsets.all(AppDimensions.space16),
              decoration: BoxDecoration(
                color: colors.warningContainer,
                borderRadius: AppDimensions.borderRadiusMd,
                border: Border.all(color: colors.warning.withValues(alpha: 0.4)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(LucideIcons.shieldAlert, color: colors.warning, size: 22),
                  AppDimensions.hGap12,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Verificación en dos pasos obligatoria',
                          style: AppTypography.labelLarge(context).copyWith(
                            color: colors.onWarning,
                          ),
                        ),
                        AppDimensions.gap4,
                        Text(
                          'Tu sesión sigue activa, pero necesitas activar TOTP para '
                          'acceder a los módulos de las organizaciones que lo exigen.',
                          style: AppTypography.bodySmall(context).copyWith(
                            color: colors.onWarning,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            AppDimensions.gap16,
          ],

          // Estado actual
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      status.mfaEnabled
                          ? LucideIcons.shieldCheck
                          : LucideIcons.shield,
                      color: status.mfaEnabled ? colors.success : colors.primary,
                      size: 24,
                    ),
                    AppDimensions.hGap12,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Autenticador TOTP (2FA)',
                            style: AppTypography.heading3(context),
                          ),
                          AppDimensions.gap4,
                          Text(
                            status.mfaEnabled
                                ? 'Método preferido: Aplicación autenticadora (${status.preferredMfa})'
                                : 'Protege tu cuenta con códigos temporales de 6 dígitos (Google Authenticator, 1Password, Authy, etc.).',
                            style: AppTypography.bodySmall(context).copyWith(
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    StatusBadge(
                      label: status.mfaEnabled ? 'Activa' : 'Inactiva',
                      type: status.mfaEnabled
                          ? StatusType.success
                          : StatusType.neutral,
                    ),
                  ],
                ),
                AppDimensions.gap16,
                if (status.mfaEnabled) ...[
                  Wrap(
                    spacing: AppDimensions.space12,
                    runSpacing: AppDimensions.space8,
                    children: [
                      if (widget.requiredByPolicy)
                        ShadButton(
                          onPressed: () => context.go('/home'),
                          child: const Text('Continuar al panel'),
                        ),
                      ShadButton.destructive(
                        onPressed: _busy ? null : _confirmDisable,
                        child: const Text('Desactivar 2FA'),
                      ),
                    ],
                  ),
                ] else if (_association == null) ...[
                  ShadButton(
                    onPressed: _busy ? null : _startSetup,
                    leading: const Icon(LucideIcons.keyRound, size: 16),
                    child: Text(
                      _busy
                          ? 'Generando clave...'
                          : 'Configurar autenticador (TOTP)',
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Paso de vinculación TOTP
          if (!status.mfaEnabled && _association != null) ...[
            AppDimensions.gap16,
            _buildTotpSetupCard(context, _association!),
          ],

          // Organizaciones que exigen MFA
          AppDimensions.gap24,
          Text(
            'Organizaciones que exigen MFA',
            style: AppTypography.labelLarge(context),
          ),
          AppDimensions.gap8,
          if (status.requiredByOrganizations.isEmpty)
            AppCard(
              child: Text(
                'Ninguna de tus organizaciones actuales exige MFA obligatorio, pero '
                'te recomendamos mantenerlo activo para proteger la información clínica.',
                style: AppTypography.bodySmall(context).copyWith(
                  color: colors.textMuted,
                ),
              ),
            )
          else
            for (final org in status.requiredByOrganizations)
              Padding(
                padding: const EdgeInsets.only(bottom: AppDimensions.space8),
                child: AppCard(
                  child: Row(
                    children: [
                      Icon(LucideIcons.building, color: colors.primary, size: 20),
                      AppDimensions.hGap12,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              org.displayName,
                              style: AppTypography.labelLarge(context),
                            ),
                            Text(
                              mfaPolicyLabel(org.mfaPolicy),
                              style: AppTypography.bodySmall(context).copyWith(
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      StatusBadge(
                        label: status.mfaEnabled ? 'Cumple' : 'Pendiente',
                        type: status.mfaEnabled
                            ? StatusType.success
                            : StatusType.warning,
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildTotpSetupCard(BuildContext context, TotpAssociation assoc) {
    final colors = AppColors.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Paso 1: Agrega la clave en tu aplicación autenticadora',
            style: AppTypography.labelLarge(context),
          ),
          AppDimensions.gap8,
          Text(
            'Copia esta clave secreta en tu app autenticadora o abre el enlace otpauth:// directamente.',
            style: AppTypography.bodySmall(context).copyWith(
              color: colors.textMuted,
            ),
          ),
          AppDimensions.gap12,
          Container(
            padding: const EdgeInsets.all(AppDimensions.space12),
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: AppDimensions.borderRadiusMd,
              border: Border.all(color: colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CLAVE SECRETA',
                  style: AppTypography.overline(context),
                ),
                AppDimensions.gap4,
                SelectableText(
                  assoc.formattedSecret,
                  style: AppTypography.bodyLarge(context).copyWith(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
                AppDimensions.gap8,
                Wrap(
                  spacing: AppDimensions.space8,
                  runSpacing: AppDimensions.space8,
                  children: [
                    ShadButton.outline(
                      size: ShadButtonSize.sm,
                      leading: const Icon(LucideIcons.copy, size: 14),
                      onPressed: () => _copy(assoc.secretCode, 'Clave secreta'),
                      child: const Text('Copiar clave'),
                    ),
                    if (assoc.otpauthUri.isNotEmpty) ...[
                      ShadButton.outline(
                        size: ShadButtonSize.sm,
                        leading: const Icon(LucideIcons.link, size: 14),
                        onPressed: () => _copy(assoc.otpauthUri, 'URI otpauth'),
                        child: const Text('Copiar URI'),
                      ),
                      ShadButton.secondary(
                        size: ShadButtonSize.sm,
                        leading: const Icon(LucideIcons.externalLink, size: 14),
                        onPressed: () => _openOtpAuthUri(assoc.otpauthUri),
                        child: const Text('Abrir en app autenticadora'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          AppDimensions.gap20,
          Text(
            'Paso 2: Confirma con un código de 6 dígitos',
            style: AppTypography.labelLarge(context),
          ),
          AppDimensions.gap8,
          ShadInput(
            controller: _deviceName,
            placeholder: const Text('Nombre del dispositivo (opcional, ej. Mi teléfono)'),
          ),
          AppDimensions.gap12,
          ShadInput(
            controller: _verifyCode,
            placeholder: const Text('Código de 6 dígitos (000000)'),
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSubmitted: (_) => _verifyAndEnable(),
          ),
          AppDimensions.gap16,
          Wrap(
            spacing: AppDimensions.space12,
            runSpacing: AppDimensions.space8,
            children: [
              ShadButton(
                onPressed: _busy ? null : _verifyAndEnable,
                child: Text(_busy ? 'Verificando...' : 'Verificar y activar'),
              ),
              ShadButton.ghost(
                onPressed: _busy
                    ? null
                    : () => setState(() => _association = null),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

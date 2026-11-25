import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
import '../../domain/notifications_models.dart';
import '../../infrastructure/notifications_repository.dart';

/// Preferencias de notificación y consentimiento de WhatsApp (HU-043, HU-044, AP-104).
///
/// Reutilizable para el usuario (`/users/me/notification-preferences`), su expediente de
/// paciente (`/users/me/patient/notification-preferences`) o un representado
/// (`/users/me/represented/{patientId}/notification-preferences`).
class NotificationPreferencesSection extends StatefulWidget {
  const NotificationPreferencesSection({
    super.key,
    required this.target,
    this.title,
    this.subtitle,
    this.showAccountPreferencesLink = false,
    this.showVerifyContactShortcut = true,
  });

  factory NotificationPreferencesSection.user({Key? key}) => NotificationPreferencesSection(
        key: key,
        target: const NotificationPreferencesTarget.user(),
        title: 'Preferencias de notificación',
        subtitle:
            'Elige por qué canales recibir avisos de citas, recordatorios y alertas de tu cuenta.',
      );

  factory NotificationPreferencesSection.patient({Key? key}) => NotificationPreferencesSection(
        key: key,
        target: const NotificationPreferencesTarget.patient(),
        title: 'Notificaciones y recordatorios',
        subtitle:
            'Configura correo, WhatsApp y con cuántas horas de anticipación recibir recordatorios '
            'de tus citas.',
        showAccountPreferencesLink: true,
        showVerifyContactShortcut: false,
      );

  factory NotificationPreferencesSection.represented({
    Key? key,
    required String patientId,
    String? patientName,
  }) =>
      NotificationPreferencesSection(
        key: key,
        target: NotificationPreferencesTarget.represented(patientId),
        title: patientName != null && patientName.isNotEmpty
            ? 'Notificaciones de $patientName'
            : 'Notificaciones del representado',
        subtitle:
            'Preferencias de correo, WhatsApp y recordatorios para este paciente representado '
            '(requiere el permiso «Recibir notificaciones»).',
        showAccountPreferencesLink: true,
      );

  final NotificationPreferencesTarget target;
  final String? title;
  final String? subtitle;
  final bool showAccountPreferencesLink;
  final bool showVerifyContactShortcut;

  @override
  State<NotificationPreferencesSection> createState() => _NotificationPreferencesSectionState();
}

class _NotificationPreferencesSectionState extends State<NotificationPreferencesSection> {
  final _repo = serviceLocator<NotificationsRepository>();
  NotificationPreferences? _loaded;
  bool _loading = true;
  bool _saving = false;
  bool _emailEnabled = true;
  bool _whatsappEnabled = false;
  bool _whatsappConsentAccepted = false;
  int _reminderLeadHours = defaultReminderLeadHours;
  String? _loadError;
  NotificationsFailure? _saveFailure;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant NotificationPreferencesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target.path != widget.target.path) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
      _saveFailure = null;
    });
    final result = await _repo.getPreferences(widget.target);
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case Success(value: final env):
          _apply(env.preferences);
        case FailureResult(failure: final f):
          _loadError = f.message;
      }
    });
  }

  void _apply(NotificationPreferences prefs) {
    _loaded = prefs;
    _emailEnabled = prefs.emailEnabled;
    _whatsappEnabled = prefs.whatsappEnabled;
    _whatsappConsentAccepted = prefs.hasWhatsappConsent;
    _reminderLeadHours = prefs.reminderLeadHours;
  }

  bool get _needsConsentCheckbox =>
      _whatsappEnabled && !(_loaded?.hasWhatsappConsent ?? false);

  bool get _dirty {
    final l = _loaded;
    if (l == null) return false;
    return _emailEnabled != l.emailEnabled ||
        _whatsappEnabled != l.whatsappEnabled ||
        _reminderLeadHours != l.reminderLeadHours ||
        (_whatsappEnabled && !l.hasWhatsappConsent && _whatsappConsentAccepted);
  }

  void _setLeadHours(int value) {
    setState(() {
      _reminderLeadHours = value.clamp(minReminderLeadHours, maxReminderLeadHours);
      _saveFailure = null;
    });
  }

  Future<void> _save() async {
    if (_needsConsentCheckbox && !_whatsappConsentAccepted) {
      setState(() {
        _saveFailure = const NotificationsFailure(
          'Debes aceptar expresamente el consentimiento para activar avisos por WhatsApp.',
          code: NotificationErrorCodes.consentRequired,
          statusCode: 409,
        );
      });
      return;
    }

    setState(() {
      _saving = true;
      _saveFailure = null;
    });
    final result = await _repo.updatePreferences(
      widget.target,
      emailEnabled: _emailEnabled,
      whatsappEnabled: _whatsappEnabled,
      whatsappConsentAccepted: _whatsappEnabled ? _whatsappConsentAccepted : null,
      reminderLeadHours: _reminderLeadHours,
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      switch (result) {
        case Success(value: final env):
          _apply(env.preferences);
          _saveFailure = null;
        case FailureResult(failure: final f):
          _saveFailure = f is NotificationsFailure ? f : NotificationsFailure(f.message);
      }
    });
    switch (result) {
      case Success():
        toast(context, 'Preferencias de notificación guardadas.');
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);

    return Container(
      padding: const EdgeInsets.all(AppDimensions.space16),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.bell, size: 18, color: colors.primary),
              AppDimensions.hGap8,
              Expanded(
                child: Text(
                  widget.title ?? 'Preferencias de notificación',
                  style: AppTypography.labelLarge(context),
                ),
              ),
              if (widget.showAccountPreferencesLink)
                ShadButton.ghost(
                  size: ShadButtonSize.sm,
                  onPressed: () => context.push('/notificaciones/preferencias'),
                  child: const Text('Preferencias de cuenta'),
                ),
            ],
          ),
          if (widget.subtitle != null) ...[
            AppDimensions.gap4,
            Text(widget.subtitle!, style: muted),
          ],
          AppDimensions.gap12,
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppDimensions.space16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_loadError != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_loadError!, style: muted.copyWith(color: colors.error)),
                AppDimensions.gap8,
                ShadButton.outline(
                  size: ShadButtonSize.sm,
                  onPressed: _load,
                  child: const Text('Reintentar'),
                ),
              ],
            )
          else ...[
            _ChannelToggleTile(
              icon: LucideIcons.mail,
              title: 'Correo electrónico',
              subtitle: 'Confirmaciones, cambios y recordatorios de citas por correo.',
              value: _emailEnabled,
              onChanged: (v) => setState(() {
                _emailEnabled = v;
                _saveFailure = null;
              }),
            ),
            AppDimensions.gap8,
            _ChannelToggleTile(
              icon: LucideIcons.messageCircle,
              title: 'WhatsApp',
              subtitle:
                  'Recordatorios y avisos operativos por WhatsApp. Requiere teléfono verificado '
                  'y consentimiento expreso.',
              value: _whatsappEnabled,
              onChanged: (v) => setState(() {
                _whatsappEnabled = v;
                _saveFailure = null;
              }),
            ),
            if (_whatsappEnabled) ...[
              AppDimensions.gap12,
              Container(
                padding: const EdgeInsets.all(AppDimensions.space12),
                decoration: BoxDecoration(
                  color: _saveFailure?.isConsentRequired ?? false
                      ? colors.warningContainer.withValues(alpha: 0.45)
                      : colors.surfaceSubtle,
                  border: Border.all(
                    color: _saveFailure?.isConsentRequired ?? false
                        ? colors.warning
                        : colors.border,
                  ),
                  borderRadius: AppDimensions.borderRadiusMd,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShadCheckbox(
                      value: _whatsappConsentAccepted,
                      onChanged: (v) => setState(() {
                        _whatsappConsentAccepted = v;
                        if (v && (_saveFailure?.isConsentRequired ?? false)) {
                          _saveFailure = null;
                        }
                      }),
                      label: const Text(
                        'Acepto recibir notificaciones y recordatorios operativos por WhatsApp',
                      ),
                    ),
                    AppDimensions.gap4,
                    Text(
                      'Por privacidad, MEDI OPS nunca envía notas clínicas, diagnósticos ni '
                      'recetas por WhatsApp. Puedes revocar este permiso en cualquier momento.',
                      style: muted,
                    ),
                    if (_loaded?.hasWhatsappConsent ?? false) ...[
                      AppDimensions.gap4,
                      Text(
                        'Consentimiento vigente registrado el '
                        '${formatNotificationTimestamp(_loaded!.whatsappConsentAt)}'
                        '${(_loaded!.whatsappConsentVersion ?? '').isNotEmpty ? ' (versión ${_loaded!.whatsappConsentVersion})' : ''}.',
                        style: muted,
                      ),
                    ],
                  ],
                ),
              ),
            ],
            AppDimensions.gap16,
            Text('Anticipación del recordatorio', style: AppTypography.labelMedium(context)),
            AppDimensions.gap4,
            Text(
              'Elige cuántas horas antes de cada cita quieres recibir tu recordatorio (de '
              '$minReminderLeadHours a $maxReminderLeadHours horas). Se envía un solo recordatorio '
              'lógico por cita.',
              style: muted,
            ),
            AppDimensions.gap8,
            Wrap(
              spacing: AppDimensions.space8,
              runSpacing: AppDimensions.space8,
              children: [
                for (final hours in reminderLeadPresets)
                  UiPill(
                    label: '$hours h',
                    selected: _reminderLeadHours == hours,
                    onPressed: () => _setLeadHours(hours),
                  ),
              ],
            ),
            AppDimensions.gap8,
            Row(
              children: [
                ShadButton.outline(
                  size: ShadButtonSize.sm,
                  onPressed: _reminderLeadHours > minReminderLeadHours
                      ? () => _setLeadHours(_reminderLeadHours - 1)
                      : null,
                  child: const Icon(LucideIcons.minus, size: 14),
                ),
                AppDimensions.hGap12,
                Text(
                  '$_reminderLeadHours ${_reminderLeadHours == 1 ? 'hora' : 'horas'} antes',
                  style: AppTypography.labelMedium(context),
                ),
                AppDimensions.hGap12,
                ShadButton.outline(
                  size: ShadButtonSize.sm,
                  onPressed: _reminderLeadHours < maxReminderLeadHours
                      ? () => _setLeadHours(_reminderLeadHours + 1)
                      : null,
                  child: const Icon(LucideIcons.plus, size: 14),
                ),
              ],
            ),
            if (_saveFailure != null) ...[
              AppDimensions.gap12,
              _PreferenceConflictBanner(
                failure: _saveFailure!,
                showVerifyContactShortcut: widget.showVerifyContactShortcut,
              ),
            ],
            if (_loaded?.updatedAt != null) ...[
              AppDimensions.gap12,
              Text(
                'Última actualización: ${formatNotificationTimestamp(_loaded!.updatedAt)}',
                style: muted,
              ),
            ],
            AppDimensions.gap12,
            Align(
              alignment: Alignment.centerRight,
              child: ShadButton(
                enabled: !_saving && (_dirty || _saveFailure != null),
                onPressed: _save,
                leading: _saving
                    ? const SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(LucideIcons.check, size: 14),
                child: const Text('Guardar preferencias'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ChannelToggleTile extends StatelessWidget {
  const _ChannelToggleTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.space12,
        vertical: AppDimensions.space10,
      ),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: value ? colors.primary : colors.textMuted),
          AppDimensions.hGap12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.labelMedium(context)),
                AppDimensions.gap4,
                Text(subtitle, style: muted),
              ],
            ),
          ),
          AppDimensions.hGap8,
          Switch(
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _PreferenceConflictBanner extends StatelessWidget {
  const _PreferenceConflictBanner({
    required this.failure,
    required this.showVerifyContactShortcut,
  });

  final NotificationsFailure failure;
  final bool showVerifyContactShortcut;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isWarning = failure.isWhatsappNotVerified || failure.isConsentRequired;
    final accent = isWarning ? colors.warning : colors.error;
    final bg = (isWarning ? colors.warningContainer : colors.errorContainer).withValues(alpha: 0.45);
    final message = switch (failure.code) {
      NotificationErrorCodes.whatsappNotVerified =>
        'Tu número de WhatsApp aún no está verificado. Verifica tu teléfono con el código de '
            '6 dígitos antes de activar las notificaciones por WhatsApp.',
      NotificationErrorCodes.consentRequired =>
        'Debes marcar la casilla de consentimiento expreso para activar avisos por WhatsApp.',
      _ => failure.message,
    };

    return Container(
      padding: const EdgeInsets.all(AppDimensions.space12),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: accent),
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isWarning ? LucideIcons.triangleAlert : LucideIcons.circleAlert,
                size: 16,
                color: accent,
              ),
              AppDimensions.hGap8,
              Expanded(child: Text(message, style: AppTypography.bodySmall(context))),
            ],
          ),
          if (failure.isWhatsappNotVerified && showVerifyContactShortcut) ...[
            AppDimensions.gap8,
            ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: () => context.push('/profile/patient'),
              child: const Text('Ir a verificar mi WhatsApp'),
            ),
          ],
        ],
      ),
    );
  }
}

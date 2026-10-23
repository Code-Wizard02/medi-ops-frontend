import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../patients/domain/patient_models.dart' show formatDate;
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
import '../../domain/clinical_models.dart';

String formatDateTime(DateTime? d) {
  if (d == null) return '—';
  final hh = d.hour.toString().padLeft(2, '0');
  final mm = d.minute.toString().padLeft(2, '0');
  return '${formatDate(d)} $hh:$mm';
}

const _accessStatus = {
  'PENDING': ('Pendiente', StatusType.warning),
  'ACTIVE': ('Vigente', StatusType.success),
  'REJECTED': ('Rechazada', StatusType.error),
  'REVOKED': ('Revocado', StatusType.neutral),
  'EXPIRED': ('Vencido', StatusType.neutral),
};

class AccessStatusBadge extends StatelessWidget {
  const AccessStatusBadge(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, type) = _accessStatus[status] ?? (status, StatusType.neutral);
    return StatusBadge(label: label, type: type, showDot: false);
  }
}

/// Abre una URL firmada de descarga (5 minutos) en otra pestaña (HU-020a).
Future<void> openSignedUrl(BuildContext context, Future<AppResult<String>> request) async {
  final result = await request;
  if (!context.mounted) return;
  switch (result) {
    case Success(value: final url):
      final ok = await launchUrl(Uri.parse(url), webOnlyWindowName: '_blank');
      if (!ok && context.mounted) toast(context, 'No se pudo abrir el archivo.', error: true);
    case FailureResult(failure: final f):
      toast(context, f.message, error: true);
  }
}

Widget _select(
  String label,
  Map<String, String> options,
  String value,
  ValueChanged<String> onChanged,
) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label),
      AppDimensions.gap8,
      ShadSelect<String>(
        initialValue: value,
        minWidth: 240,
        options: [for (final e in options.entries) ShadOption(value: e.key, child: Text(e.value))],
        selectedOptionBuilder: (context, v) => Text(options[v] ?? v),
        onChanged: (v) => onChanged(v ?? value),
      ),
    ],
  );
}

const _dayOptions = {
  '7': '7 días',
  '30': '30 días',
  '90': '90 días',
  '180': '180 días',
  '365': '1 año'
};

// ═════════════════════════ HU-015, HU-016 · nota ═════════════════════════
class NoteFormResult {
  const NoteFormResult(this.title, this.content, this.visibleToPatient, this.reason);

  final String title;
  final String content;
  final bool visibleToPatient;
  final String? reason;
}

/// Nueva nota o corrección (versión n+1 con motivo obligatorio).
class NoteFormDialog extends StatefulWidget {
  const NoteFormDialog({super.key, this.current});

  final ClinicalNote? current;

  static Future<NoteFormResult?> show(BuildContext context, {ClinicalNote? current}) =>
      showShadDialog<NoteFormResult>(
        context: context,
        builder: (_) => NoteFormDialog(current: current),
      );

  @override
  State<NoteFormDialog> createState() => _NoteFormDialogState();
}

class _NoteFormDialogState extends State<NoteFormDialog> {
  late final _title = TextEditingController(text: widget.current?.title);
  late final _content = TextEditingController(text: widget.current?.content);
  final _reason = TextEditingController();
  late bool _visible = widget.current?.visibleToPatient ?? true;

  bool get _isCorrection => widget.current != null;

  bool get _valid =>
      _title.text.trim().isNotEmpty &&
      _content.text.trim().isNotEmpty &&
      (!_isCorrection || _reason.text.trim().length >= 3);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ShadDialog(
      title: Text(_isCorrection ? 'Corregir nota' : 'Nueva nota clínica'),
      description: Text(_isCorrection
          ? 'Se crea la versión ${widget.current!.version + 1}. La versión actual queda '
              'guardada sin cambios y consultable.'
          : 'La nota queda a tu nombre con la fecha del servidor. No se puede borrar; '
              'sólo corregir con una nueva versión.'),
      constraints: const BoxConstraints(maxWidth: 640),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton(
          onPressed: _valid
              ? () => Navigator.of(context).pop(NoteFormResult(
                    _title.text.trim(),
                    _content.text.trim(),
                    _visible,
                    _isCorrection ? _reason.text.trim() : null,
                  ))
              : null,
          child: Text(_isCorrection ? 'Guardar versión' : 'Guardar nota'),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ShadInput(
              controller: _title,
              placeholder: const Text('Título (p. ej. Consulta de seguimiento)'),
              onChanged: (_) => setState(() {}),
            ),
            AppDimensions.gap12,
            ShadTextarea(
              controller: _content,
              placeholder: const Text('Nota clínica'),
              minHeight: 160,
              onChanged: (_) => setState(() {}),
            ),
            AppDimensions.gap12,
            ShadCheckbox(
              value: _visible,
              onChanged: (v) => setState(() => _visible = v),
              label: const Text('Visible para el paciente en su historial'),
            ),
            if (!_visible)
              Padding(
                padding: const EdgeInsets.only(top: AppDimensions.space4, left: 28),
                child: Text('Nota interna: sólo la ve el personal con acceso.',
                    style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted)),
              ),
            if (_isCorrection) ...[
              AppDimensions.gap12,
              ShadInput(
                controller: _reason,
                placeholder: const Text('Motivo de la corrección (obligatorio)'),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// HU-017: versiones con autor, fecha y motivo, sin alterar el contenido.
Future<void> showNoteVersions(BuildContext context, List<ClinicalNote> versions) {
  return showShadDialog<void>(
    context: context,
    builder: (dialogContext) {
      final colors = AppColors.of(dialogContext);
      return ShadDialog(
        title: const Text('Historial de versiones'),
        constraints: const BoxConstraints(maxWidth: 640),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cerrar'),
          ),
        ],
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 480),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final v in versions.reversed)
                  Container(
                    margin: const EdgeInsets.only(bottom: AppDimensions.space12),
                    padding: const EdgeInsets.all(AppDimensions.space12),
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.border),
                      borderRadius: AppDimensions.borderRadiusMd,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Versión ${v.version} · ${v.title}',
                            style: AppTypography.labelLarge(dialogContext)),
                        Text(
                          '${v.authorName.isNotEmpty ? v.authorName : v.authorUserId} · '
                          '${formatDateTime(v.createdAt)}'
                          '${v.editReason != null ? ' · Motivo: ${v.editReason}' : ''}',
                          style: AppTypography.bodySmall(dialogContext)
                              .copyWith(color: colors.textMuted),
                        ),
                        AppDimensions.gap8,
                        SelectableText(v.content),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

// ═════════════════════════ HU-018 · solicitar acceso ═════════════════════════
class AccessRequestInput {
  const AccessRequestInput(this.reason, this.scope, this.days);

  final String reason;
  final String scope;
  final int days;
}

class RequestAccessDialog extends StatefulWidget {
  const RequestAccessDialog({super.key, required this.patientName});

  final String patientName;

  static Future<AccessRequestInput?> show(BuildContext context, String patientName) =>
      showShadDialog<AccessRequestInput>(
        context: context,
        builder: (_) => RequestAccessDialog(patientName: patientName),
      );

  @override
  State<RequestAccessDialog> createState() => _RequestAccessDialogState();
}

class _RequestAccessDialogState extends State<RequestAccessDialog> {
  final _reason = TextEditingController();
  String _scope = 'COMPLETO';
  String _days = '90';

  @override
  Widget build(BuildContext context) {
    return ShadDialog(
      title: const Text('Solicitar acceso al expediente'),
      description:
          Text('No verás nada del expediente de ${widget.patientName} hasta que el paciente, su '
              'tutor o la autoridad clínica de la organización lo apruebe.'),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton(
          onPressed: _reason.text.trim().length < 3
              ? null
              : () => Navigator.of(context)
                  .pop(AccessRequestInput(_reason.text.trim(), _scope, int.parse(_days))),
          child: const Text('Solicitar'),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ShadInput(
              controller: _reason,
              placeholder: const Text('Motivo (p. ej. valoración de seguimiento)'),
              onChanged: (_) => setState(() {}),
            ),
            AppDimensions.gap12,
            _select('Alcance', accessScopeLabels, _scope, (v) => setState(() => _scope = v)),
            AppDimensions.gap12,
            _select('Vigencia', _dayOptions, _days, (v) => setState(() => _days = v)),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════ HU-019 · resolver ═════════════════════════
class AccessDecision {
  const AccessDecision(this.grant, this.reason, this.days);

  final bool grant;
  final String reason;
  final int? days;
}

/// Aprobar o rechazar. La autoridad siempre da motivo; el paciente sólo al rechazar.
class DecideAccessDialog extends StatefulWidget {
  const DecideAccessDialog({super.key, required this.access, required this.reasonAlways});

  final DoctorAccess access;
  final bool reasonAlways;

  static Future<AccessDecision?> show(
    BuildContext context,
    DoctorAccess access, {
    bool reasonAlways = true,
  }) =>
      showShadDialog<AccessDecision>(
        context: context,
        builder: (_) => DecideAccessDialog(access: access, reasonAlways: reasonAlways),
      );

  @override
  State<DecideAccessDialog> createState() => _DecideAccessDialogState();
}

class _DecideAccessDialogState extends State<DecideAccessDialog> {
  final _reason = TextEditingController();
  late String _days = _initialDays();

  String _initialDays() {
    final requested = '${widget.access.requestedDays}';
    return _dayOptions.containsKey(requested) ? requested : '30';
  }

  Map<String, String> get _allowedDays {
    final max = widget.access.requestedDays;
    final allowed = {
      for (final e in _dayOptions.entries)
        if (int.parse(e.key) <= max) e.key: e.value,
    };
    return allowed.isEmpty ? {'$max': '$max días'} : allowed;
  }

  bool get _hasReason => _reason.text.trim().length >= 3;

  @override
  Widget build(BuildContext context) {
    final a = widget.access;
    final days = _allowedDays.containsKey(_days) ? _days : _allowedDays.keys.last;
    return ShadDialog(
      title: const Text('Resolver solicitud de acceso'),
      description:
          Text('${a.doctorLabel} pide ${accessScopeLabels[a.scope]?.toLowerCase() ?? a.scope} '
              'por ${a.requestedDays} días. Motivo: ${a.reason}'),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton.destructive(
          onPressed: _hasReason
              ? () => Navigator.of(context).pop(AccessDecision(false, _reason.text.trim(), null))
              : null,
          child: const Text('Rechazar'),
        ),
        ShadButton(
          onPressed: !widget.reasonAlways || _hasReason
              ? () => Navigator.of(context)
                  .pop(AccessDecision(true, _reason.text.trim(), int.parse(days)))
              : null,
          child: const Text('Aprobar'),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _select('Vigencia que concedes', _allowedDays, days, (v) => setState(() => _days = v)),
            AppDimensions.gap12,
            ShadInput(
              controller: _reason,
              placeholder: Text(widget.reasonAlways
                  ? 'Motivo (obligatorio)'
                  : 'Motivo (obligatorio sólo para rechazar)'),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
    );
  }
}

const accessEventLabels = {
  'SOLICITADO': 'Solicitado',
  'OTORGADO': 'Otorgado',
  'RECHAZADO': 'Rechazado',
  'REVOCADO': 'Revocado',
};

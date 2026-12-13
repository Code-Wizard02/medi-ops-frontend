import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../patients/domain/patient_models.dart' show formatDate;
import '../../../scheduling/domain/scheduling_models.dart' show formatDay, isoDay;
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
  '365': '1 año',
};

/// «25 feb 2027».
String shortDate(DateTime d) => formatDay(isoDay(d), weekday: false);

/// «25 feb».
String dayMonth(DateTime d) => shortDate(d).split(' ').take(2).join(' ');

/// «hoy a las 12:29», «ayer a las 18:20» o «el 11 dic a las 18:20».
String whenInSentence(DateTime? at, DateTime now) {
  if (at == null) return '';
  final day = DateTime(at.year, at.month, at.day);
  final today = DateTime(now.year, now.month, now.day);
  final clock = '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'hoy a las $clock';
  if (diff == 1) return 'ayer a las $clock';
  return 'el ${at.year == now.year ? dayMonth(at) : shortDate(at)} a las $clock';
}

/// «hoy a las 12:29», «ayer a las 18:20» o «27 nov a las 16:43», para iniciar una línea.
/// El día y el mes no se separan al cortar el renglón.
String momentLabel(DateTime? at, DateTime now) {
  final s = whenInSentence(at, now);
  final bare = s.startsWith('el ') ? s.substring(3) : s;
  final cut = bare.indexOf(' a las ');
  return cut < 0 ? bare : bare.substring(0, cut).replaceAll(' ', '\u00a0') + bare.substring(cut);
}

/// Días completos que le quedan a un acceso; null si no vence.
int? daysLeft(DateTime? expiresAt, DateTime now) {
  if (expiresAt == null) return null;
  final left = expiresAt.difference(now);
  return left.isNegative ? 0 : (left.inHours / 24).ceil();
}

/// Un acceso que vence en una semana o menos se avisa.
String? expiresSoonLabel(DateTime? expiresAt, DateTime now) {
  final d = daysLeft(expiresAt, now);
  if (d == null || d > 7) return null;
  if (d <= 1) return 'Vence hoy';
  return 'Vence en $d días';
}

/// La interconsulta sólo deja leer (§9.16).
bool isReadOnlyAccess(DoctorAccess? a) => a?.source == 'INTERCONSULTA';

// ═════════════════════════ HU-015, HU-016 · nota ═════════════════════════
class NoteFormResult {
  const NoteFormResult(this.title, this.content, this.visibleToPatient, this.reason);

  final String title;
  final String content;
  final bool visibleToPatient;
  final String? reason;
}

/// Nueva nota o corrección (versión n+1 con motivo obligatorio), en una hoja.
Future<NoteFormResult?> showNoteSheet(
  BuildContext context, {
  required String patientName,
  ClinicalNote? current,
}) => showUiSheet<NoteFormResult>(
  context: context,
  isScrollControlled: true,
  desktopPlacement: UiSheetPlacement.side,
  builder: (_) => NoteSheet(patientName: patientName, current: current),
);

class NoteSheet extends StatefulWidget {
  const NoteSheet({super.key, required this.patientName, this.current});

  final String patientName;
  final ClinicalNote? current;

  @override
  State<NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<NoteSheet> {
  late final _title = TextEditingController(text: widget.current?.title);
  late final _content = TextEditingController(text: widget.current?.content);
  final _reason = TextEditingController();
  late bool _visible = widget.current?.visibleToPatient ?? true;

  bool get _isCorrection => widget.current != null;

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _reason.dispose();
    super.dispose();
  }

  /// Por qué no se puede guardar todavía; null si ya se puede.
  String? get _missing {
    if (_title.text.trim().isEmpty) return 'Escribe el título de la nota';
    if (_content.text.trim().isEmpty) return 'Escribe la nota';
    if (_isCorrection && _reason.text.trim().length < 3) {
      return 'Escribe el motivo de la corrección';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    final missing = _missing;
    void changed(String _) => setState(() {});
    return UiSheet(
      title: _isCorrection ? 'Corregir nota' : 'Nueva nota clínica',
      subtitle: _isCorrection
          ? 'Se guarda como versión ${widget.current!.version + 1}; la anterior queda en el '
                'historial.'
          : widget.patientName,
      actions: [
        UiButton(
          label: 'Descartar',
          variant: UiButtonVariant.secondary,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: _isCorrection ? 'Guardar versión' : 'Guardar nota',
          expand: !wide,
          reason: missing,
          onPressed: missing != null
              ? null
              : () => Navigator.of(context).pop(
                  NoteFormResult(
                    _title.text.trim(),
                    _content.text.trim(),
                    _visible,
                    _isCorrection ? _reason.text.trim() : null,
                  ),
                ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiField(
            label: 'Título',
            controller: _title,
            hint: 'Por ejemplo, consulta de seguimiento',
            onChanged: changed,
            autofocus: !_isCorrection,
          ),
          const SizedBox(height: 16),
          UiField(
            label: 'Nota',
            controller: _content,
            lines: 5,
            hint: 'Motivo, hallazgos y plan',
            onChanged: changed,
          ),
          const SizedBox(height: 16),
          UiCard(
            padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
            child: Row(
              children: [
                Icon(
                  _visible ? Icons.visibility_outlined : Icons.lock_outline_rounded,
                  size: 19,
                  color: ui.colors.textSecondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Visible para el paciente',
                        style: ui.text.support.copyWith(color: ui.colors.text),
                      ),
                      Text(
                        _visible
                            ? 'La verá en su historial.'
                            : 'Nota interna: sólo la ve el personal con acceso.',
                        style: ui.text.meta,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                UiSwitch(
                  value: _visible,
                  semanticLabel: 'Visible para el paciente',
                  onChanged: (v) => setState(() => _visible = v),
                ),
              ],
            ),
          ),
          if (_isCorrection) ...[
            const SizedBox(height: 16),
            UiField(
              label: 'Motivo de la corrección',
              required: true,
              controller: _reason,
              hint: 'Por ejemplo, se agrega el resultado del ECG',
              help: 'Lo ve quien consulte el historial de la nota.',
              onChanged: changed,
              autofocus: true,
            ),
          ] else ...[
            const SizedBox(height: 12),
            Text(
              'Queda a tu nombre con la hora del servidor. No se borra; se corrige con una nueva '
              'versión. Los archivos se adjuntan después de guardarla.',
              style: ui.text.meta,
            ),
          ],
        ],
      ),
    );
  }
}

/// HU-017: versiones con autor, fecha y motivo, sin alterar el contenido.
Future<void> showNoteVersionsSheet(
  BuildContext context,
  List<ClinicalNote> versions,
) => showUiSheet<void>(
  context: context,
  isScrollControlled: true,
  desktopPlacement: UiSheetPlacement.side,
  builder: (sheetContext) {
    final ui = sheetContext.ui;
    final sorted = [...versions]..sort((a, b) => b.version.compareTo(a.version));
    final latest = sorted.isEmpty ? 0 : sorted.first.version;
    return UiSheet(
      title: 'Versiones de la nota',
      subtitle: sorted.isEmpty ? null : sorted.first.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, v) in sorted.indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            UiCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('Versión ${v.version}', style: ui.text.item)),
                      v.version == latest
                          ? const UiStatusChip('Vigente', tone: UiTone.success)
                          : const UiStatusChip('Anterior'),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${formatDateTime(v.createdAt ?? v.noteDate)} · '
                    '${v.authorName.isNotEmpty ? v.authorName : v.authorUserId}'
                    '${v.editReason != null && v.version > 1 ? ' · Motivo: ${v.editReason}' : ''}',
                    style: ui.text.meta,
                  ),
                  if (v.title != sorted.first.title) ...[
                    const SizedBox(height: 8),
                    Text(v.title, style: ui.text.support.copyWith(color: ui.colors.text)),
                  ],
                  const SizedBox(height: 8),
                  SelectableText(v.content, style: ui.text.body.copyWith(color: ui.colors.text)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  },
);

// ═════════════════════════ HU-018 · solicitar acceso ═════════════════════════
class AccessRequestInput {
  const AccessRequestInput(this.reason, this.scope, this.days);

  final String reason;
  final String scope;
  final int days;
}

Future<AccessRequestInput?> showRequestAccessSheet(BuildContext context, String patientName) =>
    showUiSheet<AccessRequestInput>(
      context: context,
      isScrollControlled: true,
      desktopPlacement: UiSheetPlacement.side,
      builder: (_) => RequestAccessSheet(patientName: patientName),
    );

/// Qué deja ver un acceso o una interconsulta: valor, título y explicación.
const accessScopeOptions = [
  ('COMPLETO', 'Expediente completo', 'Notas, signos vitales y recetas'),
  ('NOTAS', 'Sólo notas clínicas', 'Sin signos ni recetas'),
  ('SIGNOS_VITALES', 'Sólo signos vitales', 'Tomas y gráficas'),
];

const _requestDays = [7, 30, 90, 180];

class RequestAccessSheet extends StatefulWidget {
  const RequestAccessSheet({super.key, required this.patientName});

  final String patientName;

  @override
  State<RequestAccessSheet> createState() => _RequestAccessSheetState();
}

class _RequestAccessSheetState extends State<RequestAccessSheet> {
  final _reason = TextEditingController();
  String _scope = 'COMPLETO';
  int _days = 90;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    final ok = _reason.text.trim().length >= 3;
    final label = ui.text.support.copyWith(color: ui.colors.text, fontWeight: FontWeight.w700);
    return UiSheet(
      title: 'Solicitar acceso al expediente',
      subtitle: widget.patientName,
      actions: [
        UiButton(
          label: 'Descartar',
          variant: UiButtonVariant.secondary,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Enviar solicitud',
          icon: Icons.send_outlined,
          expand: !wide,
          reason: ok ? null : 'Escribe el motivo',
          onPressed: ok
              ? () => Navigator.of(
                  context,
                ).pop(AccessRequestInput(_reason.text.trim(), _scope, _days))
              : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiField(
            label: 'Motivo',
            required: true,
            controller: _reason,
            lines: 2,
            hint: 'Por ejemplo, valoración de seguimiento',
            help: 'Lo lee quien aprueba la solicitud.',
            onChanged: (_) => setState(() {}),
            autofocus: true,
          ),
          const SizedBox(height: 20),
          Text('Qué necesitas ver', style: label),
          const SizedBox(height: 8),
          for (final (i, (value, title, detail)) in accessScopeOptions.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            RadioCard(
              title: title,
              detail: detail,
              selected: _scope == value,
              onTap: () => setState(() => _scope = value),
            ),
          ],
          const SizedBox(height: 20),
          Text('Por cuánto tiempo', style: label),
          const SizedBox(height: 8),
          UiSegmentedToggle<int>.raised(
            segments: [for (final d in _requestDays) UiSegment(value: d, label: '$d días')],
            value: _days,
            onChanged: (d) => setState(() => _days = d),
          ),
          const SizedBox(height: 20),
          const UiNotice(
            tone: UiTone.neutral,
            icon: Icons.lock_outline_rounded,
            body:
                'No verás nada del expediente hasta que lo apruebe el paciente, su tutor o la '
                'autoridad clínica. Quien aprueba puede darte menos días.',
          ),
        ],
      ),
    );
  }
}

/// Opción de una sola elección con su explicación, como tarjeta con un círculo.
class RadioCard extends StatelessWidget {
  const RadioCard({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.detail,
    this.leading,
  });

  final String title;
  final String? detail;
  final bool selected;
  final VoidCallback onTap;

  /// Un avatar entre el círculo y el texto.
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: UiPressable(
        onTap: onTap,
        scale: 0.99,
        focusRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? c.primary : c.border, width: selected ? 1.6 : 1),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? c.primary : c.border,
                    width: selected ? 6 : 1.6,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: ui.text.item.copyWith(fontSize: 14.5)),
                    if (detail != null) Text(detail!, style: ui.text.meta),
                  ],
                ),
              ),
            ],
          ),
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
  }) => showShadDialog<AccessDecision>(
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
      description: Text(
        '${a.doctorLabel} pide ${accessScopeLabels[a.scope]?.toLowerCase() ?? a.scope} '
        'por ${a.requestedDays} días. Motivo: ${a.reason}',
      ),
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
              ? () => Navigator.of(
                  context,
                ).pop(AccessDecision(true, _reason.text.trim(), int.parse(days)))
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
              placeholder: Text(
                widget.reasonAlways
                    ? 'Motivo (obligatorio)'
                    : 'Motivo (obligatorio sólo para rechazar)',
              ),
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

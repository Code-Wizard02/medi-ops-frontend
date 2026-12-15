import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
import '../../domain/panic_models.dart';
import '../../infrastructure/panic_repository.dart';

/// Lo que hizo el personal al cerrar, dicho por el equipo («Se le contactó»). Ninguno afirma
/// que la ayuda llegó (HU-042).
const panicOutcomeStaffLabels = {
  'CONTACTED': 'Se le contactó',
  'REFERRED_TO_EMERGENCY': 'Se le canalizó a emergencias',
  'NO_CONTACT': 'No se le pudo contactar',
  'FALSE_ALARM': 'Fue una falsa alarma',
  'OTHER': 'Otra cosa',
};

/// Estado de la alerta para el equipo: «Sin atender», «En atención», «Cerrada».
UiStatusLabel panicStaffStatus(PanicAlert a) => switch (a.status) {
  'OPEN' => ('Sin atender', UiTone.error),
  'ACKNOWLEDGED' => ('En atención', UiTone.warning),
  _ => ('Cerrada', UiTone.neutral),
};

UiStatusLabel _delivery(String status) => switch (status) {
  'SENT' || 'DELIVERED' || 'READ' => ('Enviado', UiTone.success),
  'FAILED' => ('No se pudo enviar', UiTone.error),
  'SKIPPED' => ('No se envió', UiTone.neutral),
  _ => ('Por enviar', UiTone.neutral),
};

String _recipientKind(String kind) => switch (kind) {
  'GUARDIAN' => 'Tutor',
  'MEMBER' => 'Equipo',
  _ => 'Correo extra',
};

String _two(int n) => n.toString().padLeft(2, '0');

/// «16:33».
String panicClock(DateTime? d) => d == null ? '' : '${_two(d.hour)}:${_two(d.minute)}';

/// «Hace 2 min», «Hace 1 h», «Ayer», «3 dic».
String panicAgo(DateTime? d, DateTime now) {
  if (d == null) return '';
  final diff = now.difference(d);
  if (diff.inMinutes < 1) return 'Ahora';
  if (diff.inMinutes < 60) return 'Hace ${diff.inMinutes} min';
  if (diff.inHours < 24 && DateUtils.isSameDay(d, now)) return 'Hace ${diff.inHours} h';
  if (DateUtils.isSameDay(d, now.subtract(const Duration(days: 1)))) return 'Ayer';
  return formatPanicShort(d).split(' ').take(2).join(' ');
}

/// El primer nombre del paciente, para hablar de él en una frase.
String panicFirstName(PanicAlert a) {
  final first = a.patientName.trim().split(' ').first;
  return first.isEmpty ? 'El paciente' : first;
}

/// Quién pidió la ayuda, en palabras.
String panicRequester(PanicAlert a) {
  if (a.byGuardian) {
    final who = a.requestedByName?.trim();
    return who == null || who.isEmpty ? 'Su tutor' : 'Su tutor, $who';
  }
  return 'Desde su app';
}

/// «Hace 2 min · la pidió su tutor · insistió 2 veces».
String panicRowMeta(PanicAlert a, DateTime now) => [
  panicAgo(a.createdAt, now),
  if (a.byGuardian) 'la pidió su tutor',
  if (a.retries > 0) 'insistió ${a.retries} ${a.retries == 1 ? 'vez' : 'veces'}',
].join(' · ');

/// Marca el teléfono de la ficha.
Future<void> callPanicPhone(BuildContext context, String phone) async {
  final ok = await launchUrl(Uri(scheme: 'tel', path: phone.replaceAll(' ', '')));
  if (!ok && context.mounted) toast(context, 'No se pudo abrir el marcador.', error: true);
}

/// El resultado de «Me encargo» o «Cerrar alerta»: la alerta actualizada y, si otra
/// persona se adelantó, la alerta como quedó y quién lo hizo.
typedef PanicActionResult = ({PanicAlert? alert, PanicAlert? conflict});

/// «Me encargo» y «Cerrar alerta» con sus hojas. Si alguien se adelantó (409
/// `ALERTA_EN_OTRO_ESTADO`), relee la bandeja y devuelve cómo quedó la alerta.
class PanicActions {
  PanicActions(this.repo, this.org);

  final PanicRepository repo;
  final String org;

  /// [onBusy] se llama justo antes de enviar, ya cerrada la hoja.
  Future<PanicActionResult?> acknowledge(
    BuildContext context,
    PanicAlert alert, {
    VoidCallback? onBusy,
  }) async {
    final note = await showUiSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AcknowledgeAlertSheet(alert: alert),
    );
    if (note == null || !context.mounted) return null;
    onBusy?.call();
    final result = await repo.acknowledge(org, alert, note);
    if (!context.mounted) return null;
    return _done(context, alert, result, 'Listo: el equipo ve que tú la atiendes.');
  }

  Future<PanicActionResult?> close(
    BuildContext context,
    PanicAlert alert, {
    VoidCallback? onBusy,
  }) async {
    final input = await showUiSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => CloseAlertSheet(alert: alert),
    );
    if (input == null || !context.mounted) return null;
    onBusy?.call();
    final result = await repo.close(org, alert, input.$1, input.$2);
    if (!context.mounted) return null;
    final how = (panicOutcomeStaffLabels[input.$1] ?? '').toLowerCase();
    return _done(
      context,
      alert,
      result,
      input.$1 == 'OTHER'
          ? 'Alerta cerrada.'
          : 'Alerta cerrada. ${panicFirstName(alert)} verá que $how.',
    );
  }

  Future<PanicActionResult?> _done(
    BuildContext context,
    PanicAlert alert,
    AppResult<PanicAlert> result,
    String ok,
  ) async {
    switch (result) {
      case Success(value: final updated):
        toast(context, ok);
        return (alert: updated, conflict: null);
      case FailureResult(failure: final f):
        if (f is PanicFailure && f.code == 'ALERTA_EN_OTRO_ESTADO') {
          final page = await repo.inbox(org);
          final now = switch (page) {
            Success(value: final p) => p.items.where((a) => a.alertId == alert.alertId).firstOrNull,
            _ => null,
          };
          // Si ya no está en la bandeja, alguien la cerró.
          final current = now ?? _closedCopy(alert);
          return (alert: current, conflict: current);
        }
        if (context.mounted) toast(context, f.message, error: true);
        return null;
    }
  }

  PanicAlert _closedCopy(PanicAlert a) => PanicAlert(
    alertId: a.alertId,
    patientId: a.patientId,
    patientName: a.patientName,
    organizationId: a.organizationId,
    organizationName: a.organizationName,
    status: 'CLOSED',
    createdAt: a.createdAt,
    requester: a.requester,
    retries: a.retries,
    recipientsSummary: a.recipientsSummary,
    requestedByName: a.requestedByName,
    message: a.message,
    contactPhone: a.contactPhone,
    acknowledgedAt: a.acknowledgedAt,
    acknowledgedByName: a.acknowledgedByName,
    acknowledgeNote: a.acknowledgeNote,
    recipients: a.recipients,
  );
}

/// Aviso de que otra persona se adelantó.
Widget panicConflictNotice(PanicAlert current) {
  final who = current.isClosed ? current.closedByName : current.acknowledgedByName;
  final name = (who ?? '').trim().isEmpty ? 'Alguien del equipo' : who!.trim();
  if (current.isClosed) {
    return UiNotice(
      tone: UiTone.warning,
      icon: Icons.check_circle_outline_rounded,
      title: '$name ya la cerró',
      body: 'Ya no está en la bandeja. Si quieres saber qué se hizo, pregúntale a $name.',
    );
  }
  final at = panicClock(current.acknowledgedAt);
  return UiNotice(
    tone: UiTone.warning,
    icon: Icons.how_to_reg_outlined,
    title: '$name se encargó primero',
    body:
        '${at.isEmpty ? 'Lo hizo' : 'Lo hizo a las $at,'} un momento antes que tú. Ya '
        'actualizamos la alerta; si quieres ayudar, coordínate con $name.',
  );
}

/// Una alerta en la bandeja. En el teléfono, una sin atender trae «Me encargo» y «Llamar».
class PanicAlertRow extends StatelessWidget {
  const PanicAlertRow({
    super.key,
    required this.alert,
    required this.now,
    required this.onTap,
    this.selected = false,
    this.inlineActions = false,
    this.onAcknowledge,
    this.onCall,
  });

  final PanicAlert alert;
  final DateTime now;
  final VoidCallback onTap;
  final bool selected;
  final bool inlineActions;
  final VoidCallback? onAcknowledge;
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final a = alert;
    final open = a.isOpen;
    final msg = a.message?.trim() ?? '';
    final who = (a.acknowledgedByName ?? '').trim();
    final note = (a.acknowledgeNote ?? '').trim();
    final Widget body = open
        ? Text(
            msg.isEmpty ? 'Sin mensaje' : '«$msg»',
            style: ui.text.support.copyWith(color: msg.isEmpty ? c.textTertiary : c.text),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${who.isEmpty ? 'Alguien del equipo' : who} se encarga',
                style: ui.text.support.copyWith(color: c.text),
              ),
              if (note.isNotEmpty) Text('«$note»', style: ui.text.support),
            ],
          );
    final actions = open && inlineActions;
    final row = UiListItem(
      leading: UiIconBox(
        icon: open ? LucideIcons.siren : Icons.how_to_reg_outlined,
        tone: open ? UiTone.error : UiTone.warning,
      ),
      title: a.patientName.isEmpty ? 'Paciente' : a.patientName,
      body: body,
      meta: panicRowMeta(a, now),
      trailing: Text(panicClock(a.createdAt), style: ui.text.meta),
      chevron: !actions,
      footer: actions
          ? [
              UiButton(
                label: 'Me encargo',
                icon: Icons.how_to_reg_outlined,
                size: UiButtonSize.sm,
                onPressed: onAcknowledge,
              ),
              if ((a.contactPhone ?? '').isNotEmpty)
                UiButton(
                  label: 'Llamar',
                  icon: Icons.phone_outlined,
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.secondary,
                  onPressed: onCall,
                ),
            ]
          : const [],
      onTap: onTap,
    );
    if (!selected) return row;
    return Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: c.surfaceAlt)),
        row,
        Positioned(left: 0, top: 0, bottom: 0, child: Container(width: 3, color: c.primary)),
      ],
    );
  }
}

/// Lo que se ve de una alerta: el mensaje, cómo contactar, qué ha pasado y a quién
/// avisamos. Es igual en la subpantalla del teléfono y en el panel de la ventana ancha.
class PanicAlertDetail extends StatelessWidget {
  const PanicAlertDetail({
    super.key,
    required this.alert,
    required this.now,
    required this.onAcknowledge,
    required this.onClose,
    this.notice,
    this.busy = false,
  });

  final PanicAlert alert;
  final DateTime now;
  final VoidCallback onAcknowledge;
  final VoidCallback onClose;
  final Widget? notice;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final a = alert;
    final open = a.isOpen;
    final closed = a.isClosed;
    final (label, tone) = panicStaffStatus(a);
    final msg = a.message?.trim() ?? '';
    final phone = (a.contactPhone ?? '').trim();
    final call = phone.isEmpty
        ? null
        : UiButton(
            label: 'Llamar',
            icon: Icons.phone_outlined,
            variant: UiButtonVariant.secondary,
            expand: true,
            onPressed: () => callPanicPhone(context, phone),
          );
    final when = a.createdAt == null
        ? ''
        : DateUtils.isSameDay(a.createdAt, now)
        ? 'Hoy a las ${panicClock(a.createdAt)} · ${panicAgo(a.createdAt, now).toLowerCase()}'
        : '${formatPanicShort(a.createdAt)} · ${panicAgo(a.createdAt, now).toLowerCase()}';

    final steps = <_Step>[
      _Step(
        LucideIcons.siren,
        UiTone.error,
        'Pidió ayuda',
        [panicClock(a.createdAt), panicRequester(a)].where((s) => s.isNotEmpty).join(' · '),
      ),
      if (a.retries > 0)
        _Step(
          Icons.repeat_rounded,
          UiTone.warning,
          'Insistió ${a.retries} ${a.retries == 1 ? 'vez' : 'veces'} más',
          a.lastRetryAt == null ? null : 'La última a las ${panicClock(a.lastRetryAt)}',
        ),
      if (a.acknowledgedAt != null || (a.acknowledgedByName ?? '').isNotEmpty)
        _Step(
          Icons.how_to_reg_outlined,
          UiTone.info,
          '${(a.acknowledgedByName ?? '').trim().isEmpty ? 'Alguien del equipo' : a.acknowledgedByName!.trim()} se encarga',
          panicClock(a.acknowledgedAt),
          quote: a.acknowledgeNote,
        ),
      if (closed)
        _Step(
          Icons.check_circle_outline_rounded,
          UiTone.neutral,
          'Cerrada${a.outcome == null ? '' : ' · ${(panicOutcomeStaffLabels[a.outcome] ?? '').toLowerCase()}'}',
          [
            panicClock(a.closedAt),
            if ((a.closedByName ?? '').isNotEmpty) a.closedByName!,
          ].where((s) => s.isNotEmpty).join(' · '),
          quote: a.closeNote,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            UiStatusChip(label, tone: tone, dot: !closed),
            if (when.isNotEmpty) Text(when, style: ui.text.support),
          ],
        ),
        if (notice != null) ...[const SizedBox(height: 16), notice!],
        const SizedBox(height: 18),
        if (msg.isNotEmpty)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              color: UiTone.error.container(c),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Su mensaje',
                  style: ui.text.meta.copyWith(color: c.danger, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text('«$msg»', style: ui.text.section.copyWith(fontSize: 18, height: 1.35)),
              ],
            ),
          )
        else
          Text('No escribió un mensaje.', style: ui.text.support),
        if (!closed) ...[
          const SizedBox(height: 18),
          Row(
            spacing: 10,
            children: open
                ? [
                    Expanded(
                      child: UiButton(
                        label: 'Me encargo',
                        icon: Icons.how_to_reg_outlined,
                        expand: true,
                        loading: busy,
                        onPressed: busy ? null : onAcknowledge,
                      ),
                    ),
                    if (call != null) Expanded(child: call),
                  ]
                : [
                    if (call != null) Expanded(child: call),
                    Expanded(
                      child: UiButton(
                        label: 'Cerrar alerta',
                        icon: Icons.check_circle_outline_rounded,
                        expand: true,
                        loading: busy,
                        onPressed: busy ? null : onClose,
                      ),
                    ),
                  ],
          ),
          const SizedBox(height: 8),
          Text(
            phone.isEmpty
                ? 'Su ficha no tiene teléfono: búscalo en su expediente o con quien la pidió.'
                : '«Llamar» marca el teléfono de su ficha: $phone.',
            style: ui.text.meta,
          ),
        ],
        const SizedBox(height: 20),
        UiItemList(
          children: [
            UiListItem(
              leading: const UiIconBox(
                icon: Icons.description_outlined,
                tone: UiTone.neutral,
                size: 36,
              ),
              title: 'Ver su expediente',
              detail: 'Datos, contactos y notas',
              chevron: true,
              onTap: () => context.push('/patients/${a.patientId}'),
            ),
          ],
        ),
        const SizedBox(height: 24),
        UiSection(
          title: 'Qué ha pasado',
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              children: [
                for (final (i, s) in steps.indexed) _StepView(step: s, last: i == steps.length - 1),
              ],
            ),
          ),
        ),
        if (a.recipients.isNotEmpty) ...[
          const SizedBox(height: 24),
          UiSection(
            title: 'A quién más avisamos',
            bare: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                UiItemList(
                  children: [
                    for (final r in a.recipients)
                      UiListItem(
                        title: (r.name ?? '').trim().isNotEmpty
                            ? r.name!.trim()
                            : (r.email ?? _recipientKind(r.kind)),
                        detail: _recipientKind(r.kind),
                        trailing: UiStatusChip(
                          _delivery(r.delivery).$1,
                          tone: _delivery(r.delivery).$2,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Por correo o WhatsApp. Si un aviso no sale, la alerta sigue aquí igual.',
                  style: ui.text.meta,
                ),
              ],
            ),
          ),
        ],
        if (open) ...[
          const SizedBox(height: 16),
          Center(
            child: UiButton(
              label: 'Cerrar sin encargarme',
              icon: Icons.check_circle_outline_rounded,
              variant: UiButtonVariant.text,
              onPressed: busy ? null : onClose,
            ),
          ),
        ],
      ],
    );
  }
}

class _Step {
  const _Step(this.icon, this.tone, this.title, this.detail, {this.quote});

  final IconData icon;
  final UiTone tone;
  final String title;
  final String? detail;
  final String? quote;
}

class _StepView extends StatelessWidget {
  const _StepView({required this.step, required this.last});

  final _Step step;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final quote = step.quote?.trim() ?? '';
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              UiIconBox(icon: step.icon, tone: step.tone, size: 32),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.only(top: 4),
                    color: uiSubtleBorder(ui.colors),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 5, bottom: last ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(step.title, style: ui.text.item.copyWith(fontSize: 14.5)),
                  if ((step.detail ?? '').isNotEmpty) Text(step.detail!, style: ui.text.meta),
                  if (quote.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '«$quote»',
                        style: ui.text.support.copyWith(color: uiBodyText(ui.colors)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// «¿Te encargas de esta alerta?» con una nota opcional. Devuelve la nota ('' sin nota).
class AcknowledgeAlertSheet extends StatefulWidget {
  const AcknowledgeAlertSheet({super.key, required this.alert});

  final PanicAlert alert;

  @override
  State<AcknowledgeAlertSheet> createState() => _AcknowledgeAlertSheetState();
}

class _AcknowledgeAlertSheetState extends State<AcknowledgeAlertSheet> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    return UiSheet(
      title: '¿Te encargas de esta alerta?',
      subtitle: widget.alert.patientName,
      actions: [
        UiButton(
          label: 'Cancelar',
          variant: UiButtonVariant.secondary,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Me encargo',
          icon: Icons.how_to_reg_outlined,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(_note.text.trim()),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'El equipo verá que tú la atiendes y ${panicFirstName(widget.alert)} verá en su app '
            'que alguien ya vio su alerta.',
            style: ui.text.body,
          ),
          const SizedBox(height: 16),
          UiField(
            label: 'Qué vas a hacer (opcional)',
            controller: _note,
            hint: 'Por ejemplo, la llamo a su celular',
            help: 'Sólo la ve el equipo.',
            lines: 2,
            autofocus: true,
          ),
        ],
      ),
    );
  }
}

/// «Cerrar la alerta»: qué se hizo y la nota obligatoria. Devuelve (resultado, nota).
class CloseAlertSheet extends StatefulWidget {
  const CloseAlertSheet({super.key, required this.alert});

  final PanicAlert alert;

  @override
  State<CloseAlertSheet> createState() => _CloseAlertSheetState();
}

class _CloseAlertSheetState extends State<CloseAlertSheet> {
  final _note = TextEditingController();
  String _outcome = 'CONTACTED';

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    final length = _note.text.trim().length;
    final missing = length == 0
        ? 'Escribe qué pasó'
        : length < 5
        ? (5 - length == 1 ? 'Falta 1 letra' : 'Faltan ${5 - length} letras')
        : null;
    return UiSheet(
      title: 'Cerrar la alerta',
      subtitle: widget.alert.patientName,
      actions: [
        UiButton(
          label: 'Volver',
          variant: UiButtonVariant.secondary,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Cerrar alerta',
          expand: !wide,
          reason: missing,
          onPressed: missing == null
              ? () => Navigator.of(context).pop((_outcome, _note.text.trim()))
              : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('¿Qué se hizo?', style: ui.text.section.copyWith(fontSize: 16)),
          const SizedBox(height: 10),
          for (final e in panicOutcomeStaffLabels.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: UiChoiceCard(
                title: e.value,
                detail: e.key == 'OTHER' ? 'Cuéntalo en la nota' : null,
                selected: _outcome == e.key,
                onTap: () => setState(() => _outcome = e.key),
              ),
            ),
          const SizedBox(height: 12),
          UiField(
            label: 'Qué pasó',
            controller: _note,
            required: true,
            hint: 'Por ejemplo, hablé con ella y va camino a urgencias',
            help: 'Sólo la ve el equipo. 5 letras o más.',
            error: length > 0 && length < 5 ? 'Escribe un poco más: 5 letras o más.' : null,
            lines: 3,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          UiNotice(
            tone: UiTone.neutral,
            icon: Icons.visibility_outlined,
            body:
                'Cerrar deja constancia de lo que hicieron; no confirma que la ayuda llegó. '
                '${panicFirstName(widget.alert)} verá cómo se cerró, no tu nota.',
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
import '../../domain/panic_models.dart';
import '../../infrastructure/panic_repository.dart';

/// Cómo ve el paciente cada estado: lo que pasó, no el nombre interno.
const subjectPanicStatus = {'OPEN': 'Enviada', 'ACKNOWLEDGED': 'Vista', 'CLOSED': 'Cerrada'};

/// Lo que hizo el personal al cerrar, dicho al paciente. Nada afirma que la ayuda llegó.
const subjectPanicOutcome = {
  'CONTACTED': 'Te contactó el personal',
  'REFERRED_TO_EMERGENCY': 'Te canalizaron a servicios de emergencia',
  'NO_CONTACT': 'No lograron contactarte',
  'FALSE_ALARM': 'Se marcó como falsa alarma',
  'OTHER': 'El personal la cerró',
};

UiTone subjectPanicTone(String status) => switch (status) {
  'OPEN' => UiTone.warning,
  'ACKNOWLEDGED' => UiTone.info,
  _ => UiTone.neutral,
};

String _two(int n) => n.toString().padLeft(2, '0');
String _hm(DateTime l) => '${_two(l.hour)}:${_two(l.minute)}';
bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// Dentro de una frase: «a las 16:33» hoy, «el 27 nov, 16:24» otro día.
String panicAt(DateTime? d, DateTime now) {
  if (d == null) return '';
  final l = d.toLocal();
  return _sameDay(l, now) ? 'a las ${_hm(l)}' : 'el ${formatPanicShort(d)}';
}

/// Como título o dato suelto: «Hoy, 16:33» o «27 nov, 16:24».
String panicDay(DateTime? d, DateTime now, {bool lower = false}) {
  if (d == null) return '';
  final l = d.toLocal();
  if (!_sameDay(l, now)) return formatPanicShort(d);
  return '${lower ? 'hoy' : 'Hoy'}, ${_hm(l)}';
}

String _org(PanicAlert a) => a.organizationName.isEmpty ? 'tu clínica' : a.organizationName;

/// Abre el marcador con el 911; si el dispositivo no puede, lo dice.
Future<void> callEmergency(BuildContext context) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri(scheme: 'tel', path: '911'));
  } catch (_) {}
  if (!ok && context.mounted) toast(context, 'Marca 911 desde tu teléfono.', error: true);
}

/// El nombre de quien usa la app, si hay sesión (en pruebas puede no haberla).
String? _accountName(BuildContext context) {
  try {
    final auth = context.read<AuthCubit>().state;
    return auth is Authenticated ? auth.profile.fullName : null;
  } on ProviderNotFoundException {
    return null;
  }
}

/// Pide ayuda por [subject]: la hoja, el envío y el resultado. Devuelve si la alerta quedó
/// registrada (nueva o sumada a una abierta). [patientId] null es el propio expediente.
///
/// [onSending] avisa al empezar el envío y [onAnswered] cuando el servidor responde, antes
/// de mostrar el resultado.
Future<bool> raisePanicAlert(
  BuildContext context, {
  required SubjectPanic subject,
  String? patientId,
  DateTime? now,
  VoidCallback? onSending,
  VoidCallback? onAnswered,
}) async {
  final name = patientId == null ? null : subject.patientName;
  final request = await showUiSheet<PanicRequest>(
    context: context,
    isScrollControlled: true,
    desktopPlacement: UiSheetPlacement.side,
    builder: (_) => _RequestSheet(organizations: subject.organizations, patientName: name),
  );
  if (request == null || !context.mounted) return false;
  onSending?.call();
  final result = await serviceLocator<PanicRepository>().raise(
    request.organizationId,
    message: request.message,
    patientId: patientId,
  );
  onAnswered?.call();
  if (!context.mounted) return result is Success;
  switch (result) {
    case Success(value: final outcome):
      final me = _accountName(context);
      await showUiSheet<void>(
        context: context,
        isScrollControlled: true,
        desktopPlacement: UiSheetPlacement.side,
        builder: (_) => _ResultSheet(
          outcome: outcome,
          now: now ?? DateTime.now(),
          patientName: name,
          myName: me,
        ),
      );
      return true;
    case FailureResult(failure: final f):
      toast(context, f.message, error: true);
      return false;
  }
}

/// Pedir ayuda (HU-041) del paciente o de su representado.
///
/// [patientId] null es el propio expediente; con un patientId es un representado y el
/// servidor exige `raisePanicAlert` para activar (o `receiveNotifications` para ver).
/// Si la API dice que no hay representación, la sección no se muestra.
///
/// [compact] es la tarjeta del inicio: dice cómo va la última alerta sin quitar el botón.
/// Sin [compact] es la pantalla «Botón de pánico»: cómo funciona, el botón y las alertas.
class PanicSection extends StatefulWidget {
  const PanicSection({super.key, this.patientId, this.compact = false, this.now});

  final String? patientId;
  final bool compact;

  /// Para pruebas; por omisión, la hora actual.
  final DateTime? now;

  @override
  State<PanicSection> createState() => _PanicSectionState();
}

class _PanicSectionState extends State<PanicSection> {
  final _repo = serviceLocator<PanicRepository>();
  late Future<AppResult<SubjectPanic>> _future = _load();
  bool _sending = false;
  SubjectPanic? _last;

  DateTime get _now => widget.now ?? DateTime.now();

  Future<AppResult<SubjectPanic>> _load() => _repo.forSubject(patientId: widget.patientId);

  Future<void> _raise(SubjectPanic subject) => raisePanicAlert(
    context,
    subject: subject,
    patientId: widget.patientId,
    now: _now,
    onSending: () => setState(() => _sending = true),
    onAnswered: () {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _future = _load();
      });
    },
  );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppResult<SubjectPanic>>(
      future: _future,
      builder: (context, snapshot) {
        // Al recargar tras activar, se sigue mostrando lo último que se leyó.
        Widget view(SubjectPanic s) => widget.compact
            ? _HelpCard(
                subject: s,
                represented: widget.patientId != null,
                now: _now,
                sending: _sending,
                onRaise: () => _raise(s),
              )
            : _Overview(
                subject: s,
                represented: widget.patientId != null,
                now: _now,
                sending: _sending,
                onRaise: () => _raise(s),
              );
        if (snapshot.connectionState != ConnectionState.done) {
          return _last == null ? const SizedBox.shrink() : view(_last!);
        }
        if (snapshot.data case Success(value: final subject)) {
          _last = subject;
          return view(subject);
        }
        return const SizedBox.shrink();
      },
    );
  }
}

/* ───────────── el 911, una sola vez ───────────── */

class _Call911 extends StatelessWidget {
  const _Call911({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 14, vertical: compact ? 10 : 12),
      decoration: BoxDecoration(
        color: UiTone.error.container(c),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const UiIconBox(icon: LucideIcons.phone, tone: UiTone.error, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('¿Es grave?', style: ui.text.item.copyWith(fontSize: 14)),
                Text(
                  'MediOps no sustituye al 911.',
                  style: ui.text.support.copyWith(fontSize: 12.5, color: uiBodyText(c)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          UiButton(
            label: 'Llamar al 911',
            variant: UiButtonVariant.secondary,
            size: UiButtonSize.sm,
            onPressed: () => callEmergency(context),
          ),
        ],
      ),
    );
  }
}

/* ───────────── inicio ───────────── */

class _HelpCard extends StatelessWidget {
  const _HelpCard({
    required this.subject,
    required this.represented,
    required this.now,
    required this.sending,
    required this.onRaise,
  });

  final SubjectPanic subject;
  final bool represented;
  final DateTime now;
  final bool sending;
  final VoidCallback onRaise;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final last = subject.alerts.firstOrNull;
    final canRaise = subject.canRaise && subject.organizations.isNotEmpty;
    final status = last?.status;
    final active = status == 'OPEN' || status == 'ACKNOWLEDGED';
    final who = represented ? subject.patientName : null;

    final (IconData icon, String title, String text) = switch (status) {
      'OPEN' => (
        LucideIcons.siren,
        who == null
            ? 'Pediste ayuda ${panicAt(last!.createdAt, now)}'
            : 'Se pidió ayuda por $who ${panicAt(last!.createdAt, now)}',
        'Está en la bandeja de ${_org(last)}; aún nadie la abre.',
      ),
      'ACKNOWLEDGED' => (
        LucideIcons.eye,
        '${last!.acknowledgedByName ?? 'El personal'} vio '
            '${who == null ? 'tu alerta' : 'la alerta de $who'}',
        '${_capital(panicAt(last.acknowledgedAt, now))}, en ${_org(last)}.',
      ),
      _ => (
        LucideIcons.siren,
        who == null ? '¿Necesitas ayuda ahora?' : '¿$who necesita ayuda?',
        subject.organizations.isNotEmpty
            ? 'Avisamos a tu clínica. Si es grave, llama al 911.'
            : 'Si es grave, llama al 911.',
      ),
    };

    final raise = UiButton(
      label: 'Pedir ayuda',
      variant: UiButtonVariant.danger,
      size: UiButtonSize.sm,
      loading: sending,
      onPressed: sending ? null : onRaise,
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      decoration: BoxDecoration(
        color: UiTone.error.container(c),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // Sobre el fondo rojo suave, la caja va en superficie para que se distinga.
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: c.danger),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: ui.text.item.copyWith(fontSize: 15)),
                    Text(
                      text,
                      style: ui.text.support.copyWith(fontSize: 12.5, color: uiBodyText(c)),
                    ),
                  ],
                ),
              ),
              if (canRaise && !active) ...[const SizedBox(width: 10), raise],
            ],
          ),
          if (active)
            Padding(
              padding: const EdgeInsets.only(top: 12, left: 52),
              child: Row(
                children: [
                  UiStatusChip(
                    subjectPanicStatus[status]!,
                    tone: subjectPanicTone(status!),
                    dot: true,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        UiButton(
                          label: '911',
                          variant: UiButtonVariant.secondary,
                          size: UiButtonSize.sm,
                          icon: LucideIcons.phone,
                          onPressed: () => callEmergency(context),
                        ),
                        if (canRaise) raise,
                      ],
                    ),
                  ),
                ],
              ),
            )
          else if (last != null)
            Padding(
              padding: const EdgeInsets.only(top: 10, left: 52),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Última: ${panicDay(last.createdAt, now, lower: true)} ·',
                    style: ui.text.meta,
                  ),
                  UiStatusChip(
                    subjectPanicStatus[last.status] ?? last.status,
                    tone: subjectPanicTone(last.status),
                  ),
                  if (last.outcome != null)
                    Text(
                      subjectPanicOutcome[last.outcome] ?? 'El personal la cerró',
                      style: ui.text.meta,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

String _capital(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/* ───────────── Botón de pánico (Mis datos y representado) ───────────── */

class _Overview extends StatelessWidget {
  const _Overview({
    required this.subject,
    required this.represented,
    required this.now,
    required this.sending,
    required this.onRaise,
  });

  final SubjectPanic subject;
  final bool represented;
  final DateTime now;
  final bool sending;
  final VoidCallback onRaise;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final canRaise = subject.canRaise && subject.organizations.isNotEmpty;
    final name = subject.patientName.trim().split(RegExp(r'\s+')).first;
    final bullets = represented
        ? [
            'La alerta llega a la bandeja del personal de la clínica de $name.',
            'También avisamos a sus otros representantes.',
            'Aquí ves cuándo la abren y qué hicieron.',
          ]
        : [
            'La alerta llega a la bandeja del personal de tu clínica.',
            'Si alguien te representa, también le avisamos.',
            'Aquí ves cuándo la abren y qué hicieron.',
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UiCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const UiIconBox(icon: LucideIcons.siren, tone: UiTone.error, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          represented ? 'Botón de pánico de $name' : 'Cómo funciona',
                          style: ui.text.item,
                        ),
                        const SizedBox(height: 6),
                        for (final b in bullets)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '•  $b',
                              style: ui.text.support.copyWith(color: uiBodyText(c)),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (canRaise)
                UiButton(
                  label: represented ? 'Pedir ayuda por $name' : 'Pedir ayuda',
                  variant: UiButtonVariant.danger,
                  icon: LucideIcons.siren,
                  expand: true,
                  loading: sending,
                  onPressed: sending ? null : onRaise,
                )
              else
                Text(
                  subject.organizations.isEmpty
                      ? 'Todavía no hay una clínica a la cual enviar la alerta.'
                      : 'Puedes ver las alertas, pero no enviarlas: hace falta el permiso '
                            '«Activar botón de pánico».',
                  style: ui.text.support,
                ),
              const SizedBox(height: 12),
              const _Call911(compact: true),
            ],
          ),
        ),
        const SizedBox(height: 24),
        UiSection(
          title: represented ? 'Sus alertas' : 'Tus alertas',
          child: subject.alerts.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    represented ? 'No se ha pedido ayuda por $name.' : 'Aún no has pedido ayuda.',
                    style: ui.text.support,
                  ),
                )
              : UiItemList(
                  children: [
                    for (final a in subject.alerts)
                      SubjectAlertRow(alert: a, now: now, represented: represented),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Una alerta en «Tus alertas»: cuándo, qué pasó y lo que escribiste.
class SubjectAlertRow extends StatelessWidget {
  const SubjectAlertRow({
    super.key,
    required this.alert,
    required this.now,
    this.represented = false,
  });

  final PanicAlert alert;
  final DateTime now;
  final bool represented;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final a = alert;
    final detail = switch (a.status) {
      'OPEN' => 'Nadie la ha abierto todavía.',
      'ACKNOWLEDGED' =>
        '${a.acknowledgedByName ?? 'El personal'} la vio ${panicAt(a.acknowledgedAt, now)}.',
      _ => [
        subjectPanicOutcome[a.outcome] ?? 'El personal la cerró',
        if (a.closedByName != null || a.closedAt != null)
          [
            ?a.closedByName,
            if (a.closedAt != null) panicDay(a.closedAt, now, lower: true),
          ].join(', '),
      ].join(' · '),
    };
    final message = a.message?.trim();
    return UiListItem(
      leading: UiIconBox(
        icon: switch (a.status) {
          'OPEN' => LucideIcons.send,
          'ACKNOWLEDGED' => LucideIcons.eye,
          _ => LucideIcons.circleCheck,
        },
        tone: a.status == 'CLOSED' ? UiTone.neutral : UiTone.info,
        size: 36,
      ),
      title: panicDay(a.createdAt, now),
      trailing: UiStatusChip(
        subjectPanicStatus[a.status] ?? a.status,
        tone: subjectPanicTone(a.status),
        dot: true,
      ),
      detail: detail,
      body: message == null || message.isEmpty
          ? null
          : Text('${represented ? 'Mensaje' : 'Tu mensaje'}: «$message»', style: ui.text.support),
      meta: [
        a.organizationName.isEmpty ? null : a.organizationName,
        if (represented && a.requestedByName != null) 'Pidió ${a.requestedByName}',
        if (a.retries > 0) '${a.retries + 1} intentos',
      ].nonNulls.join(' · '),
    );
  }
}

/* ───────────── P25 · pedir ayuda ───────────── */

/// Lo que se envía al confirmar: a qué organización y un mensaje opcional.
class PanicRequest {
  const PanicRequest(this.organizationId, this.message);

  final String organizationId;
  final String message;
}

class _RequestSheet extends StatefulWidget {
  const _RequestSheet({required this.organizations, this.patientName});

  final List<(String, String)> organizations;
  final String? patientName;

  @override
  State<_RequestSheet> createState() => _RequestSheetState();
}

class _RequestSheetState extends State<_RequestSheet> {
  late String _org = widget.organizations.first.$1;
  final _message = TextEditingController();

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  String _name(String id, String name) => name.isEmpty ? id : name;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final many = widget.organizations.length > 1;
    final only = widget.organizations.first;
    final who = widget.patientName?.trim().split(RegExp(r'\s+')).first;
    final subtitle = many
        ? 'Avisamos al personal de la clínica que elijas.'
        : 'Avisamos al personal de ${_name(only.$1, only.$2)}.';
    final length = _message.text.length;
    return UiSheet(
      title: who == null ? '¿Pedir ayuda?' : '¿Pedir ayuda por $who?',
      subtitle: subtitle,
      actions: [
        UiButton(
          label: 'Cancelar',
          variant: UiButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Enviar alerta',
          variant: UiButtonVariant.danger,
          icon: LucideIcons.siren,
          onPressed: () => Navigator.of(context).pop(PanicRequest(_org, _message.text.trim())),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (many) ...[
            Text('¿A qué clínica?', style: ui.text.section.copyWith(fontSize: 16)),
            const SizedBox(height: 10),
            for (final (id, name) in widget.organizations)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _OrgOption(
                  label: _name(id, name),
                  selected: id == _org,
                  onTap: () => setState(() => _org = id),
                ),
              ),
            const SizedBox(height: 12),
          ],
          UiField(
            label: '¿Qué está pasando? (opcional)',
            controller: _message,
            hint: who == null
                ? 'Por ejemplo, cómo te sientes o dónde estás'
                : 'Por ejemplo, qué le pasa o dónde está',
            help: length == 0 ? 'Lo lee el personal.' : 'Lo lee el personal. $length/280',
            lines: 3,
            inputFormatters: [LengthLimitingTextInputFormatter(280)],
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 20),
          const _Call911(),
        ],
      ),
    );
  }
}

class _OrgOption extends StatelessWidget {
  const _OrgOption({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final border = selected ? c.primary : c.border;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: UiPressable(
        onTap: onTap,
        semanticLabel: label,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? UiTone.brand.container(c) : c.surface,
            border: Border.all(color: border, width: 1.5),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: border, width: 2),
                ),
                child: selected
                    ? Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: c.primary),
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: ui.text.item.copyWith(fontSize: 14.5))),
            ],
          ),
        ),
      ),
    );
  }
}

/* ───────────── P26 · el resultado ───────────── */

/// Un reintento en la ventana se dice tal cual (HU-041), y nunca se afirma que la ayuda
/// está en camino: sólo que el personal la verá.
class _ResultSheet extends StatelessWidget {
  const _ResultSheet({required this.outcome, required this.now, this.patientName, this.myName});

  final RaiseOutcome outcome;
  final DateTime now;

  /// El representado; null si es el propio paciente.
  final String? patientName;

  /// Quien pide ahora, para saber si la alerta abierta la pidió él.
  final String? myName;

  /// Quién pidió la alerta que ya estaba abierta; null si fuiste tú.
  String? _askedBy(PanicAlert a) {
    final other = a.requestedByName?.trim();
    if (patientName == null) return a.byGuardian ? (other ?? 'Quien te representa') : null;
    if (!a.byGuardian) return _first(patientName!);
    if (other == null || other.isEmpty || other == myName?.trim()) return null;
    return other;
  }

  static String _first(String full) => full.trim().split(RegExp(r'\s+')).first;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final a = outcome.alert;
    final repeated = outcome.duplicate;
    final org = _org(a);
    final strong = ui.text.body.copyWith(color: c.text, fontWeight: FontWeight.w700);
    final seen = a.status == 'ACKNOWLEDGED' || a.status == 'CLOSED';
    final sent = panicAt(a.createdAt, now);
    final tries = a.retries > 0 ? ' · ${a.retries + 1} intentos' : '';
    final who = patientName == null ? null : _first(patientName!);
    final asked = repeated ? _askedBy(a) : null;
    final lead = asked == null
        ? (who == null ? 'Pediste ayuda ' : 'Pediste ayuda por $who ')
        : who == null
        ? '$asked pidió ayuda por ti '
        : asked == who
        ? '$who pidió ayuda '
        : '$asked pidió ayuda por $who ';
    final sentence = repeated
        ? TextSpan(
            children: [
              TextSpan(text: lead),
              TextSpan(text: sent, style: strong),
              TextSpan(
                text:
                    '${a.status == 'OPEN' ? ' y sigue abierta en $org.' : ' y ya la vio el personal de $org.'}'
                    ' No mandamos otra: le sumamos tu intento para que el personal vea que es '
                    'urgente.',
              ),
            ],
          )
        : TextSpan(
            children: [
              TextSpan(
                text: who == null
                    ? 'Tu alerta llegó a la bandeja del personal de '
                    : 'La alerta llegó a la bandeja del personal de ',
              ),
              TextSpan(text: org, style: strong),
              TextSpan(
                text: who == null
                    ? ' $sent. Aquí verás cuando alguien la abra.'
                    : ' $sent. En la página de $who verás cuando alguien la abra.',
              ),
            ],
          );
    final title = repeated
        ? who != null
              ? 'Ya había una alerta para $who'
              : asked == null
              ? 'Ya habías pedido ayuda'
              : 'Ya habían pedido ayuda por ti'
        : who == null
        ? 'Avisamos a tu clínica'
        : 'Avisamos a la clínica de $who';
    final askedNote = !repeated
        ? ''
        : asked == null
        ? ' · la pediste tú'
        : ' · la pidió $asked';
    return UiSheet(
      title: title,
      actions: [
        UiButton(
          label: 'Llamar al 911',
          variant: UiButtonVariant.secondary,
          icon: LucideIcons.phone,
          onPressed: () => callEmergency(context),
        ),
        UiButton(label: 'Entendido', onPressed: () => Navigator.of(context).pop()),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UiIconBox(
                icon: repeated ? LucideIcons.repeat : LucideIcons.send,
                tone: repeated ? UiTone.warning : UiTone.success,
                size: 44,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(sentence, style: ui.text.body.copyWith(color: uiBodyText(c))),
              ),
            ],
          ),
          const SizedBox(height: 20),
          UiCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: UiItemList(
              children: [
                _Step(
                  icon: LucideIcons.send,
                  done: true,
                  title: 'Enviada',
                  detail:
                      '${_capital(panicDay(a.createdAt, now)).replaceFirst(', ', ' a las ')}'
                      '$askedNote$tries',
                ),
                _Step(
                  icon: LucideIcons.eye,
                  done: seen,
                  title: 'Alguien del personal la ve',
                  detail: seen
                      ? '${a.acknowledgedByName ?? 'El personal'} · '
                            '${panicDay(a.acknowledgedAt, now, lower: true)}'
                      : 'Aún no',
                ),
                _Step(
                  icon: LucideIcons.circleCheck,
                  done: false,
                  title: who == null ? 'Te contactan o la cierran' : 'La contactan o la cierran',
                  detail: 'Aún no',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            patientName == null
                ? 'Esto no significa que te atiendan de inmediato. Si alguien te representa, '
                      'también le avisamos por correo o WhatsApp.'
                : 'Esto no significa que atiendan a $who de inmediato. También avisamos '
                      'a sus otros representantes por correo o WhatsApp.',
            style: ui.text.meta,
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.icon, required this.done, required this.title, required this.detail});

  final IconData icon;
  final bool done;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          UiIconBox(icon: icon, tone: done ? UiTone.success : UiTone.neutral, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: ui.text.item.copyWith(
                    fontSize: 14,
                    color: done ? null : ui.colors.textSecondary,
                  ),
                ),
                Text(detail, style: ui.text.meta),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

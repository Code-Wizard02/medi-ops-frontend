import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../scheduling/domain/scheduling_models.dart';
import '../../domain/notifications_models.dart';
import '../../infrastructure/notifications_repository.dart';
import 'notification_labels.dart';

/// Avisos de una cita (etapa 25, HU-044/045, AP-103): una fila por aviso (cita agendada,
/// reprogramada, recordatorio…) con cada medio y cómo le fue en una línea. Si algo no
/// llegó, se dice arriba y qué hacer; nunca códigos del proveedor.
///
/// - Personal: «Avisos al paciente» (`/organizations/{o}/appointments/{a}/notifications`).
/// - Paciente o tutor: «Avisos» (`/users/me/patient/...` o `/users/me/represented/{p}/...`);
///   con la [appointment] y sus preferencias se ve el recordatorio que aún no sale.
class AppointmentNotificationsTimeline extends StatefulWidget {
  const AppointmentNotificationsTimeline.staff({
    super.key,
    required String this.organizationId,
    required this.appointmentId,
    this.now,
  }) : patientId = null,
       appointment = null;

  const AppointmentNotificationsTimeline.subject({
    super.key,
    required this.appointmentId,
    this.patientId,
    this.appointment,
    this.now,
  }) : organizationId = null;

  final String? organizationId;
  final String? patientId;
  final String appointmentId;

  /// La cita, para decir cuándo sale su recordatorio.
  final Appointment? appointment;

  /// Para pruebas: la hora «actual».
  final DateTime Function()? now;

  @override
  State<AppointmentNotificationsTimeline> createState() => _AppointmentNotificationsTimelineState();
}

/// Un aviso con lo que pasó por cada medio.
class _Aviso {
  _Aviso(this.template, this.at);

  final String template;
  final DateTime? at;
  final byChannel = <String, NotificationLogItem>{};

  NotificationLogItem? get failed =>
      byChannel.values.where((n) => n.status == 'FAILED').firstOrNull;
}

/// Lo mejor que le pasó a un medio: si una copia llegó (paciente o tutor), eso se cuenta.
int _rank(String status) => switch (status) {
  'READ' => 6,
  'DELIVERED' => 5,
  'SENT' => 4,
  'SENDING' => 3,
  'PENDING' => 2,
  'SKIPPED' => 1,
  _ => 0,
};

List<_Aviso> _group(List<NotificationLogItem> items) {
  final sorted = [...items]
    ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
  final groups = <_Aviso>[];
  for (final n in sorted) {
    final g = groups
        .where(
          (g) =>
              g.template == n.template &&
              (g.at == null ||
                  n.createdAt == null ||
                  g.at!.difference(n.createdAt!).inMinutes.abs() <= 10),
        )
        .firstOrNull;
    final into = g ?? _Aviso(n.template, n.createdAt);
    if (g == null) groups.add(into);
    final current = into.byChannel[n.channel];
    if (current == null || _rank(n.status) > _rank(current.status)) into.byChannel[n.channel] = n;
  }
  return groups;
}

class _AppointmentNotificationsTimelineState extends State<AppointmentNotificationsTimeline> {
  final _repo = serviceLocator<NotificationsRepository>();
  AppResult<AppointmentNotifications>? _result;
  NotificationPreferences? _prefs;

  bool get _staff => widget.organizationId != null;
  bool get _represented => widget.patientId != null;

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final org = widget.organizationId;
    setState(() => _result = null);
    final results = await Future.wait([
      if (org != null)
        _repo.listStaffAppointmentNotifications(org, widget.appointmentId)
      else
        _repo.listSubjectAppointmentNotifications(
          widget.appointmentId,
          patientId: widget.patientId,
        ),
    ]);
    NotificationPreferences? prefs;
    if (org == null) {
      try {
        final target = widget.patientId == null
            ? const NotificationPreferencesTarget.patient()
            : NotificationPreferencesTarget.represented(widget.patientId!);
        final r = await _repo.getPreferences(target);
        if (r case Success(value: final env)) prefs = env.preferences;
      } catch (_) {
        prefs = null;
      }
    }
    if (!mounted) return;
    setState(() {
      _result = results.first;
      _prefs = prefs;
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = _staff ? 'Avisos al paciente' : 'Avisos';
    final result = _result;
    final Widget body = switch (result) {
      null => const UiCard(child: Center(child: CircularProgressIndicator())),
      FailureResult(failure: final f) => UiNotice(
        tone: UiTone.neutral,
        icon: Icons.cloud_off_outlined,
        body: f is NotificationsFailure && f.isCapabilityDenied
            ? 'No tienes permiso para ver los avisos de esta cita.'
            : 'No pudimos cargar los avisos.',
        action: f is NotificationsFailure && f.isCapabilityDenied
            ? null
            : UiButton(
                label: 'Volver a intentar',
                variant: UiButtonVariant.secondary,
                size: UiButtonSize.sm,
                onPressed: _load,
              ),
      ),
      Success(value: final data) => _content(context, _group(data.notifications)),
    };
    return UiSection(title: title, bare: true, child: body);
  }

  /// Cuándo sale el recordatorio que aún no se envía, y por dónde.
  (String, String)? _scheduled(List<_Aviso> avisos) {
    final a = widget.appointment, p = _prefs;
    if (a == null || p == null || !a.isOpen) return null;
    if (avisos.any((g) => g.template == 'APPOINTMENT_REMINDER')) return null;
    final wa = p.whatsappEnabled && p.hasWhatsappConsent;
    final channels = switch ((p.emailEnabled, wa)) {
      (true, true) => 'Por correo y WhatsApp',
      (true, false) => 'Por correo',
      (false, true) => 'Por WhatsApp',
      (false, false) => null,
    };
    final at = appointmentLocal(a.date, a.time);
    if (channels == null || at == null) return null;
    final now = _now();
    final sendAt = at.subtract(Duration(hours: p.reminderLeadHours));
    if (at.difference(now).inMinutes < 60 || sendAt.isBefore(now)) return null;
    return ('Se enviará ${leadPhrase(p.reminderLeadHours)}, a las ${clock(sendAt)}', channels);
  }

  Widget _content(BuildContext context, List<_Aviso> avisos) {
    final ui = context.ui;
    final now = _now();
    final scheduled = _scheduled(avisos);
    final p = _prefs;
    final allOff = !_staff && p != null && !p.emailEnabled && !p.whatsappEnabled;
    if (avisos.isEmpty && scheduled == null) {
      if (allOff) {
        return UiCard(
          padding: EdgeInsets.zero,
          child: UiEmptyState(
            icon: Icons.notifications_off_outlined,
            title: _represented
                ? 'No le hemos enviado avisos de esta cita'
                : 'No te hemos enviado avisos de esta cita',
            body: _represented
                ? 'Tiene apagados el correo y WhatsApp, así que tampoco le llegará el recordatorio.'
                : 'Tienes apagados el correo y WhatsApp, así que tampoco te llegará el '
                      'recordatorio.',
            action: _represented
                ? null
                : UiButton(
                    label: 'Activar avisos',
                    icon: Icons.notifications_active_outlined,
                    variant: UiButtonVariant.soft,
                    size: UiButtonSize.sm,
                    onPressed: () => context.push('/profile/patient/datos/avisos'),
                  ),
          ),
        );
      }
      return UiCard(
        padding: const EdgeInsets.all(16),
        child: Text(
          _staff
              ? 'Todavía no se le ha enviado ningún aviso de esta cita.'
              : (_represented
                    ? 'Todavía no le hemos enviado avisos de esta cita.'
                    : 'Todavía no te hemos enviado avisos de esta cita.'),
          style: ui.text.support,
        ),
      );
    }
    final failedAviso = avisos.where((g) => g.failed != null).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (failedAviso != null) ...[
          _failedNotice(context, failedAviso),
          const SizedBox(height: 12),
        ],
        UiItemList(
          children: [
            if (scheduled != null)
              UiListItem(
                leading: const UiIconBox(
                  icon: Icons.notifications_active_outlined,
                  tone: UiTone.neutral,
                  size: 36,
                ),
                title: 'Recordatorio',
                detail: scheduled.$1,
                meta: scheduled.$2,
              ),
            for (final g in avisos)
              UiListItem(
                leading: UiIconBox(
                  icon: avisoIcon(g.template),
                  tone: g.failed != null ? UiTone.error : UiTone.brand,
                  size: 36,
                ),
                title: avisoTitleInAppointment(g.template),
                trailing: g.at == null
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(momentLabel(g.at!, now), style: ui.text.meta),
                      ),
                body: _Channels(aviso: g),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _staff
              ? 'Vemos qué se envió y cuándo, no el mensaje ni el correo o teléfono.'
              : 'Los avisos llegan por los medios que activaste en «Avisos y recordatorios».',
          style: ui.text.meta,
        ),
      ],
    );
  }

  Widget _failedNotice(BuildContext context, _Aviso g) {
    final n = g.failed!;
    final reminder = g.template == 'APPOINTMENT_REMINDER';
    final what = reminder ? 'el recordatorio' : 'el aviso «${avisoTitle(g.template)}»';
    final medio = channelWord(n.channel);
    final email = g.byChannel['EMAIL'];
    final emailArrived = n.isWhatsapp && email != null && deliveryWentOut(email.status);
    final noWhatsapp = (n.error ?? '').trim() == '131026';
    if (_staff) {
      final reason = deliveryReason(n)?.why ?? 'El servicio no lo aceptó.';
      return UiNotice(
        tone: UiTone.error,
        icon: Icons.warning_amber_rounded,
        title: '${what[0].toUpperCase()}${what.substring(1)} por $medio no le llegó',
        body: [
          reason,
          if (emailArrived) 'Por correo sí le llegó.',
          if (noWhatsapp) 'Pídele que revise su número en «Mis datos».',
        ].join(' '),
      );
    }
    final you = _represented ? 'le' : 'te';
    final why = noWhatsapp
        ? (_represented
              ? 'Su número no recibe mensajes de WhatsApp.'
              : 'Tu número no recibe mensajes de WhatsApp.')
        : (n.isWhatsapp ? 'WhatsApp no lo entregó.' : 'El servicio de correo no lo aceptó.');
    return UiNotice(
      tone: UiTone.error,
      icon: Icons.warning_amber_rounded,
      title: 'No pudimos enviar$you $what por $medio',
      body: [why, if (emailArrived) 'Por correo sí $you llegó.'].join(' '),
      action: n.isWhatsapp && !_represented
          ? UiButton(
              label: 'Revisar mi número',
              icon: channelIcon('WHATSAPP'),
              variant: UiButtonVariant.secondary,
              size: UiButtonSize.sm,
              onPressed: () => context.push('/profile/patient/datos'),
            )
          : null,
    );
  }
}

/// «Correo: enviado   WhatsApp: leído».
class _Channels extends StatelessWidget {
  const _Channels({required this.aviso});

  final _Aviso aviso;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    Color color(String status) => switch (status) {
      'DELIVERED' || 'READ' => c.success,
      'FAILED' => c.danger,
      'PENDING' || 'SKIPPED' => c.textTertiary,
      _ => c.textSecondary,
    };
    return Wrap(
      spacing: 12,
      runSpacing: 2,
      children: [
        for (final channel in const ['EMAIL', 'WHATSAPP'])
          if (aviso.byChannel[channel] case final n?)
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '${channelName(channel)}: '),
                  TextSpan(
                    text: deliveryStatus(n.status).$1.toLowerCase(),
                    style: TextStyle(color: color(n.status), fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              style: ui.text.support,
            ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../ui/design_system/design_system.dart';
import '../../../scheduling/domain/scheduling_models.dart';
import '../../domain/notifications_models.dart';
import 'notification_labels.dart';

/// Un envío con lo que se sabe de su cita (para nombrar al paciente y la fecha).
class DeliveryDetailArgs {
  const DeliveryDetailArgs({required this.item, this.appointment, this.emailArrived = false});

  final NotificationLogItem item;
  final Appointment? appointment;

  /// El mismo aviso sí salió por correo (para un WhatsApp que no llegó).
  final bool emailArrived;
}

/// Detalle de un envío (etapa 25): qué pasó, por qué no llegó y qué puede hacer la clínica.
/// En el teléfono va en su subpantalla; en ventana ancha, al lado de la lista.
class NotificationDeliveryDetail extends StatelessWidget {
  const NotificationDeliveryDetail({super.key, required this.args, this.now});

  final DeliveryDetailArgs args;
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final n = args.item;
    final a = args.appointment;
    final today = now?.call() ?? DateTime.now();
    final (_, tone) = deliveryStatus(n.status);
    final fg = tone.foreground(c);
    final reason = deliveryReason(n, emailArrived: args.emailArrived);
    final (IconData icon, String title, String text) = switch (n.status) {
      'PENDING' => (
        Icons.hourglass_top_rounded,
        'Por enviar',
        'Está en la fila de salida; suele salir en unos minutos.',
      ),
      'SENDING' => (Icons.send_outlined, 'Enviando', 'Está saliendo en este momento.'),
      'SENT' => (
        Icons.send_outlined,
        'Enviado',
        n.isWhatsapp
            ? 'Salió; WhatsApp aún no confirma que le llegó.'
            : 'El correo salió. Del correo no sabemos si lo abrió.',
      ),
      'DELIVERED' => (
        Icons.check_rounded,
        'Le llegó',
        'WhatsApp confirmó que el mensaje llegó a su teléfono.',
      ),
      'READ' => (Icons.done_all_rounded, 'Lo leyó', 'WhatsApp confirmó que el mensaje se leyó.'),
      'SKIPPED' => (
        Icons.unsubscribe_outlined,
        'No se envió',
        reason?.why ?? 'No había a dónde enviarlo.',
      ),
      _ => (Icons.cancel_outlined, 'No se pudo enviar', reason?.why ?? 'El servicio no lo aceptó.'),
    };
    final created = n.createdAt;
    final when = created == null ? null : momentLabel(created, today);
    final apptAt = a == null ? null : appointmentLocal(a.date, a.time);
    final staff = staffTemplates.contains(n.template);
    final patientName = a?.patientName ?? '';
    final todo = reason?.todo;

    final result = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: tone.container(c), borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 21, color: fg),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: ui.text.item.copyWith(fontSize: 16, color: fg)),
                    const SizedBox(height: 2),
                    Text(text, style: ui.text.support.copyWith(color: uiBodyText(c))),
                  ],
                ),
              ),
            ],
          ),
          if (todo != null) ...[
            const SizedBox(height: 12),
            Container(height: 1, color: fg.withValues(alpha: 0.2)),
            const SizedBox(height: 12),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Qué hacer: ',
                    style: TextStyle(fontWeight: FontWeight.w800, color: c.text),
                  ),
                  TextSpan(text: todo),
                ],
              ),
              style: ui.text.support.copyWith(color: uiBodyText(c)),
            ),
          ],
        ],
      ),
    );

    final data = UiCard(
      padding: const EdgeInsets.all(16),
      child: UiDataGrid(
        children: [
          if (staff)
            const UiDatum(label: 'Para', value: 'Alguien del equipo', wide: true)
          else if (patientName.isNotEmpty)
            UiDatum(label: 'Paciente', value: patientName, wide: true),
          UiDatum(label: 'Por', value: channelName(n.channel)),
          UiDatum(label: 'Fecha', value: when),
          if (apptAt != null)
            UiDatum(
              label: 'De la cita del',
              value: _capFirst(appointmentWhen(apptAt, today)),
              wide: true,
            ),
        ],
      ),
    );

    final hasAppointment = (n.appointmentId ?? '').isNotEmpty;
    final toRecord = (reason?.toRecord ?? false) && (a?.patientId ?? '').isNotEmpty;
    final buttons = [
      if (hasAppointment)
        UiButton(
          label: 'Ver la cita',
          icon: Icons.calendar_month_outlined,
          variant: UiButtonVariant.secondary,
          onPressed: () => context.push('/agenda/cita/${n.appointmentId}'),
        ),
      if (toRecord)
        UiButton(
          label: 'Ir a su ficha',
          icon: Icons.person_outline_rounded,
          variant: UiButtonVariant.secondary,
          onPressed: () => context.push('/patients/${a!.patientId}'),
        ),
    ];

    final medio = channelWord(n.channel);
    final wentOut =
        deliveryWentOut(n.status) ||
        (n.status == 'FAILED' && (n.providerMessageId ?? '').isNotEmpty);
    final finished = n.finalizedAt == null ? null : momentLabel(n.finalizedAt!, today);
    final steps = <_Step>[
      _Step(Icons.description_outlined, UiTone.neutral, 'Se preparó el aviso', when),
      if (n.attempts > 1 && n.status != 'SKIPPED')
        _Step(
          Icons.repeat_rounded,
          UiTone.warning,
          'Lo intentamos ${n.attempts} veces',
          'El servicio no respondía',
        ),
      if (n.status == 'PENDING')
        const _Step(Icons.schedule_rounded, UiTone.warning, 'Esperando su turno para salir'),
      if (n.status == 'SENDING')
        const _Step(Icons.send_outlined, UiTone.info, 'Saliendo en este momento'),
      if (n.status == 'SKIPPED')
        _Step(Icons.unsubscribe_outlined, UiTone.neutral, 'No se envió', reason?.why),
      if (wentOut)
        _Step(
          Icons.send_outlined,
          UiTone.info,
          'Salió por $medio',
          n.status == 'SENT' ? finished : null,
        ),
      if (n.status == 'READ')
        _Step(
          Icons.done_all_rounded,
          UiTone.success,
          'Le llegó y lo leyó',
          ['Lo confirmó WhatsApp', ?finished].join(' · '),
        ),
      if (n.status == 'DELIVERED')
        _Step(
          Icons.check_rounded,
          UiTone.success,
          'Le llegó',
          ['Lo confirmó WhatsApp', ?finished].join(' · '),
        ),
      if (n.status == 'FAILED')
        _Step(
          Icons.cancel_outlined,
          UiTone.error,
          'No le llegó',
          wentOut ? '${n.isWhatsapp ? 'WhatsApp' : 'El correo'} lo rechazó' : reason?.why,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        result,
        const SizedBox(height: 20),
        data,
        if (buttons.isNotEmpty) ...[
          const SizedBox(height: 20),
          Wrap(spacing: 10, runSpacing: 10, children: buttons),
        ],
        const SizedBox(height: 24),
        UiSection(
          title: 'Qué pasó',
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, s) in steps.indexed) _StepRow(step: s, last: i == steps.length - 1),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Por privacidad no guardamos el mensaje ni el correo o teléfono al que se envió.',
          style: ui.text.meta,
        ),
      ],
    );
  }
}

String _capFirst(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

class _Step {
  const _Step(this.icon, this.tone, this.title, [this.detail]);

  final IconData icon;
  final UiTone tone;
  final String title;
  final String? detail;
}

/// Paso de una línea de tiempo vertical: icono, línea hacia el siguiente, título y detalle.
class _StepRow extends StatelessWidget {
  const _StepRow({required this.step, required this.last});

  final _Step step;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final detail = step.detail;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              UiIconBox(icon: step.icon, tone: step.tone, size: 32),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.only(top: 4),
                    constraints: const BoxConstraints(minHeight: 10),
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
                  if (detail != null && detail.isNotEmpty) Text(detail, style: ui.text.meta),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Subpantalla del teléfono con el detalle de un envío (`/notificaciones/envio`). Sin el
/// envío (enlace directo) no hay a quién pedírselo al servidor: se dice y se regresa.
class NotificationDeliveryPage extends StatelessWidget {
  const NotificationDeliveryPage({super.key, this.args, this.now});

  final DeliveryDetailArgs? args;
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context) {
    final args = this.args;
    void back() => context.canPop() ? context.pop() : context.go('/notificaciones');
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        UiSubpageHeader(
          title: args == null ? 'Envío' : avisoTitle(args.item.template),
          backLabel: 'Notificaciones',
          onBack: back,
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: context.uiPagePad),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: args == null
                  ? UiEmptyState(
                      icon: Icons.send_outlined,
                      title: 'No pudimos abrir este envío',
                      body: 'Ábrelo desde la lista de envíos.',
                      action: UiButton(
                        label: 'Ir a Notificaciones',
                        variant: UiButtonVariant.secondary,
                        size: UiButtonSize.sm,
                        onPressed: () => context.go('/notificaciones'),
                      ),
                    )
                  : NotificationDeliveryDetail(args: args, now: now),
            ),
          ),
        ),
      ],
    );
  }
}

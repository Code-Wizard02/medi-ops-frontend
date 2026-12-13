import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../payments/presentation/components/payment_widgets.dart'
    show startAppointmentPayment;
import '../../domain/scheduling_models.dart';
import '../../infrastructure/scheduling_repository.dart';
import '../components/appointment_widgets.dart';
import 'subject_booking_page.dart' show BookedArgs;

/// Una cita del paciente o de un representado (HU-030, HU-031). En el teléfono es una
/// subpantalla sin barras; en la ventana ancha el detalle va a la derecha de la lista.
class SubjectAppointmentPage extends StatefulWidget {
  const SubjectAppointmentPage({
    super.key,
    required this.appointmentId,
    this.patientId,
    this.args,
    this.now,
  });

  final String appointmentId;

  /// Del representado (`?para=`); null si es tuya.
  final String? patientId;
  final SubjectAppointmentArgs? args;
  final DateTime? now;

  @override
  State<SubjectAppointmentPage> createState() => _SubjectAppointmentPageState();
}

class _SubjectAppointmentPageState extends State<SubjectAppointmentPage> {
  final _repo = serviceLocator<SchedulingRepository>();
  SubjectAppointmentArgs? _args;
  bool _missing = false;

  @override
  void initState() {
    super.initState();
    _args = widget.args;
    if (_args == null) _load();
  }

  /// Sin la cita en mano (se recargó la página): se busca en próximas y en el historial.
  Future<void> _load() async {
    final patientId = widget.patientId;
    Appointment? found;
    for (final past in const [false, true]) {
      final r = await _repo.subjectAppointments(patientId: patientId, past: past);
      if (r case Success(value: final page)) {
        found = page.appointments.where((a) => a.appointmentId == widget.appointmentId).firstOrNull;
      }
      if (found != null) break;
    }
    var canManage = true;
    String? name;
    if (patientId != null) {
      final g = await _repo.guardianAgenda();
      if (g case Success(value: final groups)) {
        final mine = groups.where((x) => x.patientId == patientId).firstOrNull;
        canManage = mine?.canManage ?? false;
        name = mine?.patientName;
      }
    }
    if (!mounted) return;
    setState(() {
      if (found == null) {
        _missing = true;
      } else {
        _args = SubjectAppointmentArgs(
          appointment: found,
          patientId: patientId,
          patientName: name,
          canManage: canManage,
        );
      }
    });
  }

  void _back() => context.canPop() ? context.pop() : context.go('/citas');

  @override
  Widget build(BuildContext context) {
    final pad = context.uiPagePad;
    final args = _args;
    final Widget body;
    if (args == null) {
      body = _missing
          ? const UiEmptyState(
              icon: Icons.event_busy_outlined,
              title: 'No encontramos esta cita',
              body: 'Puede que se haya cancelado o que ya no tengas acceso.',
            )
          : const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppointmentHeading(appointment: args.appointment, forName: args.patientName),
          const SizedBox(height: 24),
          SubjectAppointmentDetail(
            args: args,
            now: widget.now,
            onChanged: (a) => setState(
              () => _args = SubjectAppointmentArgs(
                appointment: a,
                patientId: args.patientId,
                patientName: args.patientName,
                canManage: args.canManage,
                price: args.price,
              ),
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(pad, 4, pad, 32),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: UiBackButton(onBack: _back, label: 'Citas'),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: body),
        ),
      ],
    );
  }
}

/// «Cita agendada» (P12): dice qué sigue. Si hay que pagar, deja pagar ya o después.
class BookedPage extends StatelessWidget {
  const BookedPage({super.key, required this.args});

  final BookedArgs? args;

  @override
  Widget build(BuildContext context) {
    final args = this.args;
    if (args == null) {
      // Se recargó la página: la cita ya está en la lista.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.go('/citas');
      });
      return const SizedBox.shrink();
    }
    final a = args.appointment;
    void done() => context.go('/citas');
    final video = a.modality == 'VIDEOCONSULTA';
    final what = video ? 'Videoconsulta' : 'Cita';
    final icon = video ? Icons.videocam_outlined : Icons.event_available_outlined;
    final details = [
      AppointmentSummaryCard(appointment: a, showStatus: a.status != 'PENDING_PAYMENT'),
      if (video) _HowToJoin(appointment: a),
    ];
    return switch (a.status) {
      'PENDING_PAYMENT' => UiResultView(
        icon: icon,
        tone: UiTone.success,
        title: '$what agendada',
        message: 'Falta pagar para confirmarla. Tu horario queda apartado mientras tanto.',
        details: details,
        actions: [
          UiButton(
            label: payLabel(args.price),
            icon: Icons.credit_card_rounded,
            expand: true,
            onPressed: () => startAppointmentPayment(context, a, patientId: args.patientId),
          ),
          UiButton(
            label: 'Pagar después',
            variant: UiButtonVariant.secondary,
            expand: true,
            onPressed: done,
          ),
        ],
      ),
      'SCHEDULED' => UiResultView(
        icon: icon,
        tone: UiTone.success,
        title: '$what agendada',
        message: 'Falta que la clínica la confirme. Tu horario queda apartado mientras tanto.',
        details: details,
        actions: [UiButton(label: 'Listo', expand: true, onPressed: done)],
      ),
      _ => UiResultView(
        icon: video ? Icons.videocam_outlined : Icons.check_circle_outline_rounded,
        tone: UiTone.success,
        title: '$what confirmada',
        message: 'Ya quedó en tus citas.',
        details: details,
        actions: [UiButton(label: 'Listo', expand: true, onPressed: done)],
      ),
    };
  }
}

/// Cómo se entra a una videoconsulta recién agendada: cuándo, dónde y qué tener listo.
class _HowToJoin extends StatelessWidget {
  const _HowToJoin({required this.appointment});

  final Appointment appointment;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final a = appointment;
    final start = DateTime.tryParse('${a.date}T${a.time}');
    final opens = start?.subtract(const Duration(minutes: 15));
    String two(int n) => n.toString().padLeft(2, '0');
    final when = opens == null
        ? 'El día de la cita'
        : DateUtils.isSameDay(opens, DateTime.now())
        ? 'Hoy desde las ${two(opens.hour)}:${two(opens.minute)}'
        : 'El ${longDay(a.date).split(' ').first.toLowerCase()} desde las '
              '${two(opens.hour)}:${two(opens.minute)}';
    final body = ui.text.support.copyWith(color: uiBodyText(c));
    final steps = <InlineSpan>[
      TextSpan(text: '$when, abre la cita en Citas o en el inicio.'),
      TextSpan(
        children: [
          const TextSpan(text: 'Toca '),
          TextSpan(
            text: 'Entrar a la sala',
            style: TextStyle(color: c.text, fontWeight: FontWeight.w800),
          ),
          const TextSpan(text: ': se abre Google Meet.'),
        ],
      ),
      const TextSpan(text: 'Ten listos cámara y micrófono, en un lugar tranquilo.'),
    ];
    return UiCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Cómo entrar', style: ui.text.item.copyWith(fontSize: 15)),
          const SizedBox(height: 12),
          for (final (i, step) in steps.indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: UiTone.brand.container(c),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${i + 1}',
                    style: ui.typography.strong(13, weight: FontWeight.w800, color: c.primary),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text.rich(step, style: body),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

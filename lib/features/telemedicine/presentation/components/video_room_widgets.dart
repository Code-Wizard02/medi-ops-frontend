import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
import '../../../scheduling/domain/scheduling_models.dart' show Appointment;
import '../../domain/telemedicine_models.dart';
import '../../infrastructure/telemedicine_repository.dart';

const _video = 'VIDEOCONSULTA';

/// La cita se puede atender por video: los estados en que la sala admite entrar.
bool isJoinableVideo(Appointment a) =>
    a.modality == _video && (a.status == 'CONFIRMED' || a.status == 'IN_ROOM');

/// Pide el enlace al servidor y lo abre en otra pestaña (HU-035).
Future<void> joinVideoRoom(BuildContext context, Future<AppResult<RoomJoin>> request) async {
  final result = await request;
  if (!context.mounted) return;
  switch (result) {
    case Success(value: final join):
      final ok = await launchUrl(Uri.parse(join.url), webOnlyWindowName: '_blank');
      if (!ok && context.mounted) toast(context, 'No se pudo abrir Google Meet.', error: true);
    case FailureResult(failure: final f):
      toast(context, f.message, error: true);
  }
}

/// La ventana de la sala ya se cerró.
bool _windowPassed(VideoRoom r) => r.closesAt != null && DateTime.now().isAfter(r.closesAt!);

/// Sala de la cita para el personal, arriba del detalle de la cita (HU-034, HU-035).
///
/// Como la ve el paciente: «Falta el enlace» con «Poner enlace», «Sala lista» con el enlace
/// enmascarado, o «No se realizó». El médico de la cita o recepción ponen el enlace de
/// Google Meet; sólo el médico de la cita entra, dentro de la ventana.
class StaffVideoRoomPanel extends StatefulWidget {
  const StaffVideoRoomPanel({
    super.key,
    required this.organizationId,
    required this.appointment,
    this.repository,
    this.onChanged,
  });

  final String organizationId;
  final Appointment appointment;
  final TelemedicineRepository? repository;

  /// Se llama al guardar un enlace (la agenda vuelve a revisar sus avisos).
  final VoidCallback? onChanged;

  @override
  State<StaffVideoRoomPanel> createState() => _StaffVideoRoomPanelState();
}

class _StaffVideoRoomPanelState extends State<StaffVideoRoomPanel> {
  late final TelemedicineRepository _repo =
      widget.repository ?? serviceLocator<TelemedicineRepository>();
  VideoRoom? _room;
  bool _failed = false;

  String get _org => widget.organizationId;
  String get _id => widget.appointment.appointmentId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    final result = await _repo.staffRoom(_org, _id);
    if (!mounted) return;
    setState(() {
      switch (result) {
        case Success(value: final room):
          _room = room;
        case FailureResult():
          _failed = true;
      }
    });
  }

  String get _first {
    final name = widget.appointment.patientName.trim();
    return name.isEmpty ? 'El paciente' : name.split(' ').first;
  }

  Future<void> _setLink() async {
    final room = await showUiSheet<VideoRoom>(
      context: context,
      isScrollControlled: true,
      builder: (_) => MeetLinkSheet(
        organizationId: _org,
        appointment: widget.appointment,
        room: _room,
        repository: _repo,
      ),
    );
    if (room == null || !mounted) return;
    setState(() => _room = room);
    final opens = room.opensAt;
    toast(
      context,
      opens == null
          ? 'Listo: $_first podrá entrar 15 minutos antes.'
          : 'Listo: $_first podrá entrar desde las ${formatClock(opens)}.',
    );
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final room = _room;
    final now = DateTime.now();
    final window = room?.opensAt != null && room?.closesAt != null
        ? 'Sala abierta de ${formatClock(room!.opensAt)} a ${formatClock(room.closesAt)} · '
              'No se graba'
        : null;

    if (room == null) {
      return _RoomCard(
        tone: UiTone.neutral,
        icon: _failed ? Icons.videocam_off_outlined : Icons.videocam_outlined,
        loading: !_failed,
        title: _failed ? 'No pudimos revisar la sala' : 'Revisando la sala…',
        body: Text(
          _failed ? 'Revisa tu conexión e inténtalo de nuevo.' : 'Un momento.',
          style: ui.text.support.copyWith(color: uiBodyText(ui.colors)),
        ),
        action: _failed
            ? UiButton(
                label: 'Volver a revisar',
                icon: Icons.refresh_rounded,
                variant: UiButtonVariant.secondary,
                expand: true,
                onPressed: _load,
              )
            : null,
      );
    }

    final passed = _windowPassed(room);
    final bodyStyle = ui.text.support.copyWith(color: uiBodyText(ui.colors));

    if (!room.hasLink && passed) {
      return _RoomCard(
        tone: UiTone.error,
        icon: Icons.videocam_off_outlined,
        title: 'La videoconsulta no se realizó',
        body: Text(
          'Nadie puso el enlace de Meet y la sala cerró a las ${formatClock(room.closesAt)}. '
          'Reprográmala para darle otra hora a $_first.',
          style: bodyStyle,
        ),
      );
    }

    if (!room.hasLink) {
      final opens = room.opensAt;
      final opensText = opens == null
          ? ''
          : now.isBefore(opens)
          ? ' La sala abre a las ${formatClock(opens)}.'
          : ' La sala ya está abierta.';
      final doctor = widget.appointment.doctorLabel;
      return _RoomCard(
        tone: UiTone.warning,
        icon: Icons.link_rounded,
        title: 'Falta el enlace de Google Meet',
        body: Text(
          !room.canEdit
              ? '$_first no podrá entrar hasta que el médico lo ponga.$opensText'
              : room.participant
              ? '$_first no podrá entrar hasta que lo pongas.$opensText'
              : '$_first no podrá entrar hasta que alguien lo ponga. Puedes ponerlo tú; a la '
                    'sala sólo entra $doctor.',
          style: bodyStyle,
        ),
        action: room.canEdit
            ? UiButton(
                label: 'Poner enlace',
                icon: Icons.link_rounded,
                variant: UiButtonVariant.secondary,
                expand: true,
                onPressed: _setLink,
              )
            : null,
      );
    }

    final setBy = (room.setByName ?? '').trim();
    final setAt = room.setAt;
    final setLine = setBy.isEmpty && setAt == null
        ? null
        : [
            'Lo puso ${setBy.isEmpty ? 'alguien del equipo' : setBy}',
            if (setAt != null)
              DateUtils.isSameDay(setAt, now)
                  ? 'hoy a las ${formatClock(setAt)}'
                  : 'el ${formatMoment(setAt).split(' ').first} a las ${formatClock(setAt)}',
          ].join(' ');
    final String? joinReason = room.canJoin
        ? null
        : passed
        ? 'La sala ya cerró'
        : room.appointmentStatus != 'CONFIRMED' && room.appointmentStatus != 'IN_ROOM'
        ? 'La cita no está confirmada'
        : 'Abre 15 minutos antes de la cita';
    return _RoomCard(
      tone: passed ? UiTone.neutral : UiTone.brand,
      icon: passed ? Icons.videocam_off_outlined : Icons.videocam_outlined,
      title: passed ? 'La videoconsulta terminó' : 'Sala lista en Google Meet',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((room.linkHint ?? '').isNotEmpty)
            Text(
              room.linkHint!,
              style: bodyStyle.copyWith(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
                color: ui.colors.text,
              ),
            ),
          if (setLine != null) Text('$setLine.', style: bodyStyle),
        ],
      ),
      action: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (room.participant && !passed)
            UiButton(
              label: 'Entrar a la sala',
              icon: Icons.videocam_outlined,
              expand: true,
              reason: joinReason,
              onPressed: room.canJoin
                  ? () => joinVideoRoom(context, _repo.joinAsStaff(_org, _id))
                  : null,
            ),
          if (room.canEdit && !passed) ...[
            const SizedBox(height: 4),
            UiButton(
              label: 'Cambiar enlace',
              variant: UiButtonVariant.text,
              size: UiButtonSize.sm,
              expand: true,
              onPressed: _setLink,
            ),
          ],
        ],
      ),
      footer: passed ? null : window,
    );
  }
}

/// El recuadro de color de la sala: icono, título, texto, acciones y un pie.
class _RoomCard extends StatelessWidget {
  const _RoomCard({
    required this.tone,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
    this.footer,
    this.loading = false,
  });

  final UiTone tone;
  final IconData icon;
  final String title;
  final Widget body;
  final Widget? action;
  final String? footer;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final fg = tone.foreground(c);
    return Container(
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
                child: loading
                    ? Padding(
                        padding: const EdgeInsets.all(11),
                        child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                      )
                    : Icon(icon, size: 21, color: fg),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: ui.text.item.copyWith(
                        fontSize: 16,
                        color: tone == UiTone.neutral ? c.text : fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    body,
                  ],
                ),
              ),
            ],
          ),
          if (action != null) ...[const SizedBox(height: 14), action!],
          if (footer != null) ...[
            const SizedBox(height: 6),
            Text(footer!, textAlign: TextAlign.center, style: ui.text.meta),
          ],
        ],
      ),
    );
  }
}

/// «Enlace de la videoconsulta»: crear la reunión en Meet y pegar su enlace. Devuelve la
/// sala ya guardada.
class MeetLinkSheet extends StatefulWidget {
  const MeetLinkSheet({
    super.key,
    required this.organizationId,
    required this.appointment,
    required this.repository,
    this.room,
  });

  final String organizationId;
  final Appointment appointment;
  final TelemedicineRepository repository;
  final VideoRoom? room;

  @override
  State<MeetLinkSheet> createState() => _MeetLinkSheetState();
}

class _MeetLinkSheetState extends State<MeetLinkSheet> {
  final _link = TextEditingController();
  bool _saving = false;
  String? _serverError;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _serverError = null;
    });
    final result = await widget.repository.setLink(
      widget.organizationId,
      widget.appointment.appointmentId,
      _link.text.trim(),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    switch (result) {
      case Success(value: final room):
        Navigator.of(context).pop(room);
      case FailureResult(failure: final f):
        final code = f is TelemedicineFailure ? f.code : null;
        setState(
          () => _serverError = switch (code) {
            'ENLACE_EN_USO' => 'Ese enlace ya es de otra cita. Crea una reunión nueva para esta.',
            'DATOS_INVALIDOS' => _notMeet,
            _ => f.message,
          },
        );
    }
  }

  static const _notMeet =
      'Ese enlace no es de Google Meet. Se ve así: meet.google.com/abc-defg-hij';

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    final a = widget.appointment;
    final room = widget.room;
    final first = a.patientName.trim().isEmpty
        ? 'el paciente'
        : a.patientName.trim().split(' ').first;
    final text = _link.text.trim();
    final valid = meetCodeOf(text) != null;
    final error = _serverError ?? (text.isNotEmpty && !valid ? _notMeet : null);
    final missing = text.isEmpty
        ? 'Pega el enlace de la reunión'
        : !valid
        ? 'Tiene que ser de Google Meet'
        : _serverError != null
        ? 'Pega el enlace de una reunión nueva'
        : null;
    final start = a.start;
    final when = start == null
        ? ''
        : DateUtils.isSameDay(start, DateTime.now())
        ? 'hoy a las ${formatClock(start)}'
        : 'el ${formatMoment(start).split(' ').first} a las ${formatClock(start)}';
    final window = room?.opensAt != null && room?.closesAt != null
        ? ', de ${formatClock(room!.opensAt)} a ${formatClock(room.closesAt)}'
        : ', dentro del horario de la cita';

    Widget step(int n, String title, Widget child) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: UiTone.brand.container(ui.colors),
            shape: BoxShape.circle,
          ),
          child: Text(
            '$n',
            style: ui.text.meta.copyWith(
              color: ui.colors.primary,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(title, style: ui.text.item.copyWith(fontSize: 15)),
              ),
              const SizedBox(height: 8),
              child,
            ],
          ),
        ),
      ],
    );

    return UiSheet(
      title: 'Enlace de la videoconsulta',
      subtitle: [patientLabelOf(a), when].where((s) => s.isNotEmpty).join(' · '),
      actions: [
        UiButton(
          label: 'Cancelar',
          variant: UiButtonVariant.secondary,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Guardar enlace',
          expand: !wide,
          reason: missing,
          loading: _saving,
          onPressed: missing == null && !_saving ? _save : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          step(
            1,
            'Crea la reunión en Google Meet',
            Align(
              alignment: Alignment.centerLeft,
              child: UiButton(
                label: 'Abrir Google Meet',
                icon: Icons.open_in_new_rounded,
                variant: UiButtonVariant.secondary,
                size: UiButtonSize.sm,
                onPressed: () => launchUrl(
                  Uri.parse('https://meet.google.com/new'),
                  webOnlyWindowName: '_blank',
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          step(
            2,
            'Copia su enlace y pégalo aquí',
            UiField(
              label: 'Enlace de Google Meet',
              controller: _link,
              hint: 'meet.google.com/abc-defg-hij',
              prefixIcon: Icons.link_rounded,
              suffix: valid && _serverError == null
                  ? Icon(Icons.check_rounded, size: 18, color: ui.colors.success)
                  : null,
              error: error,
              help: 'Sólo lo reciben tú y $first$window. No se graba.',
              keyboardType: TextInputType.url,
              autofocus: true,
              onChanged: (_) => setState(() => _serverError = null),
              onSubmitted: (_) {
                if (missing == null && !_saving) _save();
              },
            ),
          ),
        ],
      ),
    );
  }
}

String patientLabelOf(Appointment a) => a.patientName.isNotEmpty ? a.patientName : 'Paciente';

/// Sala de la videoconsulta en el detalle de la cita del paciente o del tutor que gestiona
/// sus citas (HU-035): si se puede entrar y, si no, por qué y cuándo. Las condiciones ya
/// se aceptaron al agendar; aquí sólo se pueden volver a ver.
class SubjectVideoRoomCard extends StatefulWidget {
  const SubjectVideoRoomCard({
    super.key,
    required this.appointment,
    this.patientId,
    this.patientName,
    this.now,
    this.onEnded,
  });

  final Appointment appointment;

  /// Se llama si la ventana de la sala ya pasó: ya no tiene caso cambiarla ni cancelarla.
  final VoidCallback? onEnded;

  /// El representado, si quien entra es su tutor.
  final String? patientId;
  final String? patientName;

  /// Para pruebas: la hora actual.
  final DateTime? now;

  @override
  State<SubjectVideoRoomCard> createState() => _SubjectVideoRoomCardState();
}

enum _Room { loading, failed, open, before, noLink, missed, ended, noPermission }

class _SubjectVideoRoomCardState extends State<SubjectVideoRoomCard> {
  final _repo = serviceLocator<TelemedicineRepository>();
  AppResult<VideoRoom>? _result;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_result != null) setState(() => _result = null);
    final r = await _repo.subjectRoom(
      widget.appointment.appointmentId,
      patientId: widget.patientId,
    );
    if (!mounted) return;
    setState(() => _result = r);
    if (r case Success(value: final room)) {
      final state = _state(room);
      if (state == _Room.missed || state == _Room.ended) widget.onEnded?.call();
    }
  }

  DateTime get _now => widget.now ?? DateTime.now();

  _Room _state(VideoRoom? room) {
    if (_result == null) return _Room.loading;
    if (room == null) return _Room.failed;
    if (!room.participant) return _Room.noPermission;
    if (room.canJoin) return _Room.open;
    final opens = room.opensAt;
    if (opens != null && _now.isBefore(opens)) return _Room.before;
    final closes = room.closesAt;
    final passed = closes != null && _now.isAfter(closes);
    if (!room.hasLink) return passed ? _Room.missed : _Room.noLink;
    return passed ? _Room.ended : _Room.before;
  }

  /// «2 h 10 min», «45 min».
  static String _wait(Duration d) {
    final m = (d.inSeconds / 60).ceil();
    if (m < 60) return '$m min';
    final h = m ~/ 60;
    final rest = m % 60;
    return rest == 0 ? '$h h' : '$h h $rest min';
  }

  void _join() => joinVideoRoom(
    context,
    _repo.joinAsSubject(widget.appointment.appointmentId, patientId: widget.patientId),
  );

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final room = switch (_result) {
      Success(value: final r) => r,
      _ => null,
    };
    final state = _state(room);
    final first = widget.patientName?.split(' ').first;
    final opens = room?.opensAt;
    final opensToday = opens != null && DateUtils.isSameDay(opens, _now);
    final joinButton = UiButton(
      label: 'Entrar a la sala',
      icon: Icons.videocam_outlined,
      expand: true,
      onPressed: state == _Room.open ? _join : null,
    );
    final (UiTone tone, IconData icon, String title, String body, Widget? action) = switch (state) {
      _Room.loading => (
        UiTone.neutral,
        Icons.videocam_outlined,
        'Revisando la sala…',
        'Un momento.',
        null,
      ),
      _Room.failed => (
        UiTone.neutral,
        Icons.videocam_off_outlined,
        'No pudimos revisar la sala',
        'Revisa tu conexión e inténtalo de nuevo.',
        UiButton(
          label: 'Volver a revisar',
          icon: Icons.refresh_rounded,
          variant: UiButtonVariant.secondary,
          expand: true,
          onPressed: _load,
        ),
      ),
      _Room.open => (
        UiTone.brand,
        Icons.videocam_outlined,
        'La sala está abierta',
        first == null
            ? 'Tu médico te espera en Google Meet.'
            : 'Entras con $first; su médico los espera en Google Meet.',
        joinButton,
      ),
      _Room.before => (
        UiTone.info,
        Icons.schedule_rounded,
        opens == null
            ? 'La sala abre 15 minutos antes'
            : opensToday
            ? 'La sala abre a las ${formatClock(opens)}'
            : 'La sala abre el ${_weekday(opens)} a las ${formatClock(opens)}',
        opens != null && opensToday
            ? 'Faltan ${_wait(opens.difference(_now))}. Entra desde aquí o desde el inicio.'
            : '15 minutos antes de la hora. Entra desde aquí o desde el inicio.',
        opensToday ? joinButton : null,
      ),
      _Room.noLink => (
        UiTone.warning,
        Icons.schedule_rounded,
        first == null ? 'Tu médico aún no abre la sala' : 'El médico aún no abre la sala',
        'Cuando comparta el enlace de Google Meet podrás entrar desde aquí. Si ya es la hora, '
            'espera unos minutos.',
        UiButton(
          label: 'Volver a revisar',
          icon: Icons.refresh_rounded,
          variant: UiButtonVariant.secondary,
          expand: true,
          onPressed: _load,
        ),
      ),
      _Room.missed => (
        UiTone.error,
        Icons.videocam_off_outlined,
        'La videoconsulta no se realizó',
        '${first == null ? 'Tu médico' : 'El médico'} no compartió el enlace de la sala. '
            'Comunícate con la clínica para agendarla de nuevo.',
        null,
      ),
      _Room.ended => (
        UiTone.neutral,
        Icons.videocam_off_outlined,
        'La videoconsulta terminó',
        'La sala se cerró a las ${formatClock(room?.closesAt)}.',
        null,
      ),
      _Room.noPermission => (
        UiTone.neutral,
        Icons.lock_outline_rounded,
        'No puedes entrar por ${first ?? 'esta persona'}',
        'Para entrar a la sala necesitas el permiso de gestionar las citas de '
            '${widget.patientName ?? 'tu representado'}.',
        null,
      ),
    };
    final showTerms = state == _Room.open || state == _Room.before;
    final fg = tone.foreground(c);
    return Container(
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
                child: state == _Room.loading
                    ? Padding(
                        padding: const EdgeInsets.all(11),
                        child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                      )
                    : Icon(icon, size: 21, color: fg),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: ui.text.item.copyWith(
                        fontSize: 16,
                        color: tone == UiTone.neutral ? c.text : fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(body, style: ui.text.support.copyWith(color: uiBodyText(c))),
                  ],
                ),
              ),
            ],
          ),
          if (action != null) ...[const SizedBox(height: 14), action],
          if (showTerms) ...[
            const SizedBox(height: 10),
            if (state == _Room.open)
              Text(
                [
                  'Se abre en otra pestaña',
                  if (room?.closesAt != null) 'Hasta las ${formatClock(room!.closesAt)}',
                  'No se graba',
                ].join(' · '),
                textAlign: TextAlign.center,
                style: ui.text.meta,
              ),
            Center(
              child: UiPressable(
                onTap: () => showTelemedicineTerms(context),
                focusRadius: ui.shape.pillRadius,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Text(
                    'Ver condiciones',
                    style: ui.text.meta.copyWith(color: c.primary, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static const _weekdays = [
    'lunes',
    'martes',
    'miércoles',
    'jueves',
    'viernes',
    'sábado',
    'domingo',
  ];

  static String _weekday(DateTime d) => _weekdays[d.weekday - 1];
}

/// El renglón de una videoconsulta en la agenda del personal con su aviso (HU-034):
/// «· falta el enlace» antes de la hora y «· no se realizó» si la sala cerró sin enlace.
/// Sólo consulta la sala de las videoconsultas de las próximas 24 horas o de hoy.
class VideoLinkAgendaTag extends StatefulWidget {
  const VideoLinkAgendaTag({
    super.key,
    required this.organizationId,
    required this.appointment,
    required this.label,
  });

  final String organizationId;
  final Appointment appointment;

  /// Lo que dice la fila («Videoconsulta»); el aviso va detrás.
  final String label;

  /// Vale la pena consultar la sala de esta cita.
  static bool applies(Appointment a) {
    if (a.modality != _video) return false;
    if (!const {'SCHEDULED', 'CONFIRMED', 'IN_ROOM'}.contains(a.status)) return false;
    final start = a.start;
    if (start == null) return false;
    final now = DateTime.now();
    final end = a.end ?? start.add(Duration(minutes: a.durationMin));
    return start.isBefore(now.add(const Duration(hours: 24))) &&
        end.isAfter(now.subtract(const Duration(hours: 12)));
  }

  @override
  State<VideoLinkAgendaTag> createState() => _VideoLinkAgendaTagState();
}

class _VideoLinkAgendaTagState extends State<VideoLinkAgendaTag> {
  VideoRoom? _room;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await serviceLocator<TelemedicineRepository>().staffRoom(
      widget.organizationId,
      widget.appointment.appointmentId,
    );
    if (!mounted) return;
    if (result case Success(value: final room)) setState(() => _room = room);
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final room = _room;
    final (String? tag, Color color) = room == null || room.hasLink
        ? (null, ui.colors.warning)
        : _windowPassed(room)
        ? ('· no se realizó', ui.colors.danger)
        : ('· falta el enlace', ui.colors.warning);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: widget.label),
          if (tag != null)
            TextSpan(
              text: ' $tag',
              style: TextStyle(color: color, fontWeight: FontWeight.w700),
            ),
        ],
      ),
      style: ui.text.support,
    );
  }
}

/// Las condiciones de la videoconsulta en renglones cortos con su icono (HU-034).
List<(IconData, String)> telemedicineTermPoints({bool forPatient = true}) => [
  (Icons.videocam_outlined, 'Es por Google Meet, fuera de MediOps, y no se graba.'),
  (
    Icons.medical_services_outlined,
    forPatient
        ? 'Es informativa: si tu médico lo indica, tendrás que ir a consulta presencial.'
        : 'Es informativa: si el médico lo indica, el paciente tendrá que ir a consulta '
              'presencial.',
  ),
  (Icons.wifi_rounded, 'Se necesita conexión estable, cámara y micrófono.'),
  (Icons.schedule_rounded, 'La sala abre 15 minutos antes de la hora y sólo para la cita.'),
];

/// Los renglones de [telemedicineTermPoints].
class TelemedicineTermsList extends StatelessWidget {
  const TelemedicineTermsList({super.key, this.forPatient = true});

  final bool forPatient;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final points = telemedicineTermPoints(forPatient: forPatient);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (icon, text)) in points.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UiIconBox(icon: icon, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(text, style: ui.text.support.copyWith(color: uiBodyText(ui.colors))),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Las condiciones en un diálogo, para volver a leerlas desde la sala.
Future<void> showTelemedicineTerms(BuildContext context) => showUiDialog<void>(
  context: context,
  useRootNavigator: true,
  builder: (dialog) => uiAlertDialog(
    dialog,
    title: const Text('Condiciones de la videoconsulta'),
    content: const SizedBox(width: 400, child: TelemedicineTermsList()),
    actions: [uiDialogAction(dialog, 'Entendido', () => Navigator.of(dialog).pop())],
  ),
);

/// Condiciones de la videoconsulta antes de reservar (HU-034), al final del formulario:
/// quien reserva para sí o para su representado las acepta en la misma tarjeta; el
/// personal se las comunica al paciente.
class TelemedicineTermsNotice extends StatelessWidget {
  const TelemedicineTermsNotice({
    super.key,
    required this.required,
    required this.accepted,
    required this.onChanged,
  });

  final bool required;
  final bool accepted;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return UiCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TelemedicineTermsList(forPatient: required),
          ),
          Divider(height: 1, thickness: 1, color: uiSubtleBorder(ui.colors)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: required
                ? UiCheckRow(
                    value: accepted,
                    onChanged: onChanged,
                    label: 'Leí y acepto las condiciones de la videoconsulta',
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Comunícale estas condiciones al paciente al agendar.',
                      style: ui.text.support,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

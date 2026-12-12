import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
import '../../../scheduling/domain/scheduling_models.dart' show Appointment, formatDay;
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

String _windowText(VideoRoom r) {
  if (r.opensAt == null || r.closesAt == null) return '';
  return 'La sala se abre a las ${formatClock(r.opensAt)} y se cierra a las '
      '${formatClock(r.closesAt)}. No se graba.';
}

/// La ventana de la sala ya se cerró.
bool _windowPassed(VideoRoom r) => r.closesAt != null && DateTime.now().isAfter(r.closesAt!);

/// La cita terminó sin que nadie registrara el enlace de Meet: no hubo videoconsulta.
bool _missedWithoutLink(VideoRoom r) => !r.hasLink && _windowPassed(r);

const _missedText =
    'La videoconsulta no se realizó: nunca se registró el enlace de Google Meet.';

String _whyClosed(VideoRoom r) {
  if (!r.hasLink) {
    return _missedWithoutLink(r)
        ? _missedText
        : 'El médico todavía no registra el enlace de Google Meet. Cuando lo haga podrás '
              'unirte desde aquí.';
  }
  if (r.appointmentStatus != 'CONFIRMED' && r.appointmentStatus != 'IN_ROOM') {
    return 'La cita no está confirmada.';
  }
  final now = DateTime.now();
  if (r.opensAt != null && now.isBefore(r.opensAt!)) {
    return 'Podrás entrar desde las ${formatClock(r.opensAt)}.';
  }
  return 'La videoconsulta ya terminó.';
}

/// Sala de la cita para el personal, dentro del detalle de la cita (HU-034, HU-035).
///
/// El médico de la cita o recepción capturan el enlace de Google Meet; sólo el médico
/// de la cita entra, dentro de la ventana. El enlace completo nunca se muestra aquí.
class StaffVideoRoomPanel extends StatefulWidget {
  const StaffVideoRoomPanel({super.key, required this.organizationId, required this.appointment});

  final String organizationId;
  final Appointment appointment;

  @override
  State<StaffVideoRoomPanel> createState() => _StaffVideoRoomPanelState();
}

class _StaffVideoRoomPanelState extends State<StaffVideoRoomPanel> {
  final _repo = serviceLocator<TelemedicineRepository>();
  final _link = TextEditingController();
  VideoRoom? _room;
  String? _error;
  bool _editing = false;
  bool _saving = false;

  String get _org => widget.organizationId;
  String get _id => widget.appointment.appointmentId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final result = await _repo.staffRoom(_org, _id);
    if (!mounted) return;
    setState(() {
      switch (result) {
        case Success(value: final room):
          _room = room;
          _error = null;
          _editing = !room.hasLink && room.canEdit && !_windowPassed(room);
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  Future<void> _save() async {
    if (meetCodeOf(_link.text) == null) return;
    setState(() => _saving = true);
    final result = await _repo.setLink(_org, _id, _link.text.trim());
    if (!mounted) return;
    setState(() => _saving = false);
    switch (result) {
      case Success(value: final room):
        toast(context, 'Enlace de la videoconsulta guardado.');
        _link.clear();
        setState(() {
          _room = room;
          _editing = false;
        });
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final room = _room;
    final valid = meetCodeOf(_link.text) != null;
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space12),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.video, size: 16, color: colors.primary),
              AppDimensions.hGap8,
              Expanded(child: Text('Videoconsulta', style: AppTypography.labelMedium(context))),
              if (room != null && room.hasLink && room.canEdit && !_editing)
                ShadButton.ghost(
                  size: ShadButtonSize.sm,
                  onPressed: () => setState(() => _editing = true),
                  child: const Text('Cambiar enlace'),
                ),
            ],
          ),
          AppDimensions.gap4,
          if (_error != null)
            Text(_error!, style: muted)
          else if (room == null)
            const Padding(
              padding: EdgeInsets.all(AppDimensions.space8),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            if (_missedWithoutLink(room))
              _MissedNotice(text: _missedText)
            else
              Text(
                room.hasLink
                    ? 'Sala de Google Meet registrada (${room.linkHint ?? ''})'
                          '${(room.setByName ?? '').isNotEmpty ? ' por ${room.setByName}' : ''}.'
                    : 'Sin enlace de Google Meet todavía. El paciente no podrá entrar hasta '
                          'que se registre.',
                style: room.hasLink ? muted : muted.copyWith(color: colors.warning),
              ),
            if (_windowText(room).isNotEmpty) Text(_windowText(room), style: muted),
            if (_editing) ...[
              AppDimensions.gap8,
              ShadInput(
                controller: _link,
                placeholder: const Text('https://meet.google.com/xxx-xxxx-xxx'),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _save(),
              ),
              if (_link.text.trim().isNotEmpty && !valid)
                Padding(
                  padding: const EdgeInsets.only(top: AppDimensions.space4),
                  child: Text(
                    'Pega un enlace de Google Meet: https://meet.google.com/xxx-xxxx-xxx.',
                    style: muted.copyWith(color: colors.error),
                  ),
                ),
              AppDimensions.gap4,
              Text(
                'Crea la reunión en Google Meet y pega aquí su enlace. Sólo lo reciben el '
                'médico y el paciente, dentro del horario de la cita.',
                style: muted,
              ),
              AppDimensions.gap8,
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (room.hasLink)
                    ShadButton.ghost(
                      size: ShadButtonSize.sm,
                      onPressed: () => setState(() {
                        _editing = false;
                        _link.clear();
                      }),
                      child: const Text('Descartar'),
                    ),
                  ShadButton.outline(
                    size: ShadButtonSize.sm,
                    onPressed: valid && !_saving ? _save : null,
                    child: const Text('Guardar enlace'),
                  ),
                ],
              ),
            ],
            // Sin enlace no hay sala: no se ofrece «Unirse» (sólo el motivo).
            if (room.participant && room.hasLink) ...[
              AppDimensions.gap8,
              Align(
                alignment: Alignment.centerLeft,
                child: ShadButton(
                  size: ShadButtonSize.sm,
                  leading: const Icon(LucideIcons.video, size: 14),
                  onPressed: room.canJoin
                      ? () => joinVideoRoom(context, _repo.joinAsStaff(_org, _id))
                      : null,
                  child: const Text('Unirse a la videoconsulta'),
                ),
              ),
              if (!room.canJoin) Text(_whyClosed(room), style: muted),
            ],
          ],
        ],
      ),
    );
  }
}

/// Botón «Videoconsulta» de una cita del paciente o del representado (HU-035).
class SubjectVideoRoomButton extends StatelessWidget {
  const SubjectVideoRoomButton({super.key, required this.appointment, this.patientId});

  final Appointment appointment;
  final String? patientId;

  @override
  Widget build(BuildContext context) => ShadButton.ghost(
    size: ShadButtonSize.sm,
    leading: const Icon(LucideIcons.video, size: 14),
    onPressed: () => SubjectVideoRoomDialog.show(context, appointment, patientId: patientId),
    child: const Text('Videoconsulta'),
  );
}

/// Estado de la sala y entrada para el paciente o el tutor con `manageAppointments`.
class SubjectVideoRoomDialog extends StatefulWidget {
  const SubjectVideoRoomDialog({super.key, required this.appointment, this.patientId});

  final Appointment appointment;
  final String? patientId;

  static Future<void> show(BuildContext context, Appointment appointment, {String? patientId}) =>
      showShadDialog<void>(
        context: context,
        builder: (_) => SubjectVideoRoomDialog(appointment: appointment, patientId: patientId),
      );

  @override
  State<SubjectVideoRoomDialog> createState() => _SubjectVideoRoomDialogState();
}

class _SubjectVideoRoomDialogState extends State<SubjectVideoRoomDialog> {
  final _repo = serviceLocator<TelemedicineRepository>();
  late Future<AppResult<VideoRoom>> _future;

  @override
  void initState() {
    super.initState();
    _future = _repo.subjectRoom(widget.appointment.appointmentId, patientId: widget.patientId);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final a = widget.appointment;
    return ShadDialog(
      title: const Text('Videoconsulta'),
      description: Text('${formatDay(a.date)} · ${a.time} con ${a.doctorLabel}'),
      constraints: const BoxConstraints(maxWidth: 480),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
        FutureBuilder<AppResult<VideoRoom>>(
          future: _future,
          builder: (context, snapshot) {
            final room = switch (snapshot.data) {
              Success(value: final r) => r,
              _ => null,
            };
            // Sin enlace no hay sala a la cual unirse.
            if (room != null && !room.hasLink) return const SizedBox.shrink();
            return ShadButton(
              leading: const Icon(LucideIcons.video, size: 14),
              onPressed: room != null && room.canJoin
                  ? () => joinVideoRoom(
                      context,
                      _repo.joinAsSubject(a.appointmentId, patientId: widget.patientId),
                    )
                  : null,
              child: const Text('Unirse a la videoconsulta'),
            );
          },
        ),
      ],
      child: FutureBuilder<AppResult<VideoRoom>>(
        future: _future,
        builder: (context, snapshot) => switch (snapshot.connectionState == ConnectionState.done
            ? snapshot.data
            : null) {
          null => const Padding(
            padding: EdgeInsets.all(AppDimensions.space16),
            child: Center(child: CircularProgressIndicator()),
          ),
          FailureResult(failure: final f) => Text(f.message, style: muted),
          Success(value: final room) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_windowText(room).isNotEmpty) Text(_windowText(room)),
              AppDimensions.gap8,
              if (!room.participant)
                Text(
                  'Para entrar por tu representado necesitas el permiso de gestionar '
                  'sus citas.',
                  style: muted,
                )
              else if (_missedWithoutLink(room))
                _MissedNotice(text: _missedText)
              else if (!room.canJoin)
                Text(_whyClosed(room), style: muted)
              else
                Text('La sala está abierta. Se abrirá Google Meet en otra pestaña.', style: muted),
              AppDimensions.gap8,
              Text(telemedicineTerms, style: muted),
            ],
          ),
        },
      ),
    );
  }
}

/// Aviso destacado de una videoconsulta que no se realizó por falta de enlace.
class _MissedNotice extends StatelessWidget {
  const _MissedNotice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space8),
      decoration: BoxDecoration(
        color: colors.error.withValues(alpha: 0.10),
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.videoOff, size: 16, color: colors.error),
          AppDimensions.hGap8,
          Expanded(
            child: Text(text, style: AppTypography.bodySmall(context).copyWith(color: colors.error)),
          ),
        ],
      ),
    );
  }
}

/// Etiqueta de la agenda del personal para una videoconsulta sin enlace de Meet (HU-034):
/// avisa antes de que el paciente llegue a la sala y, si la hora pasó, que no se realizó.
/// Sólo consulta la sala de las videoconsultas de las próximas 24 horas o de hoy.
class VideoLinkAgendaTag extends StatefulWidget {
  const VideoLinkAgendaTag({super.key, required this.organizationId, required this.appointment});

  final String organizationId;
  final Appointment appointment;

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
    final room = _room;
    if (room == null || room.hasLink) return const SizedBox.shrink();
    final now = DateTime.now();
    final opens = room.opensAt ??
        widget.appointment.start?.subtract(const Duration(minutes: 15));
    final (label, type) = _windowPassed(room)
        ? ('No se realizó · sin enlace', StatusType.error)
        : (opens != null && !now.isBefore(opens))
        ? ('Falta el enlace de Meet', StatusType.error)
        : ('Sin enlace de Meet', StatusType.warning);
    return StatusBadge(label: label, type: type);
  }
}

/// Condiciones de la videoconsulta antes de reservar (HU-034). Quien reserva para sí o
/// para su representado tiene que aceptarlas; el personal las comunica.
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
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space12),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.video, size: 16, color: colors.primary),
              AppDimensions.hGap8,
              Text('Condiciones de la videoconsulta', style: AppTypography.labelMedium(context)),
            ],
          ),
          AppDimensions.gap4,
          Text(telemedicineTerms, style: muted),
          AppDimensions.gap8,
          if (required)
            ShadCheckbox(
              value: accepted,
              onChanged: onChanged,
              label: const Text('Leí y acepto las condiciones y limitaciones de la videoconsulta'),
            )
          else
            Text('Comunícale estas condiciones al paciente al agendar.', style: muted),
        ],
      ),
    );
  }
}

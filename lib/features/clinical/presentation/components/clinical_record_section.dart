import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../patients/domain/patient_models.dart' show formatDate;
import '../../../patients/presentation/components/patient_dialogs.dart' show askReason, toast;
import '../../domain/clinical_models.dart';
import '../../infrastructure/clinical_repository.dart';
import 'clinical_dialogs.dart';

const _mimeByExtension = {
  'pdf': 'application/pdf',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
};

/// Expediente clínico en la ficha del paciente (HU-014..HU-020a).
///
/// El médico ve su acceso y, si está vigente, las notas; si no, puede solicitarlo
/// (HU-018). Quien tiene `notes.read` sin ser médico lee las notas. La autoridad
/// (`access.authorize`) resuelve y revoca los accesos de los demás (HU-019). Quien no
/// tiene nada de eso no ve la sección: gobernar no abre lo clínico.
class ClinicalRecordSection extends StatefulWidget {
  const ClinicalRecordSection({
    super.key,
    required this.organizationId,
    required this.patientId,
    required this.patientName,
    required this.enrollmentActive,
  });

  final String organizationId;
  final String patientId;
  final String patientName;
  final bool enrollmentActive;

  @override
  State<ClinicalRecordSection> createState() => _ClinicalRecordSectionState();
}

class _ClinicalRecordSectionState extends State<ClinicalRecordSection> {
  final _repo = serviceLocator<ClinicalRepository>();
  bool _loading = true;
  PatientAccessView? _view;
  List<ClinicalNote> _notes = const [];
  String? _nextToken;
  bool _canRead = false;
  String? _notesMessage;

  String get _org => widget.organizationId;
  String get _pid => widget.patientId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final view = await _repo.accessView(_org, _pid);
    final notes = await _repo.notes(_org, _pid);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _view = switch (view) {
        Success(value: final v) => v,
        FailureResult() => null,
      };
      switch (notes) {
        case Success(value: final page):
          _canRead = true;
          _notes = page.items;
          _nextToken = page.nextToken;
          _notesMessage = null;
        case FailureResult(failure: final f):
          _canRead = false;
          _notes = const [];
          _nextToken = null;
          _notesMessage = f is ClinicalFailure && f.code == 'SIN_ACCESO_CLINICO'
              ? 'Necesitas un acceso vigente para ver las notas de este paciente.'
              : null;
      }
    });
  }

  Future<void> _more() async {
    final result = await _repo.notes(_org, _pid, nextToken: _nextToken);
    if (!mounted) return;
    switch (result) {
      case Success(value: final page):
        setState(() {
          _notes = [..._notes, ...page.items];
          _nextToken = page.nextToken;
        });
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  Future<void> _done(AppResult<Object?> result, String ok) async {
    if (!mounted) return;
    switch (result) {
      case Success():
        toast(context, ok);
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
    await _load();
  }

  Future<void> _requestAccess() async {
    final input = await RequestAccessDialog.show(context, widget.patientName);
    if (input == null || !mounted) return;
    await _done(
      await _repo.requestAccess(_org, _pid,
          reason: input.reason, scope: input.scope, days: input.days),
      'Solicitud enviada. Te avisaremos cuando se resuelva.',
    );
  }

  Future<void> _newNote() async {
    final input = await NoteFormDialog.show(context);
    if (input == null || !mounted) return;
    await _done(
      await _repo.createNote(_org, _pid,
          title: input.title,
          content: input.content,
          visibleToPatient: input.visibleToPatient,
          idempotencyKey: IdempotencyKey.generate()),
      'Nota guardada.',
    );
  }

  bool _isSoloPractice(BuildContext context) {
    final auth = context.read<AuthCubit>().state;
    if (auth is! Authenticated) return false;
    return auth.profile.memberships
        .any((m) => m.organizationId == _org && m.type == 'SOLO_PRACTICE');
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final view = _view;
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(AppDimensions.space16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (view == null || (!view.isDoctor && !view.canAuthorize && !_canRead)) {
      return const SizedBox.shrink();
    }
    final mine = view.mine;
    final canWrite = view.isDoctor && (mine?.coversNotes ?? false) && widget.enrollmentActive;
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space16),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.stethoscope, size: 18, color: colors.primary),
              AppDimensions.hGap8,
              Expanded(child: Text('Expediente clínico', style: AppTypography.labelLarge(context))),
              if (canWrite)
                ShadButton(
                  size: ShadButtonSize.sm,
                  leading: const Icon(LucideIcons.plus, size: 14),
                  onPressed: _newNote,
                  child: const Text('Nueva nota'),
                ),
            ],
          ),
          if (view.isDoctor) ...[
            AppDimensions.gap12,
            _MyAccess(
              access: mine,
              canRequest: widget.enrollmentActive,
              onRequest: _requestAccess,
            ),
          ],
          AppDimensions.gap12,
          if (_canRead) ...[
            if (_notes.isEmpty)
              Text('Sin notas clínicas en esta organización.',
                  style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted)),
            for (final n in _notes)
              _NoteTile(
                key: ValueKey('${n.noteId}/${n.version}'),
                note: n,
                repo: _repo,
                organizationId: _org,
                patientId: _pid,
                canEdit: canWrite && n.createdBy == mine?.doctorUserId,
                onChanged: _load,
              ),
            if (_nextToken != null)
              Align(
                alignment: Alignment.centerLeft,
                child: ShadButton.link(onPressed: _more, child: const Text('Cargar más notas')),
              ),
          ] else if (_notesMessage != null)
            Text(_notesMessage!,
                style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted)),
          if (view.canAuthorize) ...[
            AppDimensions.gap16,
            _AuthorityPanel(
              accesses: view.accesses,
              // En una SOLO_PRACTICE el médico dueño resuelve su propia solicitud.
              ownUserId: _isSoloPractice(context) ? null : mine?.doctorUserId,
              repo: _repo,
              organizationId: _org,
              patientId: _pid,
              onChanged: _done,
            ),
          ],
        ],
      ),
    );
  }
}

class _MyAccess extends StatelessWidget {
  const _MyAccess({required this.access, required this.canRequest, required this.onRequest});

  final DoctorAccess? access;
  final bool canRequest;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final a = access;
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final String text;
    var request = false;
    if (a == null) {
      text = 'No tienes acceso a este expediente.';
      request = true;
    } else if (a.isPending) {
      text = 'Solicitaste acceso el ${formatDateTime(a.requestedAt)}. Esperando aprobación.';
    } else if (a.isActive) {
      text = '${accessScopeLabels[a.scope] ?? a.scope} · vigente hasta '
          '${a.expiresAt != null ? formatDate(a.expiresAt!) : '—'}'
          '${a.source != null ? ' · ${accessSourceLabels[a.source] ?? a.source}' : ''}';
    } else {
      text = a.decisionReason != null ? 'Motivo: ${a.decisionReason}' : 'Sin acceso vigente.';
      request = true;
    }
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space12),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Row(
        children: [
          Text('Mi acceso', style: AppTypography.labelLarge(context)),
          AppDimensions.hGap8,
          if (a != null) AccessStatusBadge(a.status),
          AppDimensions.hGap8,
          Expanded(child: Text(text, style: muted)),
          if (request && canRequest)
            ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: onRequest,
              child: Text(a == null ? 'Solicitar acceso' : 'Solicitar de nuevo'),
            ),
        ],
      ),
    );
  }
}

class _NoteTile extends StatefulWidget {
  const _NoteTile({
    super.key,
    required this.note,
    required this.repo,
    required this.organizationId,
    required this.patientId,
    required this.canEdit,
    required this.onChanged,
  });

  final ClinicalNote note;
  final ClinicalRepository repo;
  final String organizationId;
  final String patientId;
  final bool canEdit;
  final Future<void> Function() onChanged;

  @override
  State<_NoteTile> createState() => _NoteTileState();
}

class _NoteTileState extends State<_NoteTile> {
  bool _open = false;
  bool _uploading = false;
  List<NoteAttachment>? _attachments;

  ClinicalNote get _n => widget.note;

  Future<void> _toggle() async {
    setState(() => _open = !_open);
    if (_open && _attachments == null) await _loadAttachments();
  }

  Future<void> _loadAttachments() async {
    final result = await widget.repo.note(widget.organizationId, widget.patientId, _n.noteId);
    if (!mounted) return;
    setState(() => _attachments = switch (result) {
          Success(value: final note) => note.attachments,
          FailureResult() => const [],
        });
  }

  Future<void> _correct() async {
    final input = await NoteFormDialog.show(context, current: _n);
    if (input == null || !mounted) return;
    final result = await widget.repo.correctNote(
      widget.organizationId,
      widget.patientId,
      _n.noteId,
      expectedVersion: _n.version,
      title: input.title,
      content: input.content,
      reason: input.reason ?? '',
      visibleToPatient: input.visibleToPatient,
    );
    if (!mounted) return;
    switch (result) {
      case Success():
        toast(context, 'Versión ${_n.version + 1} guardada.');
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
    await widget.onChanged();
  }

  Future<void> _versions() async {
    final result = await widget.repo.versions(widget.organizationId, widget.patientId, _n.noteId);
    if (!mounted) return;
    switch (result) {
      case Success(value: final versions):
        await showNoteVersions(context, versions);
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  Future<void> _attach() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: _mimeByExtension.keys.toList(),
    );
    if (files.isEmpty || !mounted) return;
    final file = files.first;
    final mime = _mimeByExtension[(file.extension ?? '').toLowerCase()];
    if (mime == null) {
      toast(context, 'Sólo se admiten PDF, JPG o PNG.', error: true);
      return;
    }
    setState(() => _uploading = true);
    final bytes = await file.readAsBytes();
    final result = await widget.repo.uploadAttachment(
      widget.organizationId,
      widget.patientId,
      _n.noteId,
      fileName: file.name,
      contentType: mime,
      bytes: bytes,
    );
    if (!mounted) return;
    setState(() => _uploading = false);
    switch (result) {
      case Success():
        toast(context, 'Adjunto guardado.');
        await _loadAttachments();
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    return Container(
      margin: const EdgeInsets.only(bottom: AppDimensions.space8),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: _toggle,
            borderRadius: AppDimensions.borderRadiusMd,
            child: Padding(
              padding: const EdgeInsets.all(AppDimensions.space12),
              child: Row(
                children: [
                  Icon(_open ? LucideIcons.chevronDown : LucideIcons.chevronRight,
                      size: 16, color: colors.textMuted),
                  AppDimensions.hGap8,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_n.title, style: AppTypography.labelLarge(context)),
                        Text(
                          '${formatDateTime(_n.noteDate)} · '
                          '${_n.authorName.isNotEmpty ? _n.authorName : _n.authorUserId}',
                          style: muted,
                        ),
                      ],
                    ),
                  ),
                  if (!_n.visibleToPatient) ...[
                    const ShadBadge.outline(child: Text('Interna')),
                    AppDimensions.hGap8,
                  ],
                  if (_n.version > 1) ShadBadge.secondary(child: Text('v${_n.version}')),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppDimensions.space12, 0, AppDimensions.space12, AppDimensions.space12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(_n.content),
                  if (_n.editReason != null) ...[
                    AppDimensions.gap8,
                    Text('Corregida: ${_n.editReason}', style: muted),
                  ],
                  AppDimensions.gap12,
                  if (_attachments == null)
                    const SizedBox(
                        height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  else
                    for (final a in _attachments!)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppDimensions.space4),
                        child: Row(
                          children: [
                            Icon(LucideIcons.paperclip, size: 14, color: colors.textMuted),
                            AppDimensions.hGap8,
                            Expanded(child: Text('${a.fileName} · ${a.sizeLabel}')),
                            ShadButton.ghost(
                              size: ShadButtonSize.sm,
                              onPressed: () => openSignedUrl(
                                context,
                                widget.repo.downloadUrl(widget.organizationId, widget.patientId,
                                    _n.noteId, a.attachmentId),
                              ),
                              child: const Text('Descargar'),
                            ),
                          ],
                        ),
                      ),
                  Wrap(
                    spacing: AppDimensions.space8,
                    children: [
                      if (_n.version > 1)
                        ShadButton.outline(
                          size: ShadButtonSize.sm,
                          leading: const Icon(LucideIcons.history, size: 14),
                          onPressed: _versions,
                          child: const Text('Versiones'),
                        ),
                      if (widget.canEdit) ...[
                        ShadButton.outline(
                          size: ShadButtonSize.sm,
                          leading: const Icon(LucideIcons.pencil, size: 14),
                          onPressed: _correct,
                          child: const Text('Corregir'),
                        ),
                        ShadButton.outline(
                          size: ShadButtonSize.sm,
                          leading: const Icon(LucideIcons.paperclip, size: 14),
                          onPressed: _uploading ? null : _attach,
                          child: Text(_uploading ? 'Subiendo…' : 'Adjuntar'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// HU-019: la autoridad resuelve y revoca los accesos de los médicos a este expediente.
class _AuthorityPanel extends StatelessWidget {
  const _AuthorityPanel({
    required this.accesses,
    required this.ownUserId,
    required this.repo,
    required this.organizationId,
    required this.patientId,
    required this.onChanged,
  });

  final List<DoctorAccess> accesses;

  /// Mi propia solicitud no la resuelvo yo (HU-019); null en una SOLO_PRACTICE.
  final String? ownUserId;
  final ClinicalRepository repo;
  final String organizationId;
  final String patientId;
  final Future<void> Function(AppResult<Object?> result, String ok) onChanged;

  Future<void> _decide(BuildContext context, DoctorAccess a) async {
    final decision = await DecideAccessDialog.show(context, a);
    if (decision == null || !context.mounted) return;
    await onChanged(
      await repo.decideAsAuthority(organizationId, patientId, a.doctorUserId,
          grant: decision.grant, reason: decision.reason, days: decision.days),
      decision.grant ? 'Acceso otorgado.' : 'Solicitud rechazada.',
    );
  }

  Future<void> _revoke(BuildContext context, DoctorAccess a) async {
    final reason = await askReason(
      context,
      title: 'Revocar acceso de ${a.doctorLabel}',
      description: 'Surte efecto en la siguiente consulta del médico. Queda auditado.',
      confirm: 'Revocar',
      destructive: true,
    );
    if (reason == null || !context.mounted) return;
    await onChanged(
      await repo.revokeAsAuthority(organizationId, patientId, a.doctorUserId, reason),
      'Acceso revocado.',
    );
  }

  Future<void> _history(BuildContext context) async {
    final result = await repo.accessEvents(organizationId, patientId);
    if (!context.mounted) return;
    switch (result) {
      case Success(value: final events):
        await showShadDialog<void>(
          context: context,
          builder: (dialogContext) => ShadDialog(
            title: const Text('Historial de decisiones de acceso'),
            actions: [
              ShadButton.outline(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cerrar'),
              ),
            ],
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (events.isEmpty) const Text('Sin eventos.'),
                    for (final e in events)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppDimensions.space8),
                        child: Text(
                          '${formatDateTime(e.at)} · ${accessEventLabels[e.action] ?? e.action}'
                          ' · ${e.actorName.isNotEmpty ? e.actorName : 'sin nombre'}'
                          '${e.reason != null ? ' · ${e.reason}' : ''}',
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final relevant = accesses.where((a) => a.isPending || a.isActive).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Accesos de médicos (autoridad clínica)',
                  style: AppTypography.labelLarge(context)),
            ),
            ShadButton.ghost(
              size: ShadButtonSize.sm,
              leading: const Icon(LucideIcons.history, size: 14),
              onPressed: () => _history(context),
              child: const Text('Historial'),
            ),
          ],
        ),
        if (relevant.isEmpty)
          Text('Ningún médico tiene acceso ni lo ha solicitado.',
              style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted)),
        for (final a in relevant)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppDimensions.space4),
            child: Row(
              children: [
                AccessStatusBadge(a.status),
                AppDimensions.hGap8,
                Expanded(
                  child: Text(
                    '${a.doctorLabel} · ${accessScopeLabels[a.scope] ?? a.scope}'
                    '${a.isActive && a.expiresAt != null ? ' · hasta ${formatDate(a.expiresAt!)}' : ''}'
                    '${a.isPending ? ' · ${a.reason}' : ''}',
                  ),
                ),
                if (a.isPending && a.doctorUserId == ownUserId)
                  Text('Tu solicitud',
                      style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted))
                else if (a.isPending)
                  ShadButton.outline(
                    size: ShadButtonSize.sm,
                    onPressed: () => _decide(context, a),
                    child: const Text('Resolver'),
                  )
                else
                  ShadButton.ghost(
                    size: ShadButtonSize.sm,
                    onPressed: () => _revoke(context, a),
                    child: const Text('Revocar'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

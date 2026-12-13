import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
import '../../domain/clinical_models.dart';
import '../../infrastructure/clinical_repository.dart';
import 'clinical_dialogs.dart';

const _mimeByExtension = {
  'pdf': 'application/pdf',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
};

/* ───────────── Acceso del médico (HU-018) ───────────── */

/// «el expediente completo», para dentro de una frase.
String _scopeInSentence(String scope) => switch (scope) {
  'NOTAS' => 'sólo las notas clínicas',
  'SIGNOS_VITALES' => 'sólo los signos vitales',
  _ => 'el expediente completo',
};

/// El estado del acceso del médico como chip del encabezado de la ficha.
UiStatusChip doctorAccessChip(DoctorAccess? a) {
  if (a == null) return const UiStatusChip('Sin acceso al expediente', dot: true);
  if (a.isActive) {
    if (isReadOnlyAccess(a)) {
      return const UiStatusChip('Sólo lectura · interconsulta', tone: UiTone.info, dot: true);
    }
    return UiStatusChip(
      a.expiresAt == null ? 'Acceso vigente' : 'Acceso vigente hasta el ${dayMonth(a.expiresAt!)}',
      tone: UiTone.success,
      dot: true,
    );
  }
  return switch (a.status) {
    'PENDING' => const UiStatusChip('Acceso pendiente', tone: UiTone.warning, dot: true),
    'REVOKED' => const UiStatusChip('Acceso revocado', tone: UiTone.error, dot: true),
    'REJECTED' => const UiStatusChip('Solicitud rechazada', tone: UiTone.error, dot: true),
    'EXPIRED' => const UiStatusChip('Acceso vencido', dot: true),
    _ => const UiStatusChip('Sin acceso al expediente', dot: true),
  };
}

/// Un solo aviso arriba de la ficha que dice qué pasa con el acceso y qué sigue. Nada si
/// el acceso está vigente y deja escribir.
class DoctorAccessNotice extends StatelessWidget {
  const DoctorAccessNotice({
    super.key,
    required this.access,
    required this.canRequest,
    required this.onRequest,
    required this.now,
  });

  final DoctorAccess? access;

  /// La asociación está activa: se puede pedir acceso.
  final bool canRequest;
  final VoidCallback onRequest;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final a = access;
    Widget? request(String label) => canRequest
        ? UiButton(
            label: label,
            icon: Icons.verified_user_outlined,
            size: UiButtonSize.sm,
            onPressed: onRequest,
          )
        : null;
    if (a == null) {
      return UiNotice(
        tone: UiTone.info,
        icon: Icons.lock_outline_rounded,
        title: 'No tienes acceso al expediente',
        body:
            'Para ver sus notas, signos y recetas, pide acceso con un motivo. Lo aprueba el '
            'paciente, su tutor o la autoridad clínica.',
        action: request('Solicitar acceso'),
      );
    }
    final reason = a.decisionReason != null && a.decisionReason!.isNotEmpty
        ? ' Motivo: «${a.decisionReason}».'
        : '';
    final resolved = a.resolvedAt != null ? ' el ${shortDate(a.resolvedAt!)}' : '';
    return switch (a.status) {
      'ACTIVE' when isReadOnlyAccess(a) => UiNotice(
        tone: UiTone.info,
        icon: Icons.visibility_outlined,
        title: 'Acceso de sólo lectura',
        body:
            'Lo tienes por una interconsulta'
            '${a.expiresAt != null ? ' hasta el ${shortDate(a.expiresAt!)}' : ''}. Puedes '
            'consultar el expediente, pero no agregar notas, signos ni recetas.',
      ),
      'ACTIVE' => const SizedBox.shrink(),
      'PENDING' => UiNotice(
        tone: UiTone.warning,
        icon: Icons.schedule_rounded,
        title: 'Esperando aprobación',
        body:
            'Pediste ${_scopeInSentence(a.scope)} por ${a.requestedDays} días '
            '${whenInSentence(a.requestedAt, now)}. Motivo: «${a.reason}». Te avisaremos '
            'cuando se resuelva.',
      ),
      'REVOKED' => UiNotice(
        tone: UiTone.warning,
        icon: Icons.gpp_maybe_outlined,
        title: 'Tu acceso al expediente fue revocado',
        body: 'Lo retiraron$resolved.$reason Puedes pedirlo de nuevo con un motivo.',
        action: request('Solicitar acceso'),
      ),
      'REJECTED' => UiNotice(
        tone: UiTone.warning,
        icon: Icons.gpp_maybe_outlined,
        title: 'Tu solicitud fue rechazada',
        body: 'Se rechazó$resolved.$reason Puedes pedirlo de nuevo con otro motivo.',
        action: request('Solicitar de nuevo'),
      ),
      _ => UiNotice(
        tone: UiTone.neutral,
        icon: Icons.lock_clock_outlined,
        title: 'Tu acceso venció',
        body:
            '${a.expiresAt != null ? 'Terminó el ${shortDate(a.expiresAt!)}. ' : ''}'
            'Para volver a ver el expediente, pide acceso de nuevo.',
        action: request('Solicitar de nuevo'),
      ),
    };
  }
}

/// Pide acceso al expediente en una hoja (HU-018). Devuelve true si se envió.
Future<bool> requestAccessFor(
  BuildContext context, {
  required String organizationId,
  required String patientId,
  required String patientName,
}) async {
  final input = await showRequestAccessSheet(context, patientName);
  if (input == null || !context.mounted) return false;
  final result = await serviceLocator<ClinicalRepository>().requestAccess(
    organizationId,
    patientId,
    reason: input.reason,
    scope: input.scope,
    days: input.days,
  );
  if (!context.mounted) return false;
  switch (result) {
    case Success():
      showUiToast(
        context,
        'Solicitud enviada',
        subtitle: 'Te avisaremos cuando se resuelva.',
        icon: Icons.send_outlined,
      );
      return true;
    case FailureResult(failure: final f):
      toast(context, f.message, error: true);
      return false;
  }
}

/// Escribe una nota nueva en una hoja (HU-015). Devuelve true si se guardó.
Future<bool> createNoteFor(
  BuildContext context, {
  required String organizationId,
  required String patientId,
  required String patientName,
}) async {
  final input = await showNoteSheet(context, patientName: patientName);
  if (input == null || !context.mounted) return false;
  final result = await serviceLocator<ClinicalRepository>().createNote(
    organizationId,
    patientId,
    title: input.title,
    content: input.content,
    visibleToPatient: input.visibleToPatient,
    idempotencyKey: IdempotencyKey.generate(),
  );
  if (!context.mounted) return false;
  switch (result) {
    case Success():
      showUiToast(context, 'Nota guardada en el expediente', icon: Icons.verified_outlined);
      return true;
    case FailureResult(failure: final f):
      toast(context, f.message, error: true);
      return false;
  }
}

/* ───────────── Notas (HU-014..HU-017, HU-020a) ───────────── */

/// Las notas del expediente en una lista. Cada una se despliega para leerla completa, con
/// sus adjuntos, si la ve el paciente y, a su autor, «Corregir», «Adjuntar» y «Versiones».
class ClinicalNotesList extends StatelessWidget {
  const ClinicalNotesList({
    super.key,
    required this.notes,
    required this.organizationId,
    required this.patientId,
    required this.patientName,
    required this.canEdit,
    required this.onChanged,
    this.expandFirst = false,
    this.onOpen,
  });

  final List<ClinicalNote> notes;
  final String organizationId;
  final String patientId;
  final String patientName;

  /// Si el usuario puede corregir y adjuntar a esta nota.
  final bool Function(ClinicalNote note) canEdit;
  final Future<void> Function() onChanged;
  final bool expandFirst;

  /// Si se da, tocar una nota no la despliega: llama aquí (el resumen lleva al expediente).
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    return UiItemList(
      children: [
        for (final (i, n) in notes.indexed)
          ClinicalNoteRow(
            key: ValueKey('${n.noteId}/${n.version}'),
            note: n,
            organizationId: organizationId,
            patientId: patientId,
            patientName: patientName,
            canEdit: canEdit(n),
            onChanged: onChanged,
            initiallyOpen: expandFirst && i == 0,
            onOpen: onOpen,
          ),
      ],
    );
  }
}

class ClinicalNoteRow extends StatefulWidget {
  const ClinicalNoteRow({
    super.key,
    required this.note,
    required this.organizationId,
    required this.patientId,
    required this.patientName,
    required this.canEdit,
    required this.onChanged,
    this.initiallyOpen = false,
    this.onOpen,
  });

  final ClinicalNote note;
  final String organizationId;
  final String patientId;
  final String patientName;
  final bool canEdit;
  final Future<void> Function() onChanged;
  final bool initiallyOpen;
  final VoidCallback? onOpen;

  @override
  State<ClinicalNoteRow> createState() => _ClinicalNoteRowState();
}

class _ClinicalNoteRowState extends State<ClinicalNoteRow> {
  final _repo = serviceLocator<ClinicalRepository>();
  late bool _open = widget.initiallyOpen;
  bool _uploading = false;
  List<NoteAttachment>? _attachments;

  ClinicalNote get _n => widget.note;

  @override
  void initState() {
    super.initState();
    if (_open) _loadAttachments();
  }

  Future<void> _toggle() async {
    if (widget.onOpen != null) return widget.onOpen!();
    setState(() => _open = !_open);
    if (_open && _attachments == null) await _loadAttachments();
  }

  Future<void> _loadAttachments() async {
    final result = await _repo.note(widget.organizationId, widget.patientId, _n.noteId);
    if (!mounted) return;
    setState(
      () => _attachments = switch (result) {
        Success(value: final note) => note.attachments,
        FailureResult() => _n.attachments,
      },
    );
  }

  Future<void> _correct() async {
    final input = await showNoteSheet(context, patientName: widget.patientName, current: _n);
    if (input == null || !mounted) return;
    final result = await _repo.correctNote(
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
        showUiToast(
          context,
          'Versión ${_n.version + 1} guardada',
          subtitle: 'La anterior queda en el historial.',
          icon: Icons.history_rounded,
        );
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
    await widget.onChanged();
  }

  Future<void> _versions() async {
    final result = await _repo.versions(widget.organizationId, widget.patientId, _n.noteId);
    if (!mounted) return;
    switch (result) {
      case Success(value: final versions):
        await showNoteVersionsSheet(context, versions);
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
    final result = await _repo.uploadAttachment(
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
        showUiToast(context, 'Archivo adjuntado', subtitle: file.name, icon: Icons.attach_file);
        await _loadAttachments();
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final author = _n.authorName.isNotEmpty ? _n.authorName : _n.authorUserId;
    final meta =
        '${formatDateTime(_n.noteDate ?? _n.createdAt)} · $author'
        '${_n.version > 1 ? ' · versión ${_n.version}' : ''}';
    final attachments = _attachments ?? _n.attachments;
    final header = Semantics(
      button: true,
      expanded: widget.onOpen == null ? _open : null,
      child: UiPressable(
        onTap: _toggle,
        scale: 0.99,
        focusRadius: BorderRadius.zero,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, _open ? 4 : 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Text(_n.title, style: ui.text.item)),
                  if (attachments.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Icon(Icons.attach_file_rounded, size: 17, color: c.textTertiary),
                  ],
                  if (widget.onOpen == null) ...[
                    const SizedBox(width: 8),
                    Icon(
                      _open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                      size: 20,
                      color: c.textTertiary,
                    ),
                  ],
                ],
              ),
              if (!_open) ...[
                const SizedBox(height: 2),
                Text(
                  _n.content,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ui.text.support,
                ),
                const SizedBox(height: 4),
                Text(meta, style: ui.text.meta),
              ],
            ],
          ),
        ),
      ),
    );
    if (!_open) return header;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(_n.content, style: ui.text.body.copyWith(color: c.text)),
              if (_n.version > 1 && (_n.editReason ?? '').isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('Corregida: ${_n.editReason}', style: ui.text.meta),
              ],
              const SizedBox(height: 10),
              _n.visibleToPatient
                  ? const UiStatusChip('La ve el paciente', tone: UiTone.info)
                  : const UiStatusChip('Interna · sólo personal'),
              if (_attachments == null)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else
                for (final a in attachments)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _AttachmentRow(
                      attachment: a,
                      onDownload: () => openSignedUrl(
                        context,
                        _repo.downloadUrl(
                          widget.organizationId,
                          widget.patientId,
                          _n.noteId,
                          a.attachmentId,
                        ),
                      ),
                    ),
                  ),
              const SizedBox(height: 10),
              Text(meta, style: ui.text.meta),
              if (widget.canEdit || _n.version > 1) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (widget.canEdit) ...[
                      UiButton(
                        label: 'Corregir',
                        icon: Icons.edit_outlined,
                        variant: UiButtonVariant.secondary,
                        size: UiButtonSize.sm,
                        onPressed: _correct,
                      ),
                      UiButton(
                        label: _uploading ? 'Subiendo…' : 'Adjuntar',
                        icon: Icons.attach_file_rounded,
                        variant: UiButtonVariant.secondary,
                        size: UiButtonSize.sm,
                        loading: _uploading,
                        onPressed: _uploading ? null : _attach,
                      ),
                    ],
                    if (_n.version > 1)
                      UiButton(
                        label: 'Versiones',
                        icon: Icons.history_rounded,
                        variant: UiButtonVariant.text,
                        size: UiButtonSize.sm,
                        onPressed: _versions,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _AttachmentRow extends StatelessWidget {
  const _AttachmentRow({required this.attachment, required this.onDownload});

  final NoteAttachment attachment;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return UiPressable(
      onTap: onDownload,
      scale: 0.99,
      semanticLabel: 'Descargar ${attachment.fileName}',
      focusRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(color: c.background, borderRadius: BorderRadius.circular(12)),
        child: Row(
          children: [
            Icon(Icons.attach_file_rounded, size: 16, color: c.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                attachment.fileName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ui.text.support.copyWith(color: c.text),
              ),
            ),
            const SizedBox(width: 8),
            Text(attachment.sizeLabel, style: ui.text.meta),
            const SizedBox(width: 10),
            Icon(Icons.download_rounded, size: 18, color: c.primary),
          ],
        ),
      ),
    );
  }
}

/* ───────────── Autoridad clínica (HU-019) ───────────── */

/// La autoridad resuelve y revoca los accesos de los médicos a este expediente.
class AuthorityAccessPanel extends StatelessWidget {
  const AuthorityAccessPanel({
    super.key,
    required this.accesses,
    required this.ownUserId,
    required this.organizationId,
    required this.patientId,
    required this.onChanged,
  });

  final List<DoctorAccess> accesses;

  /// Mi propia solicitud no la resuelvo yo (HU-019); null en una SOLO_PRACTICE.
  final String? ownUserId;
  final String organizationId;
  final String patientId;
  final Future<void> Function() onChanged;

  ClinicalRepository get _repo => serviceLocator<ClinicalRepository>();

  Future<void> _done(BuildContext context, AppResult<Object?> result, String ok) async {
    if (!context.mounted) return;
    switch (result) {
      case Success():
        toast(context, ok);
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
    await onChanged();
  }

  Future<void> _decide(BuildContext context, DoctorAccess a) async {
    final decision = await DecideAccessDialog.show(context, a);
    if (decision == null || !context.mounted) return;
    final result = await _repo.decideAsAuthority(
      organizationId,
      patientId,
      a.doctorUserId,
      grant: decision.grant,
      reason: decision.reason,
      days: decision.days,
    );
    if (!context.mounted) return;
    await _done(context, result, decision.grant ? 'Acceso otorgado.' : 'Solicitud rechazada.');
  }

  Future<void> _revoke(BuildContext context, DoctorAccess a) async {
    final reason = await _askRevokeReason(context, a);
    if (reason == null || !context.mounted) return;
    final result = await _repo.revokeAsAuthority(organizationId, patientId, a.doctorUserId, reason);
    if (!context.mounted) return;
    await _done(context, result, 'Acceso revocado.');
  }

  Future<void> _history(BuildContext context) async {
    final result = await _repo.accessEvents(organizationId, patientId);
    if (!context.mounted) return;
    switch (result) {
      case Success(value: final events):
        await showUiSheet<void>(
          context: context,
          isScrollControlled: true,
          desktopPlacement: UiSheetPlacement.side,
          builder: (sheetContext) {
            final ui = sheetContext.ui;
            return UiSheet(
              title: 'Historial de accesos',
              subtitle: 'Solicitudes, aprobaciones, rechazos y revocaciones',
              child: events.isEmpty
                  ? Text('Sin movimientos todavía.', style: ui.text.support)
                  : UiItemList(
                      children: [
                        for (final e in events.reversed)
                          UiListItem(
                            title: accessEventLabels[e.action] ?? e.action,
                            detail: e.reason,
                            meta:
                                '${formatDateTime(e.at)} · '
                                '${e.actorName.isNotEmpty ? e.actorName : 'Sin nombre'}',
                          ),
                      ],
                    ),
            );
          },
        );
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final relevant = accesses.where((a) => a.isPending || a.isActive).toList();
    return UiSection(
      title: 'Accesos de médicos',
      bare: relevant.isNotEmpty,
      action: UiButton(
        label: 'Historial',
        icon: Icons.history_rounded,
        variant: UiButtonVariant.text,
        size: UiButtonSize.sm,
        onPressed: () => _history(context),
      ),
      child: relevant.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Ningún médico tiene acceso ni lo ha solicitado.',
                style: ui.text.support,
              ),
            )
          : UiItemList(
              children: [
                for (final a in relevant)
                  UiListItem(
                    leading: UiAvatar(name: a.doctorLabel, size: 36, tone: UiTone.info),
                    title: a.doctorLabel,
                    detail: a.isActive
                        ? '${accessScopeLabels[a.scope] ?? a.scope}'
                              '${a.expiresAt != null ? ' · hasta el ${shortDate(a.expiresAt!)}' : ''}'
                        : '${accessScopeLabels[a.scope] ?? a.scope} · ${a.requestedDays} días',
                    meta: a.isPending
                        ? '«${a.reason}»'
                        : (a.source != null ? accessSourceLabels[a.source] : null),
                    trailing: a.isPending
                        ? const UiStatusChip('Pendiente', tone: UiTone.warning, dot: true)
                        : const UiStatusChip('Vigente', tone: UiTone.success),
                    footer: [
                      if (a.isPending && a.doctorUserId == ownUserId)
                        Text('Tu solicitud: la resuelve otra autoridad.', style: ui.text.meta)
                      else if (a.isPending)
                        UiButton(
                          label: 'Resolver',
                          size: UiButtonSize.sm,
                          onPressed: () => _decide(context, a),
                        )
                      else
                        UiButton(
                          label: 'Revocar',
                          variant: UiButtonVariant.secondary,
                          size: UiButtonSize.sm,
                          onPressed: () => _revoke(context, a),
                        ),
                    ],
                  ),
              ],
            ),
    );
  }
}

Future<String?> _askRevokeReason(BuildContext context, DoctorAccess a) => showUiSheet<String>(
  context: context,
  isScrollControlled: true,
  desktopPlacement: UiSheetPlacement.side,
  builder: (_) => _RevokeSheet(access: a),
);

class _RevokeSheet extends StatefulWidget {
  const _RevokeSheet({required this.access});

  final DoctorAccess access;

  @override
  State<_RevokeSheet> createState() => _RevokeSheetState();
}

class _RevokeSheetState extends State<_RevokeSheet> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = context.uiWide;
    final ok = _reason.text.trim().length >= 3;
    return UiSheet(
      title: 'Revocar el acceso',
      subtitle: widget.access.doctorLabel,
      actions: [
        UiButton(
          label: 'Mantener acceso',
          variant: UiButtonVariant.secondary,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Revocar',
          variant: UiButtonVariant.danger,
          expand: !wide,
          reason: ok ? null : 'Escribe el motivo',
          onPressed: ok ? () => Navigator.of(context).pop(_reason.text.trim()) : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiField(
            label: 'Motivo',
            required: true,
            controller: _reason,
            hint: 'Por ejemplo, terminó el seguimiento',
            help: 'Lo ve el médico y queda en el historial.',
            onChanged: (_) => setState(() {}),
            autofocus: true,
          ),
          const SizedBox(height: 16),
          const UiNotice(
            tone: UiTone.neutral,
            icon: Icons.info_outline_rounded,
            body: 'Surte efecto en su siguiente consulta del expediente.',
          ),
        ],
      ),
    );
  }
}

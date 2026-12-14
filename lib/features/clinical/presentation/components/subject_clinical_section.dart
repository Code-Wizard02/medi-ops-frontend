import 'package:flutter/material.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../domain/clinical_models.dart';
import '../../infrastructure/clinical_repository.dart';
import 'clinical_dialogs.dart' show momentLabel, openSignedUrl;
import 'subject_access_widgets.dart';

/* ───────────── P21 · notas ───────────── */

/// Las notas que los médicos comparten con el paciente, por clínica (HU-020, HU-020a).
///
/// [patientId] null es el propio expediente; con un patientId es el de un representado,
/// y el servidor exige `viewHistory` al tutor.
class SubjectNotes extends StatefulWidget {
  const SubjectNotes({super.key, this.patientId, this.now});

  final String? patientId;
  final DateTime? now;

  @override
  State<SubjectNotes> createState() => _SubjectNotesState();
}

class _SubjectNotesState extends State<SubjectNotes> {
  final _repo = serviceLocator<ClinicalRepository>();
  AppResult<List<HistoryOrganization>>? _result;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await _repo.history(patientId: widget.patientId);
    if (mounted) setState(() => _result = result);
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final result = _result;
    if (result == null) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final orgs = switch (result) {
      Success(value: final o) => [
        for (final x in o)
          if (x.notes.isNotEmpty) x,
      ],
      FailureResult() => const <HistoryOrganization>[],
    };
    if (result case FailureResult(failure: final f)) {
      return UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar las notas',
        body: f.message,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.sm,
          onPressed: () {
            setState(() => _result = null);
            _load();
          },
        ),
      );
    }
    if (orgs.isEmpty) {
      return UiCard(
        child: UiEmptyState(
          icon: Icons.assignment_outlined,
          title: 'Aún no hay notas',
          body: widget.patientId == null
              ? 'Cuando tu médico te comparta la nota de una consulta, la verás aquí.'
              : 'Cuando su médico comparta la nota de una consulta, la verás aquí.',
        ),
      );
    }
    final now = widget.now ?? DateTime.now();
    final many = orgs.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.patientId == null
              ? 'Lo que tus médicos comparten contigo de cada consulta.'
              : 'Lo que sus médicos comparten de cada consulta.',
          style: ui.text.meta,
        ),
        const SizedBox(height: 12),
        for (final (i, o) in orgs.indexed) ...[
          if (i > 0) const SizedBox(height: 20),
          if (many) ...[
            Text(
              o.organizationName.isNotEmpty ? o.organizationName : 'Clínica',
              style: ui.text.section.copyWith(fontSize: 16),
            ),
            const SizedBox(height: 10),
          ],
          UiItemList(
            children: [
              for (final (j, n) in o.notes.indexed)
                SubjectNoteRow(
                  key: ValueKey('${n.noteId}/${n.version}'),
                  note: n,
                  initiallyOpen: i == 0 && j == 0,
                  now: now,
                  onDownload: (a) => openSignedUrl(
                    context,
                    _repo.historyDownloadUrl(
                      o.organizationId,
                      n.noteId,
                      a.attachmentId,
                      patientId: widget.patientId,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Una nota para el paciente: se despliega para leerla completa con sus adjuntos. Sin el
/// aviso de visibilidad ni acciones; «corregida» en vez del número de versión.
class SubjectNoteRow extends StatefulWidget {
  const SubjectNoteRow({
    super.key,
    required this.note,
    required this.onDownload,
    required this.now,
    this.initiallyOpen = false,
  });

  final ClinicalNote note;
  final ValueChanged<NoteAttachment> onDownload;
  final DateTime now;
  final bool initiallyOpen;

  @override
  State<SubjectNoteRow> createState() => _SubjectNoteRowState();
}

class _SubjectNoteRowState extends State<SubjectNoteRow> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final n = widget.note;
    final author = n.authorName.isNotEmpty ? n.authorName : 'Tu médico';
    final meta = [
      momentLabel(n.noteDate ?? n.createdAt, widget.now),
      author,
      if (n.version > 1) 'corregida',
    ].join(' · ');
    final header = Semantics(
      button: true,
      expanded: _open,
      child: UiPressable(
        onTap: () => setState(() => _open = !_open),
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
                  Expanded(child: Text(n.title, style: ui.text.item)),
                  if (n.attachments.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Icon(Icons.attach_file_rounded, size: 17, color: c.textTertiary),
                  ],
                  const SizedBox(width: 8),
                  Icon(
                    _open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 20,
                    color: c.textTertiary,
                  ),
                ],
              ),
              if (!_open) ...[
                const SizedBox(height: 2),
                Text(
                  n.content,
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
              SelectableText(n.content, style: ui.text.body.copyWith(color: c.text)),
              if (n.version > 1 && (n.editReason ?? '').isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('Corregida: ${n.editReason}', style: ui.text.meta),
              ],
              for (final a in n.attachments)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: NoteAttachmentRow(attachment: a, onDownload: () => widget.onDownload(a)),
                ),
              const SizedBox(height: 10),
              Text(meta, style: ui.text.meta),
            ],
          ),
        ),
      ],
    );
  }
}

/// Un adjunto: nombre, tamaño y descargar.
class NoteAttachmentRow extends StatelessWidget {
  const NoteAttachmentRow({super.key, required this.attachment, required this.onDownload});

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

/* ───────────── accesos de un expediente ───────────── */

/// Carga los accesos y los muestra con sus acciones; para el expediente de un representado.
class SubjectAccessSection extends StatefulWidget {
  const SubjectAccessSection({super.key, this.patientId, this.patientName});

  final String? patientId;
  final String? patientName;

  @override
  State<SubjectAccessSection> createState() => _SubjectAccessSectionState();
}

class _SubjectAccessSectionState extends State<SubjectAccessSection> {
  final _repo = serviceLocator<ClinicalRepository>();
  AppResult<List<DoctorAccess>>? _result;
  String? _granted;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await _repo.subjectAccesses(patientId: widget.patientId);
    if (mounted) setState(() => _result = result);
  }

  @override
  Widget build(BuildContext context) {
    return switch (_result) {
      null => const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      ),
      FailureResult(failure: final f) => UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar los accesos',
        body: f.message,
      ),
      Success(value: final list) => SubjectAccessPanel(
        accesses: list,
        patientName: widget.patientName,
        highlight: _granted,
        onDecide: (a) async {
          final granted = await decideSubjectAccess(
            context,
            a,
            patientId: widget.patientId,
            patientName: widget.patientName,
          );
          _granted = granted?.doctorUserId;
          await _load();
        },
        onRevoke: (a) async {
          if (await revokeSubjectAccess(
            context,
            a,
            patientId: widget.patientId,
            patientName: widget.patientName,
          )) {
            await _load();
          }
        },
      ),
    };
  }
}

/// Lo clínico de un representado (HU-019, HU-020): notas y accesos, cada uno si se puede.
class SubjectClinicalSection extends StatelessWidget {
  const SubjectClinicalSection({
    super.key,
    this.patientId,
    this.patientName,
    this.showHistory = true,
    this.showAccess = true,
  });

  final String? patientId;
  final String? patientName;
  final bool showHistory;
  final bool showAccess;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHistory)
          UiSection(
            title: 'Notas',
            bare: true,
            child: SubjectNotes(patientId: patientId),
          ),
        if (showHistory && showAccess) const SizedBox(height: 24),
        if (showAccess)
          UiSection(
            title: 'Acceso',
            bare: true,
            child: SubjectAccessSection(patientId: patientId, patientName: patientName),
          ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../clinical/presentation/components/clinical_dialogs.dart' show shortDate;
import '../../../notifications/presentation/components/notification_preferences_section.dart';
import '../../../panic/presentation/components/panic_section.dart';
import '../../domain/patient_models.dart';
import '../../infrastructure/patients_repository.dart';
import '../components/guardian_sheets.dart';
import '../components/patient_dialogs.dart';

/// Qué puede hacer un representante, en una frase: «Ve y gestiona tus citas, ve tu
/// historial y recibe tus avisos».
String guardianSummary(Guardian g) {
  final on = g.enabledActions.toSet();
  final parts = <String>[
    if (on.contains('viewAppointments') && on.contains('manageAppointments'))
      've y gestiona tus citas'
    else if (on.contains('manageAppointments'))
      'gestiona tus citas'
    else if (on.contains('viewAppointments'))
      've tus citas',
    if (on.contains('viewHistory')) 've tu historial',
    if (on.contains('viewPrescriptions')) 've tus recetas',
    if (on.contains('recordVitals')) 'registra tus signos',
    if (on.contains('approveDoctorAccess')) 'decide qué médicos ven tu expediente',
    if (on.contains('receiveNotifications')) 'recibe tus avisos',
    if (on.contains('raisePanicAlert')) 'puede usar el botón de pánico',
  ];
  if (parts.isEmpty) return 'Sin permisos por ahora';
  final text = parts.length == 1
      ? parts.first
      : '${parts.sublist(0, parts.length - 1).join(', ')} y ${parts.last}';
  return '${text[0].toUpperCase()}${text.substring(1)}.';
}

/// Mis datos (HU-008b, HU-011a, HU-012a): contacto, quién me representa y ajustes.
///
/// Sólo contacto y dirección son editables; la identidad legal la corrige la clínica.
/// Un teléfono o correo nuevo se verifica con un código antes de usarse.
class MyDataPage extends StatefulWidget {
  const MyDataPage({super.key});

  @override
  State<MyDataPage> createState() => _MyDataPageState();
}

class _MyDataPageState extends State<MyDataPage> {
  final _repo = serviceLocator<PatientsRepository>();
  AppResult<MyPatient>? _mine;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await _repo.me();
    if (mounted) setState(() => _mine = result);
  }

  void _back() => context.canPop() ? context.pop() : context.go('/profile/patient');

  Future<void> _editContact(Patient p) async {
    final changes = await showUiSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      desktopPlacement: UiSheetPlacement.side,
      builder: (_) => _ContactSheet(patient: p),
    );
    if (changes == null || changes.isEmpty || !mounted) return;
    final result = await _repo.updateMe(p.version, changes);
    if (!mounted) return;
    switch (result) {
      case Success(value: final mine):
        setState(() => _mine = Success(mine));
        showUiToast(context, 'Datos guardados');
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  Future<void> _verify(String channel) async {
    final sent = await _repo.requestVerification(channel);
    if (!mounted) return;
    if (sent case FailureResult(failure: final f)) {
      toast(context, f.message, error: true);
      return;
    }
    final code = await showUiSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CodeSheet(email: channel == 'EMAIL'),
    );
    if (code == null || !mounted) return;
    final result = await _repo.confirmVerification(channel, code);
    if (!mounted) return;
    switch (result) {
      case Success(value: final mine):
        setState(() => _mine = Success(mine));
        showUiToast(context, channel == 'EMAIL' ? 'Correo verificado' : 'WhatsApp verificado');
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  Future<void> _adjustGuardian(Guardian g) async {
    final body = await GuardianSheet.show(context, current: g);
    if (body == null || !mounted) return;
    final result = await _repo.updateMyGuardian(g.guardianUserId, body);
    if (!mounted) return;
    switch (result) {
      case Success():
        showUiToast(context, 'Representación actualizada');
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final mine = _mine;
    final pad = context.uiPagePad;
    final Widget body = switch (mine) {
      null => const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      ),
      FailureResult(failure: final f) => UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar tus datos',
        body: f.message,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.sm,
          onPressed: () {
            setState(() => _mine = null);
            _load();
          },
        ),
      ),
      Success(value: final m) => _content(m),
    };
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        UiSubpageHeader(
          title: 'Mis datos',
          subtitle: switch (mine) {
            Success(value: final m) => m.patient.fullName,
            _ => null,
          },
          backLabel: 'Mi expediente',
          onBack: _back,
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: body),
          ),
        ),
      ],
    );
  }

  Widget _content(MyPatient m) {
    final ui = context.ui;
    final p = m.patient;
    Widget verify(bool verified, String channel) => verified
        ? const UiStatusChip('Verificado', tone: UiTone.success)
        : UiButton(
            label: 'Verificar',
            variant: UiButtonVariant.text,
            size: UiButtonSize.sm,
            onPressed: () => _verify(channel),
          );
    final guardians = [
      for (final g in m.guardians)
        if (g.status != 'REVOKED') g,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UiCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              UiDataGrid(
                children: [
                  UiDatum(label: 'Nacimiento', value: shortDate(p.birthDate)),
                  UiDatum(
                    label: 'Documento',
                    value: p.document == null ? null : '${p.document!.type} ${p.document!.number}',
                  ),
                  UiDatum(
                    label: 'Teléfono',
                    value: p.phone,
                    extra: p.phone == null ? null : verify(p.phoneVerified, 'WHATSAPP'),
                  ),
                  UiDatum(
                    label: 'Correo',
                    value: p.email,
                    extra: p.email == null ? null : verify(p.emailVerified, 'EMAIL'),
                    wide: true,
                  ),
                  UiDatum(label: 'Dirección', value: p.address, wide: true),
                ],
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: UiButton(
                  label: 'Editar contacto',
                  icon: Icons.edit_outlined,
                  variant: UiButtonVariant.secondary,
                  size: UiButtonSize.sm,
                  onPressed: () => _editContact(p),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'El nombre, el documento y la fecha de nacimiento los corrige tu clínica.',
                style: ui.text.meta,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        UiSection(
          title: 'Quién te representa',
          bare: guardians.isNotEmpty,
          child: guardians.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Nadie te representa.', style: ui.text.support),
                )
              : UiItemList(
                  children: [
                    for (final g in guardians)
                      UiListItem(
                        leading: UiAvatar(name: g.guardianName, size: 40),
                        title: g.guardianName,
                        detail:
                            '${relationTypeLabels[g.relationType] ?? g.relationType} · '
                            '${guardianSummary(g)}',
                        meta: g.status == 'ACTIVE'
                            ? null
                            : guardianStatusLabels[g.status] ?? g.status,
                        trailing: UiButton(
                          label: 'Ajustar',
                          variant: UiButtonVariant.secondary,
                          size: UiButtonSize.sm,
                          onPressed: () => _adjustGuardian(g),
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 24),
        UiSection(
          title: 'Ajustes',
          bare: true,
          child: UiItemList(
            children: [
              UiListItem(
                leading: const UiIconBox(icon: Icons.notifications_none_rounded, size: 36),
                title: 'Avisos y recordatorios',
                detail: 'Por dónde y cuándo te avisamos',
                chevron: true,
                onTap: () => context.push('/profile/patient/datos/avisos'),
              ),
              UiListItem(
                leading: const UiIconBox(icon: Icons.sos_rounded, tone: UiTone.error, size: 36),
                title: 'Botón de pánico',
                detail: 'Avisa a tu clínica si tienes una urgencia',
                chevron: true,
                onTap: () => context.push('/profile/patient/datos/panico'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ContactSheet extends StatefulWidget {
  const _ContactSheet({required this.patient});

  final Patient patient;

  @override
  State<_ContactSheet> createState() => _ContactSheetState();
}

class _ContactSheetState extends State<_ContactSheet> {
  late final _phone = TextEditingController(text: widget.patient.phone ?? '');
  late final _email = TextEditingController(text: widget.patient.email ?? '');
  late final _address = TextEditingController(text: widget.patient.address ?? '');

  @override
  void dispose() {
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _changes {
    final p = widget.patient;
    String? orNull(String v) => v.trim().isEmpty ? null : v.trim();
    return {
      if (orNull(_phone.text) != p.phone) 'phone': orNull(_phone.text),
      if (orNull(_email.text) != p.email) 'email': orNull(_email.text),
      if (orNull(_address.text) != p.address) 'address': orNull(_address.text),
    };
  }

  @override
  Widget build(BuildContext context) {
    final wide = context.uiWide;
    final changes = _changes;
    return UiSheet(
      title: 'Editar contacto',
      subtitle: 'Si cambias el teléfono o el correo, tendrás que verificarlo.',
      actions: [
        UiButton(
          label: 'Cancelar',
          variant: UiButtonVariant.secondary,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Guardar',
          expand: !wide,
          reason: changes.isEmpty ? 'Sin cambios' : null,
          onPressed: changes.isEmpty ? null : () => Navigator.of(context).pop(changes),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          UiField(
            label: 'Teléfono o WhatsApp',
            controller: _phone,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            onChanged: (_) => setState(() {}),
          ),
          UiField(
            label: 'Correo',
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            onChanged: (_) => setState(() {}),
          ),
          UiField(
            label: 'Dirección',
            controller: _address,
            lines: 2,
            autofillHints: const [AutofillHints.fullStreetAddress],
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    );
  }
}

class _CodeSheet extends StatefulWidget {
  const _CodeSheet({required this.email});

  final bool email;

  @override
  State<_CodeSheet> createState() => _CodeSheetState();
}

class _CodeSheetState extends State<_CodeSheet> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = context.uiWide;
    final ok = _code.text.trim().length == 6;
    return UiSheet(
      title: widget.email ? 'Verifica tu correo' : 'Verifica tu WhatsApp',
      subtitle: widget.email
          ? 'Te enviamos un código de 6 dígitos a tu correo.'
          : 'Te enviamos un código de 6 dígitos por WhatsApp.',
      actions: [
        UiButton(
          label: 'Cancelar',
          variant: UiButtonVariant.secondary,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Verificar',
          expand: !wide,
          reason: ok ? null : 'Escribe los 6 dígitos',
          onPressed: ok ? () => Navigator.of(context).pop(_code.text.trim()) : null,
        ),
      ],
      child: UiField(
        label: 'Código',
        controller: _code,
        hint: '000000',
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(6),
        ],
        autofillHints: const [AutofillHints.oneTimeCode],
        autofocus: true,
        onChanged: (_) => setState(() {}),
      ),
    );
  }
}

/// Un ajuste de «Mis datos» en su propia pantalla, mientras llega su rediseño.
class MyDataSettingPage extends StatelessWidget {
  const MyDataSettingPage.notifications({super.key}) : panic = false;

  const MyDataSettingPage.panic({super.key}) : panic = true;

  final bool panic;

  @override
  Widget build(BuildContext context) {
    final pad = context.uiPagePad;
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        UiSubpageHeader(
          title: panic ? 'Botón de pánico' : 'Avisos y recordatorios',
          subtitle: panic
              ? 'Avisa a tu clínica si tienes una urgencia.'
              : 'Qué te avisamos y por dónde.',
          backLabel: 'Mis datos',
          onBack: () => context.canPop() ? context.pop() : context.go('/profile/patient/datos'),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: panic ? const PanicSection() : NotificationPreferencesSection.patient(),
            ),
          ),
        ),
      ],
    );
  }
}

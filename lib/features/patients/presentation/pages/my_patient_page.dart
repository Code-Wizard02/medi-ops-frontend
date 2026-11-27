import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../clinical/presentation/components/subject_clinical_section.dart';
import '../../../clinical/presentation/components/vitals_widgets.dart';
import '../../domain/patient_models.dart';
import '../../infrastructure/patients_repository.dart';
import '../components/patient_dialogs.dart';
import '../../../prescriptions/presentation/components/subject_prescriptions_section.dart';
import '../../../panic/presentation/components/panic_section.dart';
import '../../../notifications/presentation/components/notification_preferences_section.dart';

/// Mi expediente como paciente (HU-008b, HU-011a, HU-012a).
///
/// Sólo contacto y dirección son editables; la identidad legal la corrige la clínica.
/// Un teléfono o correo nuevo se verifica con un código antes de usarse.
class MyPatientPage extends StatefulWidget {
  const MyPatientPage({super.key});

  @override
  State<MyPatientPage> createState() => _MyPatientPageState();
}

class _MyPatientPageState extends State<MyPatientPage> {
  final _repo = serviceLocator<PatientsRepository>();
  MyPatient? _mine;
  PatientsFailure? _failure;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await _repo.me();
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case Success(value: final mine):
          _mine = mine;
          _failure = null;
        case FailureResult(failure: final f):
          _failure = f is PatientsFailure ? f : PatientsFailure(f.message);
      }
    });
  }

  Future<void> _editContact() async {
    final p = _mine!.patient;
    final phone = TextEditingController(text: p.phone ?? '');
    final email = TextEditingController(text: p.email ?? '');
    final address = TextEditingController(text: p.address ?? '');
    final ok = await showShadDialog<bool>(
      context: context,
      builder: (dialogContext) => ShadDialog(
        title: const Text('Mis datos de contacto'),
        description: const Text(
            'Si cambias teléfono o correo tendrás que verificarlo antes de que se use.'),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          ShadButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Guardar'),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppDimensions.gap8,
            ShadInput(controller: phone, placeholder: const Text('Teléfono / WhatsApp')),
            AppDimensions.gap12,
            ShadInput(controller: email, placeholder: const Text('Correo')),
            AppDimensions.gap12,
            ShadInput(controller: address, placeholder: const Text('Dirección')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    String? orNull(String v) => v.trim().isEmpty ? null : v.trim();
    final changes = <String, dynamic>{
      if (orNull(phone.text) != p.phone) 'phone': orNull(phone.text),
      if (orNull(email.text) != p.email) 'email': orNull(email.text),
      if (orNull(address.text) != p.address) 'address': orNull(address.text),
    };
    if (changes.isEmpty) return;
    final result = await _repo.updateMe(p.version, changes);
    if (!mounted) return;
    switch (result) {
      case Success(value: final mine):
        setState(() => _mine = mine);
        toast(context, 'Datos actualizados.');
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
    toast(
      context,
      channel == 'EMAIL'
          ? 'Enviamos un código de 6 dígitos a tu correo electrónico.'
          : 'Enviamos un código de 6 dígitos a tu WhatsApp.',
    );
    final code = TextEditingController();
    final entered = await showShadDialog<String>(
      context: context,
      builder: (dialogContext) => ShadDialog(
        title: const Text('Verificar contacto'),
        description: Text(
          channel == 'EMAIL'
              ? 'Escribe el código de 6 dígitos que enviamos a tu correo electrónico.'
              : 'Escribe el código de 6 dígitos que enviamos a tu WhatsApp.',
        ),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          ShadButton(
            onPressed: () => Navigator.of(dialogContext).pop(code.text.trim()),
            child: const Text('Verificar'),
          ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
          child: ShadInput(
            controller: code,
            placeholder: const Text('000000'),
            keyboardType: TextInputType.number,
            maxLength: 6,
          ),
        ),
      ),
    );
    if (entered == null || entered.isEmpty || !mounted) return;
    final result = await _repo.confirmVerification(channel, entered);
    if (!mounted) return;
    switch (result) {
      case Success(value: final mine):
        setState(() => _mine = mine);
        toast(context, 'Contacto verificado.');
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  Future<void> _adjustGuardian(Guardian g) async {
    final body = await GuardianFormDialog.show(context, current: g);
    if (body == null || !mounted) return;
    final result = await _repo.updateMyGuardian(g.guardianUserId, body);
    if (!mounted) return;
    toast(
      context,
      switch (result) {
        Success() => 'Representación actualizada.',
        FailureResult(failure: final f) => f.message,
      },
      error: result is FailureResult,
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(LucideIcons.arrowLeft, color: colors.textHeading),
          onPressed: () => context.canPop() ? context.pop() : context.go('/profile'),
        ),
        title: Text('Mi expediente', style: AppTypography.heading3(context)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _mine == null
              ? Center(
                  child: Padding(
                    padding: AppDimensions.paddingPage,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _failure?.code == 'SIN_EXPEDIENTE'
                              ? 'Tu cuenta aún no está vinculada a un expediente. '
                                  'Puedes buscar tu clínica en el directorio para solicitar tu alta, '
                                  'o pedirle que vincule tu cuenta tras verificar tu identificación.'
                              : _failure?.message ?? 'No se pudo cargar tu expediente.',
                          textAlign: TextAlign.center,
                        ),
                        AppDimensions.gap16,
                        ShadButton(
                          leading: const Icon(LucideIcons.search, size: 16),
                          onPressed: () => context.go('/directorio'),
                          child: const Text('Buscar clínicas en el directorio'),
                        ),
                      ],
                    ),
                  ),
                )
              : _body(context),
    );
  }

  Widget _body(BuildContext context) {
    final colors = AppColors.of(context);
    final p = _mine!.patient;
    Widget row(String label, String? value, {Widget? trailing}) => Padding(
          padding: const EdgeInsets.only(bottom: AppDimensions.space8),
          child: Row(
            children: [
              SizedBox(
                width: 150,
                child: Text(label,
                    style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted)),
              ),
              Expanded(child: Text(value == null || value.isEmpty ? '—' : value)),
              ?trailing,
            ],
          ),
        );
    Widget verify(bool verified, String channel) => verified
        ? const StatusBadge(label: 'Verificado', type: StatusType.success, showDot: false)
        : ShadButton.link(onPressed: () => _verify(channel), child: const Text('Verificar'));

    return SingleChildScrollView(
      padding: AppDimensions.paddingPage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(p.fullName, style: AppTypography.heading2(context)),
          AppDimensions.gap16,
          row('Nacimiento', formatDate(p.birthDate)),
          row('Documento', p.document == null ? null : '${p.document!.type} ${p.document!.number}'),
          row('Teléfono', p.phone, trailing: p.phone == null ? null : verify(p.phoneVerified, 'WHATSAPP')),
          row('Correo', p.email, trailing: p.email == null ? null : verify(p.emailVerified, 'EMAIL')),
          row('Dirección', p.address),
          AppDimensions.gap8,
          Wrap(
            spacing: AppDimensions.space8,
            runSpacing: AppDimensions.space8,
            children: [
              ShadButton.outline(
                onPressed: _editContact,
                leading: const Icon(LucideIcons.pencil, size: 14),
                child: const Text('Editar contacto'),
              ),
              ShadButton.outline(
                onPressed: () => context.push('/directorio'),
                leading: const Icon(LucideIcons.building2, size: 14),
                child: const Text('Directorio de clínicas'),
              ),
            ],
          ),
          AppDimensions.gap8,
          Text('El nombre, el documento y la fecha de nacimiento los corrige tu clínica.',
              style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted)),
          AppDimensions.gap32,
          Text('Mis representantes', style: AppTypography.labelLarge(context)),
          AppDimensions.gap8,
          if (_mine!.guardians.isEmpty)
            Text('Nadie te representa.',
                style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted)),
          for (final g in _mine!.guardians)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(g.guardianName),
              subtitle: Text([
                relationTypeLabels[g.relationType] ?? g.relationType,
                guardianStatusLabels[g.status] ?? g.status,
                if (g.enabledActions.isNotEmpty)
                  g.enabledActions.map((a) => guardianPermissionLabels[a] ?? a).join(', '),
              ].join(' · ')),
              trailing: g.status == 'REVOKED'
                  ? null
                  : ShadButton.outline(
                      size: ShadButtonSize.sm,
                      onPressed: () => _adjustGuardian(g),
                      child: const Text('Ajustar'),
                    ),
            ),
          AppDimensions.gap32,
          NotificationPreferencesSection.patient(),
          AppDimensions.gap16,
          const SubjectVitalsSection(),
          AppDimensions.gap16,
          const SubjectPrescriptionsSection(),
          AppDimensions.gap16,
          const SubjectClinicalSection(),
          AppDimensions.gap16,
          const PanicSection(),
        ],
      ),
    );
  }
}

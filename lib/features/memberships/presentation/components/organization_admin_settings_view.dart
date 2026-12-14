import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/domain/entities/mfa_models.dart';
import '../../../auth/infrastructure/repositories/mfa_repository.dart';
import '../../../organizations/domain/repositories/organization_repository.dart';
import '../../../organizations/presentation/state/clinic_created.dart';
import '../../../patients/infrastructure/directory_repository.dart';

/// Opciones de la verificación en dos pasos, en palabras de la clínica.
const mfaPolicyOptions = [
  (MfaPolicyValues.optional, 'Opcional', 'Cada quien decide si la activa.'),
  (
    MfaPolicyValues.requiredStaff,
    'Para quien atiende o administra',
    'Medicina, enfermería, recepción y administración.',
  ),
  (
    MfaPolicyValues.requiredAll,
    'Para todo el equipo',
    'También quien sólo es integrante sin área.',
  ),
];

/// Configuración de la clínica (`org.admin`): directorio y ciudad, y verificación en dos
/// pasos. Cada bloque se guarda por separado y sólo si cambió.
class OrganizationAdminSettingsView extends StatefulWidget {
  const OrganizationAdminSettingsView({super.key, required this.organizationId});

  final String organizationId;

  @override
  State<OrganizationAdminSettingsView> createState() => _OrganizationAdminSettingsViewState();
}

class _OrganizationAdminSettingsViewState extends State<OrganizationAdminSettingsView> {
  final _orgRepo = serviceLocator<OrganizationRepository>();
  final _directoryRepo = serviceLocator<DirectoryRepository>();
  final _mfaRepo = serviceLocator<MfaRepository>();
  final _city = TextEditingController();

  bool _loading = true;
  bool _savingDirectory = false;
  bool _savingMfa = false;

  /// No se pudo leer cómo está: se muestran los controles, pero se dice.
  bool _unknown = false;

  bool _inDirectory = true;
  String _savedCity = '';
  bool _savedInDirectory = true;

  /// Null si no se sabe (no se elige nada por la clínica).
  String? _mfa;
  String? _savedMfa;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant OrganizationAdminSettingsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.organizationId != widget.organizationId) _load();
  }

  @override
  void dispose() {
    _city.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await _orgRepo.getOrganization(widget.organizationId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (res) {
        case Success(value: final org):
          _unknown = false;
          _savedInDirectory = org.inDirectory ?? (org.type != 'SOLO_PRACTICE');
          _savedCity = org.city ?? '';
          _savedMfa = MfaPolicyValues.all.contains(org.mfaPolicy)
              ? org.mfaPolicy!
              : MfaPolicyValues.optional;
        case FailureResult():
          // Lo que se eligió al crearla en esta sesión, si se sabe.
          final known = createdClinics[widget.organizationId];
          _unknown = true;
          _savedInDirectory = known?.inDirectory ?? true;
          _savedCity = known?.city ?? '';
          _savedMfa = null;
      }
      _inDirectory = _savedInDirectory;
      _city.text = _savedCity;
      _mfa = _savedMfa;
    });
  }

  bool get _directoryChanged =>
      _unknown || _inDirectory != _savedInDirectory || _city.text.trim() != _savedCity;

  Future<void> _saveDirectory() async {
    setState(() => _savingDirectory = true);
    final res = await _directoryRepo.updateOrganizationDirectory(
      widget.organizationId,
      inDirectory: _inDirectory,
      city: _city.text.trim(),
    );
    if (!mounted) return;
    setState(() => _savingDirectory = false);
    switch (res) {
      case Success(value: final updated):
        setState(() {
          _savedInDirectory = _inDirectory = updated.inDirectory;
          _savedCity = updated.city ?? '';
          _city.text = _savedCity;
          if (_mfa != null) _unknown = false;
        });
        createdClinics[widget.organizationId] = (
          inDirectory: updated.inDirectory,
          city: updated.city,
        );
        showUiToast(
          context,
          updated.inDirectory ? 'Apareces en el directorio' : 'Ya no apareces en el directorio',
          icon: Icons.check_circle_rounded,
        );
      case FailureResult(failure: final f):
        showUiToast(
          context,
          'No se guardó el directorio',
          subtitle: f.message,
          icon: Icons.error_outline_rounded,
          tone: UiTone.error,
        );
    }
  }

  Future<void> _saveMfa() async {
    final policy = _mfa;
    if (policy == null) return;
    setState(() => _savingMfa = true);
    final res = await _mfaRepo.updateOrganizationMfaPolicy(
      widget.organizationId,
      mfaPolicy: policy,
    );
    if (!mounted) return;
    setState(() => _savingMfa = false);
    switch (res) {
      case Success(value: final updated):
        setState(() => _savedMfa = _mfa = updated.mfaPolicy);
        showUiToast(
          context,
          'Guardaste la verificación en dos pasos',
          icon: Icons.check_circle_rounded,
        );
      case FailureResult(failure: final f):
        showUiToast(
          context,
          'No se guardó la verificación',
          subtitle: f.message,
          icon: Icons.error_outline_rounded,
          tone: UiTone.error,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Column(
        children: [
          SizedBox(height: 180, child: UiShimmer()),
          SizedBox(height: 16),
          SizedBox(height: 220, child: UiShimmer()),
        ],
      );
    }
    final directory = _directory(context);
    final mfa = _verification(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_unknown) ...[
          const UiNotice(
            tone: UiTone.warning,
            icon: Icons.info_outline_rounded,
            title: 'No pudimos leer la configuración actual',
            body: 'Revisa cada opción antes de guardar: se aplica lo que elijas aquí.',
          ),
          const SizedBox(height: 16),
        ],
        if (context.uiWide)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: directory),
                const SizedBox(width: 24),
                Expanded(child: mfa),
              ],
            ),
          )
        else ...[
          directory,
          const SizedBox(height: 24),
          mfa,
        ],
      ],
    );
  }

  Widget _directory(BuildContext context) {
    final ui = context.ui;
    return UiSection(
      title: 'Directorio',
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Aparecer en el directorio',
                        style: ui.text.item.copyWith(fontSize: 14.5),
                      ),
                      Text(
                        'Los pacientes te encuentran por nombre o ciudad y piden su alta.',
                        style: ui.text.meta,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                UiSwitch(
                  value: _inDirectory,
                  semanticLabel: 'Aparecer en el directorio',
                  onChanged: _savingDirectory ? null : (v) => setState(() => _inDirectory = v),
                ),
              ],
            ),
            const SizedBox(height: 16),
            UiField(
              label: 'Ciudad',
              controller: _city,
              hint: 'Por ejemplo, Guadalajara',
              help: 'Se muestra junto al nombre en el directorio.',
              prefixIcon: Icons.place_outlined,
              inputFormatters: [LengthLimitingTextInputFormatter(120)],
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: UiButton(
                label: 'Guardar',
                size: UiButtonSize.sm,
                loading: _savingDirectory,
                onPressed: _directoryChanged && !_savingDirectory ? _saveDirectory : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _verification(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return UiSection(
      title: 'Verificación en dos pasos',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Además de la contraseña, un código de una app de autenticación.',
              style: ui.text.meta.copyWith(fontSize: 13.5, color: c.textSecondary),
            ),
            const SizedBox(height: 4),
            for (final (id, title, help) in mfaPolicyOptions) ...[
              if (id != mfaPolicyOptions.first.$1) Container(height: 1, color: uiSubtleBorder(c)),
              Semantics(
                inMutuallyExclusiveGroup: true,
                selected: _mfa == id,
                button: true,
                label: title,
                excludeSemantics: true,
                child: UiPressable(
                  onTap: _savingMfa ? null : () => setState(() => _mfa = id),
                  focusRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 20,
                          height: 20,
                          margin: const EdgeInsets.only(top: 1),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _mfa == id ? c.primary : c.border,
                              width: _mfa == id ? 6 : 1.6,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: ui.text.item.copyWith(fontSize: 14.5)),
                              Text(help, style: ui.text.meta),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            Text('Quien no la tenga la configura la próxima vez que entre.', style: ui.text.meta),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: UiButton(
                label: 'Guardar',
                size: UiButtonSize.sm,
                loading: _savingMfa,
                reason: _mfa == null ? 'Elige una opción' : null,
                onPressed: _mfa != null && _mfa != _savedMfa && !_savingMfa ? _saveMfa : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show activeOrganizationId;
import '../../domain/scheduling_models.dart';
import '../../infrastructure/scheduling_repository.dart';
import '../components/scheduling_widgets.dart';

/// Servicios y política de confirmación de la organización (AP-71, AP-147).
///
/// Lo configura quien gobierna la organización. Desactivar un servicio o cambiar la
/// política no toca las citas ya agendadas.
class SchedulingSettingsPage extends StatefulWidget {
  const SchedulingSettingsPage({super.key});

  @override
  State<SchedulingSettingsPage> createState() => _SchedulingSettingsPageState();
}

class _SchedulingSettingsPageState extends State<SchedulingSettingsPage> {
  final _repo = serviceLocator<SchedulingRepository>();
  Future<AppResult<SchedulingCatalog>>? _future;
  String? _org;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _org = activeOrganizationId(context);
      if (_org != null) setState(_reload);
    });
  }

  void _reload() => _future = _repo.catalog(_org!);

  Future<void> _policy(String value) async {
    final result = await _repo.setPolicy(_org!, value);
    if (!mounted) return;
    if (notifyAppointment(
      context,
      result,
      value == 'MANUAL'
          ? 'Las citas nuevas esperarán confirmación.'
          : 'Las citas nuevas se confirmarán solas.',
    )) {
      setState(_reload);
    }
  }

  Future<void> _edit([Service? current]) async {
    final input = await showShadDialog<_ServiceInput>(
      context: context,
      builder: (_) => _ServiceDialog(current: current),
    );
    if (input == null || !mounted) return;
    final result = await _repo.saveService(
      _org!,
      serviceId: current?.serviceId,
      name: input.name,
      durationMin: input.duration,
      modalities: input.modalities,
      active: input.active,
      requiresPayment: input.requiresPayment,
      price: input.price,
    );
    if (!mounted) return;
    if (notifyAppointment(
      context,
      result,
      current == null ? 'Servicio creado.' : 'Servicio actualizado.',
    )) {
      setState(_reload);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    return SingleChildScrollView(
      padding: AppDimensions.paddingPage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ShadButton.ghost(
                size: ShadButtonSize.sm,
                onPressed: () => context.canPop() ? context.pop() : context.go('/agenda'),
                child: const Icon(LucideIcons.arrowLeft, size: 16),
              ),
              Expanded(
                child: Text('Servicios y confirmación', style: AppTypography.heading2(context)),
              ),
            ],
          ),
          AppDimensions.gap16,
          FutureBuilder<AppResult<SchedulingCatalog>>(
            future: _future,
            builder: (context, snapshot) => switch (snapshot.connectionState == ConnectionState.done
                ? snapshot.data
                : null) {
              null => const Center(child: CircularProgressIndicator()),
              FailureResult(failure: final f) => Text(f.message, style: muted),
              Success(value: final c) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SchedulingCard(
                    title: 'Confirmación de citas',
                    icon: LucideIcons.badgeCheck,
                    subtitle: 'Las citas de servicios con pago esperan el pago en cualquier caso.',
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        UiPill(
                          label: 'Se confirman solas',
                          selected: c.confirmation == 'AUTOMATICA',
                          onPressed: c.confirmation == 'AUTOMATICA'
                              ? null
                              : () => _policy('AUTOMATICA'),
                        ),
                        UiPill(
                          label: 'Recepción o el médico confirman',
                          selected: c.confirmation == 'MANUAL',
                          onPressed: c.confirmation == 'MANUAL' ? null : () => _policy('MANUAL'),
                        ),
                      ],
                    ),
                  ),
                  AppDimensions.gap16,
                  SchedulingCard(
                    title: 'Servicios',
                    icon: LucideIcons.stethoscope,
                    action: ShadButton.outline(
                      size: ShadButtonSize.sm,
                      leading: const Icon(LucideIcons.plus, size: 14),
                      onPressed: _edit,
                      child: const Text('Nuevo'),
                    ),
                    child: c.services.isEmpty
                        ? Text('Sin servicios: crea uno para poder agendar.', style: muted)
                        : Column(
                            children: [
                              for (final s in c.services)
                                Container(
                                  margin: const EdgeInsets.only(bottom: AppDimensions.space8),
                                  padding: const EdgeInsets.all(AppDimensions.space12),
                                  decoration: BoxDecoration(
                                    border: Border.all(color: colors.border),
                                    borderRadius: AppDimensions.borderRadiusMd,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              s.active ? s.name : '${s.name} (inactivo)',
                                              style: AppTypography.labelMedium(context),
                                            ),
                                            Text(s.summary, style: muted),
                                          ],
                                        ),
                                      ),
                                      ShadButton.ghost(
                                        size: ShadButtonSize.sm,
                                        onPressed: () => _edit(s),
                                        child: const Text('Editar'),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            },
          ),
        ],
      ),
    );
  }
}

class _ServiceInput {
  const _ServiceInput(
    this.name,
    this.duration,
    this.modalities,
    this.active,
    this.requiresPayment,
    this.price,
  );

  final String name;
  final int duration;
  final List<String> modalities;
  final bool active;
  final bool requiresPayment;
  final String? price;
}

class _ServiceDialog extends StatefulWidget {
  const _ServiceDialog({this.current});

  final Service? current;

  @override
  State<_ServiceDialog> createState() => _ServiceDialogState();
}

class _ServiceDialogState extends State<_ServiceDialog> {
  late final _name = TextEditingController(text: widget.current?.name ?? '');
  late final _duration = TextEditingController(text: '${widget.current?.durationMin ?? 30}');
  late final _price = TextEditingController(text: widget.current?.price ?? '');
  late final _modalities = <String>{
    ...?widget.current?.modalities,
    if (widget.current == null) 'PRESENCIAL',
  };
  late bool _active = widget.current?.active ?? true;
  late bool _paid = widget.current?.requiresPayment ?? false;
  String? _error;

  void _save() {
    final minutes = int.tryParse(_duration.text.trim());
    if (_name.text.trim().length < 3) {
      setState(() => _error = 'El nombre lleva al menos 3 caracteres.');
      return;
    }
    if (minutes == null || minutes < 5 || minutes > 240 || minutes % 5 != 0) {
      setState(() => _error = 'La duración va de 5 a 240 minutos, en múltiplos de 5.');
      return;
    }
    if (_modalities.isEmpty) {
      setState(() => _error = 'Elige al menos una modalidad.');
      return;
    }
    if (_paid && double.tryParse(_price.text.trim()) == null) {
      setState(() => _error = 'Un servicio con pago lleva importe.');
      return;
    }
    Navigator.of(context).pop(
      _ServiceInput(
        _name.text.trim(),
        minutes,
        ['PRESENCIAL', 'VIDEOCONSULTA'].where(_modalities.contains).toList(),
        _active,
        _paid,
        _price.text.trim().isEmpty ? null : _price.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ShadDialog(
      title: Text(widget.current == null ? 'Nuevo servicio' : 'Editar servicio'),
      constraints: const BoxConstraints(maxWidth: 480),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton(onPressed: _save, child: const Text('Guardar')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          ShadInput(controller: _name, placeholder: const Text('Nombre, p. ej. Consulta general')),
          AppDimensions.gap8,
          Row(
            children: [
              SizedBox(
                width: 120,
                child: ShadInput(
                  controller: _duration,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  trailing: const Text('min'),
                ),
              ),
            ],
          ),
          AppDimensions.gap12,
          Wrap(
            spacing: 8,
            children: [
              for (final m in const ['PRESENCIAL', 'VIDEOCONSULTA'])
                UiPill(
                  label: modalityLabels[m]!,
                  selected: _modalities.contains(m),
                  onPressed: () => setState(
                    () => _modalities.contains(m) ? _modalities.remove(m) : _modalities.add(m),
                  ),
                ),
            ],
          ),
          AppDimensions.gap12,
          ShadCheckbox(
            value: _paid,
            onChanged: (v) => setState(() => _paid = v),
            label: const Text('Exige pago'),
            sublabel: const Text(
              'La cita nace con pago pendiente y se confirma automáticamente al aprobarse el cobro electrónico.',
            ),
          ),
          if (_paid) ...[
            AppDimensions.gap8,
            SizedBox(
              width: 160,
              child: ShadInput(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                leading: const Text('\$'),
                trailing: const Text('MXN'),
              ),
            ),
          ],
          AppDimensions.gap8,
          ShadCheckbox(
            value: _active,
            onChanged: (v) => setState(() => _active = v),
            label: const Text('Activo'),
            sublabel: const Text('Uno inactivo no se ofrece; sus citas se conservan.'),
          ),
          if (_error != null) ...[
            AppDimensions.gap8,
            Text(_error!, style: AppTypography.bodySmall(context).copyWith(color: colors.error)),
          ],
        ],
      ),
    );
  }
}

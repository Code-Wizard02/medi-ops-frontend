import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../ui/design_system/design_system.dart';
import '../../domain/scheduling_models.dart';

/// «30 min», «1 h», «1 h 30 min».
String serviceDuration(int minutes) {
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}

/// «800.00» → «$800»; «450.50» → «$450.50».
String servicePrice(String price) {
  final value = price.endsWith('.00') ? price.substring(0, price.length - 3) : price;
  return '\$$value';
}

/// «1 h · Presencial o Videoconsulta».
String serviceSummary(Service s) => [
  serviceDuration(s.durationMin),
  s.modalities.map((m) => modalityLabels[m] ?? m).join(' o '),
].join(' · ');

/// Lo que se guarda de un servicio.
typedef ServiceInput = ({
  String name,
  int duration,
  List<String> modalities,
  bool active,
  bool requiresPayment,
  String? price,
});

/// Guarda el servicio; devuelve el mensaje de error o null si se guardó.
typedef ServiceSaver = Future<String?> Function(ServiceInput input);

const _modes = [
  ('PRESENCIAL', 'Presencial', 'En la clínica', Icons.medical_services_outlined),
  ('VIDEOCONSULTA', 'Videoconsulta', 'Con enlace de videollamada', Icons.videocam_outlined),
];

const kServiceMinDuration = 5;
const kServiceMaxDuration = 240;

/// Lo que devuelve la hoja al guardar.
typedef ServiceSaved = ({String name, bool active});

/// Hoja para crear o editar un servicio. Se cierra con lo guardado ([ServiceSaved]).
class ServiceSheet extends StatefulWidget {
  const ServiceSheet({super.key, required this.save, this.current, this.paymentsReady});

  final Service? current;
  final ServiceSaver save;

  /// Si la clínica ya puede cobrar en línea; null si no se sabe.
  final bool? paymentsReady;

  @override
  State<ServiceSheet> createState() => _ServiceSheetState();
}

class _ServiceSheetState extends State<ServiceSheet> {
  late final _name = TextEditingController(text: widget.current?.name ?? '');
  late final _price = TextEditingController(
    text: widget.current?.price == null ? '' : servicePrice(widget.current!.price!).substring(1),
  );
  late int _duration = widget.current?.durationMin ?? 30;
  late final Set<String> _modalities = {
    ...?widget.current?.modalities,
    if (widget.current == null) 'PRESENCIAL',
  };
  late bool _charge = widget.current?.requiresPayment ?? false;
  late bool _active = widget.current?.active ?? true;
  String? _nameError, _modesError, _priceError, _error;
  bool _saving = false;

  bool get _editing => widget.current != null;
  bool get _hasErrors => _nameError != null || _modesError != null || _priceError != null;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  String get _cleanName => _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// Precio normalizado a dos decimales, como lo guarda el servidor.
  String? get _cleanPrice {
    final v = double.tryParse(_price.text.trim());
    return v?.toStringAsFixed(2);
  }

  bool get _changed {
    final c = widget.current;
    if (c == null) return true;
    return _cleanName != c.name ||
        _duration != c.durationMin ||
        !(_modalities.length == c.modalities.length && _modalities.containsAll(c.modalities)) ||
        _charge != c.requiresPayment ||
        (_charge && _cleanPrice != c.price) ||
        _active != c.active;
  }

  void _edited(VoidCallback change) => setState(() {
    change();
    _error = null;
  });

  Future<void> _save() async {
    final name = _cleanName;
    final price = _cleanPrice;
    setState(() {
      _nameError = name.length < 3 ? 'Escribe un nombre de al menos 3 letras.' : null;
      _modesError = _modalities.isEmpty ? 'Elige al menos una.' : null;
      _priceError = !_charge
          ? null
          : _price.text.trim().isEmpty
          ? 'Escribe el precio, por ejemplo 500.'
          : price == null || double.parse(price) <= 0
          ? 'Escribe un precio mayor que cero.'
          : null;
    });
    if (_hasErrors) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.save((
      name: name,
      duration: _duration,
      modalities: [
        for (final (id, _, _, _) in _modes)
          if (_modalities.contains(id)) id,
      ],
      active: _active,
      requiresPayment: _charge,
      price: _charge ? price : null,
    ));
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop<ServiceSaved>((name: name, active: _active));
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final unchanged = !_changed;
    return UiSheet(
      title: _editing ? 'Editar servicio' : 'Nuevo servicio',
      subtitle: _editing ? null : 'El paciente lo elige al pedir cita.',
      actionFlex: const [2, 3],
      actions: [
        UiButton(
          label: 'Cancelar',
          variant: UiButtonVariant.secondary,
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: _editing ? 'Guardar cambios' : 'Guardar servicio',
          expand: true,
          loading: _saving,
          reason: _hasErrors
              ? 'Revisa los campos marcados'
              : unchanged
              ? 'Sin cambios'
              : null,
          onPressed: _saving || _hasErrors || unchanged ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            UiNotice(
              tone: UiTone.error,
              icon: Icons.error_outline_rounded,
              title: 'No se guardó el servicio',
              body: _error,
            ),
            const SizedBox(height: 14),
          ],
          UiField(
            label: 'Nombre',
            controller: _name,
            hint: 'Por ejemplo, Consulta general',
            error: _nameError,
            inputFormatters: [LengthLimitingTextInputFormatter(80)],
            onChanged: (_) => _edited(() => _nameError = null),
          ),
          const SizedBox(height: 20),
          _Duration(
            minutes: _duration,
            onChanged: _saving ? null : (v) => _edited(() => _duration = v),
          ),
          _Group(
            'Cómo se atiende',
            help: _modesError == null ? 'Si eliges las dos, el paciente escoge al agendar.' : null,
            error: _modesError,
            child: Column(
              children: [
                for (final (id, title, detail, icon) in _modes) ...[
                  if (id != _modes.first.$1) const SizedBox(height: 8),
                  _ModeOption(
                    icon: icon,
                    title: title,
                    detail: detail,
                    selected: _modalities.contains(id),
                    onTap: () => _edited(() {
                      _modesError = null;
                      _modalities.contains(id) ? _modalities.remove(id) : _modalities.add(id);
                    }),
                  ),
                ],
              ],
            ),
          ),
          _Group(
            'Cobro',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                UiCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _SwitchRow(
                        title: 'Cobrar al agendar',
                        help:
                            'El paciente paga en línea al reservar y la cita se confirma con el pago.',
                        value: _charge,
                        onChanged: (v) => _edited(() {
                          _charge = v;
                          _priceError = null;
                        }),
                      ),
                      if (_charge) ...[
                        const SizedBox(height: 16),
                        UiField(
                          label: 'Precio',
                          controller: _price,
                          hint: '500',
                          unit: 'MXN',
                          error: _priceError,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(RegExp(r'^\d{0,7}(\.\d{0,2})?')),
                          ],
                          onChanged: (_) => _edited(() => _priceError = null),
                        ),
                      ],
                    ],
                  ),
                ),
                if (_charge && widget.paymentsReady == false) ...[
                  const SizedBox(height: 12),
                  const UiNotice(
                    tone: UiTone.warning,
                    icon: Icons.credit_card_rounded,
                    title: 'Aún no cobras en línea',
                    body:
                        'Mientras no conectes tu cuenta de cobros, estas citas quedan pendientes '
                        'de pago.',
                  ),
                ],
              ],
            ),
          ),
          if (_editing)
            _Group(
              'Disponibilidad',
              child: UiCard(
                padding: const EdgeInsets.all(14),
                child: _SwitchRow(
                  title: 'Se ofrece al agendar',
                  help: 'Apagado, ya no se puede elegir. Las citas que ya tiene se conservan.',
                  value: _active,
                  onChanged: (v) => _edited(() => _active = v),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.title, {required this.child, this.help, this.error});

  final String title;
  final Widget child;
  final String? help;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: ui.text.item.copyWith(fontSize: 14)),
          const SizedBox(height: 8),
          child,
          if (error != null) ...[
            const SizedBox(height: 8),
            Text(error!, style: ui.text.meta.copyWith(color: ui.colors.danger)),
          ] else if (help != null) ...[
            const SizedBox(height: 8),
            Text(help!, style: ui.text.meta),
          ],
        ],
      ),
    );
  }
}

/// Duración con − y + de 5 en 5 minutos.
class _Duration extends StatelessWidget {
  const _Duration({required this.minutes, required this.onChanged});

  final int minutes;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    Widget step(IconData icon, String label, int to) {
      final enabled = onChanged != null && to >= kServiceMinDuration && to <= kServiceMaxDuration;
      return UiPressable(
        onTap: enabled ? () => onChanged!(to) : null,
        semanticLabel: label,
        scale: 0.92,
        focusRadius: BorderRadius.circular(22),
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: c.border),
            ),
            child: Icon(icon, size: 20, color: c.text),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Duración', style: ui.text.item.copyWith(fontSize: 14)),
        const SizedBox(height: 8),
        Row(
          children: [
            step(Icons.remove_rounded, 'Cinco minutos menos', minutes - 5),
            Expanded(
              child: Semantics(
                liveRegion: true,
                label: 'Duración: ${serviceDuration(minutes)}',
                excludeSemantics: true,
                child: Text(
                  serviceDuration(minutes),
                  textAlign: TextAlign.center,
                  style: ui.text.item.copyWith(fontSize: 18),
                ),
              ),
            ),
            step(Icons.add_rounded, 'Cinco minutos más', minutes + 5),
          ],
        ),
        const SizedBox(height: 8),
        Text('De 5 en 5 minutos, hasta 4 horas.', style: ui.text.meta),
      ],
    );
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.icon,
    required this.title,
    required this.detail,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return UiPressable(
      onTap: onTap,
      scale: 0.99,
      focusRadius: BorderRadius.circular(16),
      checked: selected,
      semanticLabel: '$title. $detail',
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? c.primary : c.border, width: selected ? 1.6 : 1),
          ),
          child: Row(
            children: [
              UiIconBox(icon: icon, size: 36, tone: selected ? UiTone.brand : UiTone.neutral),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: ui.text.item.copyWith(fontSize: 14.5)),
                    Text(detail, style: ui.text.meta),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              UiCheckBox(value: selected),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.help,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String help;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: ui.text.item.copyWith(fontSize: 14.5)),
              Text(help, style: ui.text.meta),
            ],
          ),
        ),
        const SizedBox(width: 12),
        UiSwitch(value: value, onChanged: onChanged, semanticLabel: title),
      ],
    );
  }
}

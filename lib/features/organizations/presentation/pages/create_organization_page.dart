import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../auth/presentation/widgets/sign_in_layout.dart';
import '../../../onboarding/presentation/cubits/onboarding_cubit.dart';
import '../../../onboarding/presentation/cubits/onboarding_state.dart';
import '../cubits/organizations_cubit.dart';
import '../cubits/organizations_state.dart';
import '../state/clinic_created.dart';

/// Zonas horarias de México que se ofrecen al crear la clínica (IANA, nombre visible).
const clinicTimeZones = [
  ('America/Mexico_City', 'Centro · Ciudad de México'),
  ('America/Cancun', 'Sureste · Cancún'),
  ('America/Mazatlan', 'Pacífico · Mazatlán'),
  ('America/Hermosillo', 'Sonora · Hermosillo'),
  ('America/Tijuana', 'Noroeste · Tijuana'),
];

/// La zona que corresponde a la hora del dispositivo; Centro si no coincide con ninguna.
String guessClinicTimeZone(Duration offset) => switch (offset.inMinutes) {
  -300 => 'America/Cancun',
  -420 => 'America/Mazatlan',
  -480 => 'America/Tijuana',
  _ => 'America/Mexico_City',
};

/// Teléfono profesional en E.164: diez dígitos de México llevan +52.
String? professionalPhone(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  final digits = t.replaceAll(RegExp(r'\D'), '');
  if (t.startsWith('+')) return '+$digits';
  if (digits.length == 10) return '+52$digits';
  if (digits.length == 12 && digits.startsWith('52')) return '+$digits';
  return '+$digits';
}

/// Alta de una clínica o centro médico (HU-003b), en dos o tres pasos:
/// la clínica, si quien la crea también atiende y, sólo entonces y si aún no tiene uno,
/// su perfil médico.
class CreateOrganizationPage extends StatelessWidget {
  const CreateOrganizationPage({super.key, this.hasDoctorProfile, this.timeZoneOffset});

  /// Para pruebas; por omisión se lee de la sesión.
  final bool? hasDoctorProfile;

  /// Para pruebas; por omisión, el del dispositivo.
  final Duration? timeZoneOffset;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => serviceLocator<OrganizationsCubit>()),
        BlocProvider(create: (_) => serviceLocator<OnboardingCubit>()),
      ],
      child: _CreateOrganizationView(
        hasDoctorProfile: hasDoctorProfile,
        timeZoneOffset: timeZoneOffset ?? DateTime.now().timeZoneOffset,
      ),
    );
  }
}

class _CreateOrganizationView extends StatefulWidget {
  const _CreateOrganizationView({required this.hasDoctorProfile, required this.timeZoneOffset});

  final bool? hasDoctorProfile;
  final Duration timeZoneOffset;

  @override
  State<_CreateOrganizationView> createState() => _CreateOrganizationViewState();
}

class _CreateOrganizationViewState extends State<_CreateOrganizationView> {
  final _name = TextEditingController();
  final _city = TextEditingController();
  final _license = TextEditingController();
  final _specialty = TextEditingController();
  final _phone = TextEditingController();
  final _bio = TextEditingController();

  int _step = 0;
  String _type = 'CLINIC';
  late String _zone = guessClinicTimeZone(widget.timeZoneOffset);
  bool _inDirectory = true;

  /// 'DOCTOR' si también atiende, 'NONE' si sólo administra; null sin elegir.
  String? _role;
  String? _nameError;
  String? _licenseError;
  String? _specialtyError;
  String? _phoneError;
  bool _sending = false;
  String? _createdId;

  late final bool _hasProfile =
      widget.hasDoctorProfile ??
      switch (context.read<AuthCubit>().state) {
        Authenticated(profile: final p) => p.doctorProfile != null,
        _ => false,
      };

  /// Pasos en total: el perfil médico sólo hace falta si atiende y aún no lo tiene.
  int get _total => _role == 'NONE' || _hasProfile ? 2 : 3;
  bool get _isLast => _step == _total - 1;

  @override
  void dispose() {
    for (final c in [_name, _city, _license, _specialty, _phone, _bio]) {
      c.dispose();
    }
    super.dispose();
  }

  void _back() {
    if (_sending) return;
    if (_step > 0) {
      setState(() => _step--);
    } else {
      context.go('/onboarding/route-selection');
    }
  }

  bool _validate() {
    switch (_step) {
      case 0:
        final n = _name.text.trim().length;
        setState(
          () => _nameError = n < 3
              ? 'Escribe al menos 3 letras.'
              : n > 150
              ? 'Usa 150 caracteres o menos.'
              : null,
        );
        return _nameError == null;
      case 2:
        final license = _license.text.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
        final phone = professionalPhone(_phone.text);
        setState(() {
          _licenseError = license.length < 6 || license.length > 12
              ? 'De 6 a 12 letras o números, sin espacios.'
              : null;
          _specialtyError = _specialty.text.trim().length < 2 ? 'Escribe tu especialidad.' : null;
          _phoneError = phone != null && (phone.length < 11 || phone.length > 16)
              ? 'Escribe los 10 dígitos.'
              : null;
        });
        return _licenseError == null && _specialtyError == null && _phoneError == null;
      default:
        return _role != null;
    }
  }

  void _next() {
    if (!_validate()) return;
    if (_isLast) {
      _submit();
    } else {
      setState(() => _step++);
    }
  }

  void _submit() {
    final doctor = _role == 'DOCTOR';
    final withProfile = doctor && !_hasProfile;
    setState(() => _sending = true);
    context.read<OrganizationsCubit>().createOrganization(
      name: _name.text.trim(),
      type: _type,
      operationalRole: _role!,
      timeZone: _zone,
      city: _city.text.trim(),
      inDirectory: _inDirectory,
      licenseNumber: withProfile ? _license.text.replaceAll(RegExp(r'[^A-Za-z0-9]'), '') : null,
      specialty: withProfile ? _specialty.text.trim() : null,
      phoneNumber: withProfile ? professionalPhone(_phone.text) : null,
      bio: withProfile ? _bio.text.trim() : null,
    );
  }

  void _failed(OrganizationsFailureState state) {
    if (_createdId != null) {
      // La clínica ya existe: aunque no se pudo activar, la sesión la encontrará.
      context.read<AuthCubit>().initialize();
      return;
    }
    setState(() {
      _sending = false;
      switch (state.code) {
        case 'CEDULA_YA_REGISTRADA':
          _licenseError =
              'Esta cédula ya está registrada en MediOps. Si es tuya, escríbenos a soporte.';
          if (_total == 3) _step = 2;
        case 'CEDULA_INVALIDA':
          _licenseError = 'Revisa la cédula: de 6 a 12 letras o números.';
          if (_total == 3) _step = 2;
        case 'DATOS_MEDICOS_REQUERIDOS':
          _step = 2;
        default:
          showUiToast(
            context,
            'No pudimos crear la clínica',
            subtitle: state.message,
            icon: Icons.error_outline_rounded,
            tone: UiTone.error,
          );
      }
    });
  }

  void _activate() {
    final id = _createdId;
    if (id == null) return;
    context.read<OrganizationsCubit>().setActiveOrganization(id);
  }

  Future<void> _pickZone() async {
    final zone = await showUiSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => UiSheet(
        title: 'Zona horaria',
        subtitle: 'Las citas se agendan con esta hora.',
        child: UiOptionGroup([
          for (final (id, label) in clinicTimeZones)
            UiOption(label, selected: id == _zone, onTap: () => Navigator.of(context).pop(id)),
        ]),
      ),
    );
    if (zone != null && mounted) setState(() => _zone = zone);
  }

  @override
  Widget build(BuildContext context) {
    final step = switch (_step) {
      0 => _clinicStep(context),
      1 => _roleStep(context),
      _ => _profileStep(context),
    };
    return MultiBlocListener(
      listeners: [
        BlocListener<OrganizationsCubit, OrganizationsState>(
          listener: (context, state) {
            switch (state) {
              case OrganizationsFailureState():
                _failed(state);
              case OrganizationCreated(organization: final org):
                _createdId = org.id;
                clinicJustCreated.value = org.name;
                final city = _city.text.trim();
                createdClinics[org.id] = (
                  inDirectory: org.inDirectory ?? _inDirectory,
                  city: org.city ?? (city.isEmpty ? null : city),
                );
                // El servidor ya deja el alta completa; si el paso ya no aplica, se sigue.
                context.read<OnboardingCubit>().advanceStep(
                  expectedStep: 'ROUTE_SELECTED',
                  nextStep: 'COMPLETED',
                );
              case ActiveOrganizationLoaded():
                context.read<AuthCubit>().initialize();
              default:
            }
          },
        ),
        BlocListener<OnboardingCubit, OnboardingState>(
          listener: (context, state) {
            if (state is OnboardingFailureState ||
                (state is OnboardingLoaded && state.status.currentStep == 'COMPLETED')) {
              _activate();
            }
          },
        ),
      ],
      child: SignInLayout(
        onBack: _back,
        backLabel: _step == 0 ? 'Volver a elegir cómo usarás MediOps' : 'Paso anterior',
        alignTop: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Progress(step: _step + 1, total: _total),
            step,
            const SizedBox(height: 26),
            Row(
              children: [
                if (_step > 0) ...[
                  UiButton(
                    label: 'Atrás',
                    variant: UiButtonVariant.secondary,
                    icon: Icons.arrow_back_rounded,
                    onPressed: _sending ? null : _back,
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: UiButton(
                    label: !_isLast
                        ? 'Continuar'
                        : _sending
                        ? 'Creando tu clínica…'
                        : 'Crear clínica',
                    expand: true,
                    loading: _sending,
                    reason: _step == 1 && _role == null ? 'Elige una opción' : null,
                    onPressed: _sending || (_step == 1 && _role == null) ? null : _next,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _clinicStep(BuildContext context) {
    final ui = context.ui;
    final zone = clinicTimeZones.firstWhere(
      (z) => z.$1 == _zone,
      orElse: () => clinicTimeZones.first,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Title('Tu clínica', 'Así la verán tus pacientes y tu equipo.'),
        UiField(
          label: 'Nombre',
          controller: _name,
          hint: 'Por ejemplo, Clínica del Valle',
          error: _nameError,
          textInputAction: TextInputAction.next,
          inputFormatters: [LengthLimitingTextInputFormatter(150)],
          onChanged: (_) {
            if (_nameError != null) setState(() => _nameError = null);
          },
        ),
        const SizedBox(height: 16),
        Text('Tipo', style: ui.text.item.copyWith(fontSize: 14)),
        const SizedBox(height: 8),
        SignInOption(
          icon: Icons.apartment_rounded,
          title: 'Clínica',
          help: 'Consultorios con uno o varios médicos',
          selected: _type == 'CLINIC',
          onTap: () => setState(() => _type = 'CLINIC'),
        ),
        const SizedBox(height: 8),
        SignInOption(
          icon: Icons.local_hospital_outlined,
          title: 'Centro médico',
          help: 'Varias especialidades y servicios',
          selected: _type == 'MEDICAL_CENTER',
          onTap: () => setState(() => _type = 'MEDICAL_CENTER'),
        ),
        const SizedBox(height: 16),
        UiField(
          label: 'Ciudad (opcional)',
          controller: _city,
          hint: 'Por ejemplo, Guadalajara',
          prefixIcon: Icons.place_outlined,
          inputFormatters: [LengthLimitingTextInputFormatter(120)],
        ),
        const SizedBox(height: 16),
        UiSelectField(
          label: 'Zona horaria',
          value: zone.$2,
          help: 'Las citas se agendan con esta hora.',
          onTap: _pickZone,
        ),
        const SizedBox(height: 16),
        UiCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Aparecer en el directorio', style: ui.text.item.copyWith(fontSize: 14.5)),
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
                onChanged: (v) => setState(() => _inDirectory = v),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _roleStep(BuildContext context) {
    final name = _name.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Title(
          '¿Vas a atender pacientes?',
          'En $name serás la persona dueña. Esto lo puedes cambiar después.',
        ),
        SignInOption(
          icon: Icons.medical_services_outlined,
          title: 'Sí, también atiendo',
          help: _hasProfile
              ? 'Usamos tu perfil médico: agenda, expedientes y recetas'
              : 'Tendrás agenda, expedientes y recetas',
          selected: _role == 'DOCTOR',
          onTap: () => setState(() => _role = 'DOCTOR'),
        ),
        const SizedBox(height: 8),
        SignInOption(
          icon: Icons.manage_accounts_outlined,
          title: 'No, sólo administro',
          help: 'Equipo, servicios, pagos e indicadores; sin expedientes',
          selected: _role == 'NONE',
          onTap: () => setState(() => _role = 'NONE'),
        ),
        if (_role == 'NONE') ...[
          const SizedBox(height: 16),
          const UiNotice(
            tone: UiTone.info,
            icon: Icons.shield_outlined,
            body: 'Administrar no da acceso a los expedientes: eso es sólo para quien atiende.',
          ),
        ],
      ],
    );
  }

  Widget _profileStep(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Title('Tu perfil médico', 'Lo verán tus pacientes al agendar y en sus recetas.'),
        UiField(
          label: 'Cédula profesional',
          controller: _license,
          hint: 'Por ejemplo, 12345678',
          help: 'De 6 a 12 caracteres, sin espacios.',
          error: _licenseError,
          inputFormatters: [LengthLimitingTextInputFormatter(14)],
          onChanged: (_) {
            if (_licenseError != null) setState(() => _licenseError = null);
          },
        ),
        const SizedBox(height: 16),
        UiField(
          label: 'Especialidad',
          controller: _specialty,
          hint: 'Por ejemplo, Medicina familiar',
          error: _specialtyError,
          inputFormatters: [LengthLimitingTextInputFormatter(100)],
          onChanged: (_) {
            if (_specialtyError != null) setState(() => _specialtyError = null);
          },
        ),
        const SizedBox(height: 16),
        UiField(
          label: 'Teléfono profesional (opcional)',
          controller: _phone,
          hint: '33 1234 5678',
          prefixIcon: Icons.phone_outlined,
          keyboardType: TextInputType.phone,
          error: _phoneError,
          inputFormatters: [LengthLimitingTextInputFormatter(16)],
          onChanged: (_) {
            if (_phoneError != null) setState(() => _phoneError = null);
          },
        ),
        const SizedBox(height: 16),
        UiField(
          label: 'Semblanza (opcional)',
          controller: _bio,
          hint: 'Tu experiencia y cómo atiendes',
          help: 'Hasta 1000 caracteres.',
          lines: 3,
          inputFormatters: [LengthLimitingTextInputFormatter(1000)],
        ),
      ],
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.step, required this.total});

  final int step;
  final int total;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Semantics(
        label: 'Paso $step de $total',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Paso $step de $total',
                  style: ui.text.meta.copyWith(color: c.primary, fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                Text('Crear tu clínica', style: ui.text.meta),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 0; i < total; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      height: 5,
                      decoration: BoxDecoration(
                        color: i < step ? c.primary : c.border,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.title, this.help);

  final String title;
  final String help;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: ui.text.screen.copyWith(fontSize: context.uiWide ? 26 : 24)),
          ),
          const SizedBox(height: 6),
          Text(help, style: ui.text.body.copyWith(color: ui.colors.textSecondary)),
        ],
      ),
    );
  }
}

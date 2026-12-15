import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/cubits/settings_cubit.dart';
import '../../../../app/cubits/settings_state.dart';
import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/domain/entities/mfa_models.dart';
import '../../../auth/infrastructure/repositories/mfa_repository.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../invitations/domain/repositories/invitation_repository.dart';
import '../../../memberships/presentation/components/team_labels.dart' show teamDate;
import '../../../patients/infrastructure/patients_repository.dart';
import '../../../privacy/domain/repositories/privacy_repository.dart';
import '../../domain/entities/user_profile.dart';
import '../components/sign_out.dart';

/// Lo que el Perfil necesita saber además de la sesión: si la cuenta tiene expediente
/// propio, a cuántos representa, sus invitaciones, los dos pasos y el último aviso aceptado.
typedef ProfileExtras = ({
  bool patient,
  int represented,
  int invitations,
  MfaStatus? mfa,
  DateTime? privacyAcceptedAt,
});

Future<ProfileExtras> loadProfileExtras() async {
  final patients = serviceLocator<PatientsRepository>();
  final (me, represented, invitations, mfa, consents) = await (
    patients.me(),
    patients.represented(),
    serviceLocator<InvitationRepository>().getMyInvitations(),
    serviceLocator<MfaRepository>().getStatus(),
    serviceLocator<PrivacyRepository>().getConsentHistory(),
  ).wait;
  final now = DateTime.now();
  return (
    patient: me is Success,
    represented: switch (represented) {
      Success(value: final list) => list.length,
      _ => 0,
    },
    invitations: switch (invitations) {
      Success(value: final list) =>
        list.where((i) => i.status == 'PENDING' && i.expiresAt.isAfter(now)).length,
      _ => 0,
    },
    mfa: switch (mfa) {
      Success(value: final s) => s,
      _ => null,
    },
    privacyAcceptedAt: switch (consents) {
      Success(value: final list) when list.isNotEmpty =>
        list.map((c) => c.acceptedAt).reduce((a, b) => a.isAfter(b) ? a : b),
      _ => null,
    },
  );
}

/// Perfil (propuesta etapa 23): quién eres y tres grupos cortos con sólo lo que esta
/// cuenta usa. La clínica en uso ya está en la barra; lo que está en la navegación
/// (Citas, Mis pagos, Clínicas) no se repite aquí.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, this.load = loadProfileExtras});

  final Future<ProfileExtras> Function() load;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  ProfileExtras? _extras;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final extras = await widget.load();
    if (mounted) setState(() => _extras = extras);
  }

  /// Vuelve de una subpantalla y refresca lo que pudo cambiar (dos pasos, invitaciones).
  Future<void> _open(String path) async {
    await context.push(path);
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthCubit>().state;
    if (auth is! Authenticated) return const SizedBox.shrink();
    final profile = auth.profile;
    final ui = context.ui;
    final pad = context.uiPagePad;
    final groups = _Groups(profile: profile, extras: _extras, onOpen: _open);
    final signOut = Center(child: _SignOutButton(onTap: () => confirmSignOut(context)));

    if (context.uiWide) {
      return RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: EdgeInsets.fromLTRB(pad, 18, pad, 40),
          children: [
            Text('Perfil', style: ui.text.screen.copyWith(fontSize: 28)),
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 340,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          UiCard(child: _Identity(profile: profile, stacked: true)),
                          const SizedBox(height: 16),
                          signOut,
                        ],
                      ),
                    ),
                    const SizedBox(width: 28),
                    Expanded(child: groups),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 10, pad, 40),
        children: [
          _Identity(profile: profile),
          const SizedBox(height: 22),
          groups,
          const SizedBox(height: 16),
          signOut,
        ],
      ),
    );
  }
}

class _Identity extends StatelessWidget {
  const _Identity({required this.profile, this.stacked = false});

  final UserProfile profile;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final name = profile.fullName ?? profile.email;
    final doctor = profile.doctorProfile;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: ui.text.screen.copyWith(fontSize: 21)),
        const SizedBox(height: 2),
        Text(profile.email, style: ui.text.support),
        if (doctor != null) ...[
          const SizedBox(height: 4),
          Text(_doctorLine(doctor.specialty, doctor.licenseNumber), style: ui.text.meta),
        ],
      ],
    );
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiAvatar(name: name, size: 64),
          const SizedBox(height: 12),
          text,
        ],
      );
    }
    return Row(
      children: [
        UiAvatar(name: name, size: 56),
        const SizedBox(width: 16),
        Expanded(child: text),
      ],
    );
  }
}

String _doctorLine(String specialty, String license) =>
    [if (specialty.isNotEmpty) specialty, if (license.isNotEmpty) 'Cédula $license'].join(' · ');

const _paletteNames = {
  ColorPalette.clinic: 'color clínico',
  ColorPalette.blue: 'color azul',
  ColorPalette.green: 'color verde',
  ColorPalette.violet: 'color violeta',
  ColorPalette.orange: 'color naranja',
};

String appearanceSummary(SettingsState s) {
  final theme = switch (s.themeMode) {
    ThemeMode.system => 'Tema del sistema',
    ThemeMode.light => 'Tema claro',
    ThemeMode.dark => 'Tema oscuro',
  };
  return '$theme · ${_paletteNames[s.colorPalette]}';
}

class _Groups extends StatelessWidget {
  const _Groups({required this.profile, required this.extras, required this.onOpen});

  final UserProfile profile;
  final ProfileExtras? extras;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final e = extras;
    final doctor = profile.doctorProfile;
    final settings = context.watch<SettingsCubit>().state;
    final mfa = e?.mfa;
    final mfaDetail = switch (mfa) {
      null => 'Un código de tu teléfono al ingresar',
      MfaStatus(mfaEnabled: true) => 'Activada · un código de tu teléfono al ingresar',
      MfaStatus(isRequiredByAnyOrganization: true) => 'Desactivada · tu clínica la exige',
      _ => 'Desactivada · te la recomendamos',
    };
    final mfaMissing = mfa != null && !mfa.mfaEnabled && mfa.isRequiredByAnyOrganization;
    final represented = e?.represented ?? 0;

    Widget row(
      IconData icon,
      String title,
      String detail,
      String path, {
      Widget? trailing,
      UiTone tone = UiTone.brand,
    }) => UiListItem(
      leading: UiIconBox(icon: icon, tone: tone),
      title: title,
      detail: detail,
      trailing: trailing,
      chevron: true,
      onTap: () => onOpen(path),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 20,
      children: [
        if (e != null && e.patient)
          _Group(
            label: 'Tu atención',
            children: [
              row(
                Icons.monitor_heart_outlined,
                'Mi expediente',
                'Notas, signos, recetas y quién lo ve',
                '/profile/patient',
              ),
              row(
                Icons.person_outline_rounded,
                'Mis datos',
                'Contacto, domicilio y quién te representa',
                '/profile/patient/datos',
              ),
              if (represented > 0)
                row(
                  Icons.people_outline_rounded,
                  'Quienes representas',
                  represented == 1 ? '1 persona' : '$represented personas',
                  '/profile/represented',
                ),
            ],
          )
        else if (represented > 0)
          _Group(
            label: 'Representación',
            children: [
              row(
                Icons.people_outline_rounded,
                'Quienes representas',
                represented == 1 ? '1 persona' : '$represented personas',
                '/profile/represented',
              ),
            ],
          ),
        if (doctor != null)
          _Group(
            label: 'Tu trabajo',
            children: [
              row(
                Icons.medical_services_outlined,
                'Perfil profesional',
                _doctorLine(doctor.specialty, doctor.licenseNumber),
                '/profile/professional-info',
                trailing: doctor.verificationStatus == 'VERIFIED'
                    ? const UiStatusChip('Verificado', tone: UiTone.success)
                    : null,
              ),
            ],
          ),
        _Group(
          label: 'Tu cuenta',
          children: [
            row(
              Icons.lock_outline_rounded,
              'Datos y contraseña',
              'Nombre, correo y contraseña',
              '/profile/account-settings',
            ),
            row(
              Icons.verified_user_outlined,
              'Verificación en dos pasos',
              mfaDetail,
              '/profile/seguridad',
              trailing: mfaMissing ? const UiStatusChip('Falta', tone: UiTone.warning) : null,
            ),
            row(
              Icons.mail_outline_rounded,
              'Invitaciones',
              'Para unirte al equipo de una clínica',
              '/profile/invitations',
              trailing: (e?.invitations ?? 0) > 0
                  ? UiStatusChip(
                      e!.invitations == 1 ? '1 nueva' : '${e.invitations} nuevas',
                      tone: UiTone.info,
                    )
                  : null,
            ),
          ],
        ),
        _Group(
          label: 'Preferencias',
          children: [
            row(
              Icons.notifications_none_rounded,
              'Avisos y WhatsApp',
              'Qué te avisamos y por dónde',
              '/notificaciones/preferencias',
            ),
            row(
              Icons.palette_outlined,
              'Apariencia',
              appearanceSummary(settings),
              '/profile/appearance-settings',
            ),
            row(Icons.description_outlined, 'Privacidad', switch (e?.privacyAcceptedAt) {
              final DateTime at => 'Aceptaste el aviso el ${teamDate(at.toLocal())}',
              null => 'El aviso de privacidad que aceptaste',
            }, '/profile/privacy-history'),
          ],
        ),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.label, required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(padding: const EdgeInsets.only(left: 4, bottom: 8), child: UiGroupLabel(label)),
        UiItemList(children: children),
      ],
    );
  }
}

/// «Cerrar sesión» en rojo, discreto: un texto con su icono, no un botón lleno.
class _SignOutButton extends StatelessWidget {
  const _SignOutButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final color = ui.colors.danger;
    return UiPressable(
      onTap: onTap,
      semanticLabel: 'Cerrar sesión',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.logout_rounded, size: 18, color: color),
            const SizedBox(width: 8),
            Text('Cerrar sesión', style: ui.text.item.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}

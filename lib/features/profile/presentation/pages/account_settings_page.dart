import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../auth/presentation/cubits/change_password_cubit.dart';
import '../../../auth/presentation/cubits/change_password_state.dart';
import '../../../auth/presentation/widgets/register_form_widget.dart'
    show PasswordRules, PasswordRulesView;
import '../../../patients/infrastructure/patients_repository.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
import '../components/sign_out.dart';

/// Datos y contraseña: lo que identifica la cuenta, cambiar la contraseña y cerrar la
/// sesión en todos los dispositivos. Nombre y correo aún no se pueden editar en el
/// servidor, así que se muestran y se dice por qué.
class AccountSettingsPage extends StatefulWidget {
  const AccountSettingsPage({super.key, this.checkPatient = _hasOwnRecord});

  /// Con expediente propio aparece el atajo a «Tus datos como paciente».
  final Future<bool> Function() checkPatient;

  static Future<bool> _hasOwnRecord() async =>
      await serviceLocator<PatientsRepository>().me() is Success;

  @override
  State<AccountSettingsPage> createState() => _AccountSettingsPageState();
}

class _AccountSettingsPageState extends State<AccountSettingsPage> {
  bool _isPatient = false;

  @override
  void initState() {
    super.initState();
    widget.checkPatient().then((v) {
      if (mounted && v) setState(() => _isPatient = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isPatient = _isPatient;
    final auth = context.watch<AuthCubit>().state;
    if (auth is! Authenticated) return const SizedBox.shrink();
    final profile = auth.profile;
    final ui = context.ui;
    final pad = context.uiPagePad;
    final phone = profile.phoneNumber;
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        UiSubpageHeader(
          title: 'Datos y contraseña',
          backLabel: 'Perfil',
          onBack: () => context.canPop() ? context.pop() : context.go('/profile'),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 24,
                children: [
                  UiSection(
                    title: 'Tus datos',
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          UiDataGrid(
                            children: [
                              UiDatum(label: 'Nombre', value: profile.fullName),
                              UiDatum(
                                label: 'Teléfono',
                                value: phone == null || phone.isEmpty ? null : phone,
                              ),
                              UiDatum(label: 'Correo', value: profile.email, wide: true),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Con este correo ingresas y te llegan los avisos. Por ahora no se '
                            'puede cambiar desde la app.',
                            style: ui.text.meta,
                          ),
                          if (isPatient) ...[
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: UiButton(
                                label: 'Tus datos como paciente',
                                variant: UiButtonVariant.secondary,
                                size: UiButtonSize.sm,
                                onPressed: () => context.push('/profile/patient/datos'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  UiSection(
                    title: 'Contraseña',
                    bare: true,
                    child: UiItemList(
                      children: [
                        UiListItem(
                          leading: const UiIconBox(icon: Icons.key_rounded),
                          title: 'Cambiar contraseña',
                          detail: 'Te pedimos la actual para confirmar que eres tú',
                          chevron: true,
                          onTap: () => showChangePasswordSheet(context),
                        ),
                      ],
                    ),
                  ),
                  UiSection(
                    title: 'Sesiones',
                    bare: true,
                    child: UiItemList(
                      children: [
                        UiListItem(
                          leading: const UiIconBox(icon: Icons.logout_rounded, tone: UiTone.error),
                          title: 'Cerrar sesión en todos tus dispositivos',
                          detail: 'Si perdiste un teléfono o usaste una computadora prestada',
                          chevron: true,
                          onTap: () => confirmSignOutEverywhere(context),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Hoja «Cambiar contraseña». Al terminar avisa con un toast.
Future<void> showChangePasswordSheet(BuildContext context, {ChangePasswordCubit? cubit}) async {
  final done = await showUiSheet<bool>(
    context: context,
    isScrollControlled: true,
    desktopPlacement: UiSheetPlacement.side,
    builder: (_) => BlocProvider(
      create: (_) => cubit ?? serviceLocator<ChangePasswordCubit>(),
      child: const ChangePasswordSheet(),
    ),
  );
  if (done == true && context.mounted) toast(context, 'Listo, cambiamos tu contraseña.');
}

class ChangePasswordSheet extends StatefulWidget {
  const ChangePasswordSheet({super.key});

  @override
  State<ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<ChangePasswordSheet> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();
  bool _hideCurrent = true;
  bool _hideNext = true;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _repeat.dispose();
    super.dispose();
  }

  String? _reason(PasswordRules r) {
    if (_current.text.isEmpty) return 'Falta la contraseña actual';
    if (!r.length) return 'Faltan caracteres';
    if (!r.upper) return 'Falta una mayúscula';
    if (!r.lower) return 'Falta una minúscula';
    if (!r.number) return 'Falta un número';
    if (_repeat.text != _next.text) return 'Repite la contraseña nueva';
    return null;
  }

  Widget _toggle(bool hidden, VoidCallback onTap) => UiButton(
    label: hidden ? 'Mostrar' : 'Ocultar',
    variant: UiButtonVariant.text,
    size: UiButtonSize.sm,
    onPressed: onTap,
  );

  @override
  Widget build(BuildContext context) {
    final wide = context.uiWide;
    return BlocConsumer<ChangePasswordCubit, ChangePasswordState>(
      listener: (context, state) {
        if (state is ChangePasswordSuccess) Navigator.of(context).pop(true);
      },
      builder: (context, state) {
        final loading = state is ChangePasswordLoading;
        final failure = state is ChangePasswordFailure ? state : null;
        final rules = PasswordRules.of(_next.text);
        final reason = _reason(rules);
        final mismatch = _repeat.text.isNotEmpty && _repeat.text != _next.text;
        return UiSheet(
          title: 'Cambiar contraseña',
          actions: [
            UiButton(
              label: 'Cancelar',
              variant: UiButtonVariant.secondary,
              expand: !wide,
              onPressed: loading ? null : () => Navigator.of(context).pop(),
            ),
            UiButton(
              label: 'Cambiar',
              expand: !wide,
              loading: loading,
              reason: reason,
              onPressed: reason != null || loading
                  ? null
                  : () => context.read<ChangePasswordCubit>().changePassword(
                      oldPassword: _current.text,
                      newPassword: _next.text,
                    ),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              UiField(
                label: 'Contraseña actual',
                controller: _current,
                obscureText: _hideCurrent,
                autofocus: true,
                autofillHints: const [AutofillHints.password],
                error: failure != null && failure.wrongCurrent
                    ? 'No es tu contraseña actual'
                    : null,
                onChanged: (_) => setState(() {}),
                suffix: _toggle(_hideCurrent, () => setState(() => _hideCurrent = !_hideCurrent)),
              ),
              const SizedBox(height: 16),
              UiField(
                label: 'Contraseña nueva',
                controller: _next,
                obscureText: _hideNext,
                autofillHints: const [AutofillHints.newPassword],
                error: failure != null && !failure.wrongCurrent ? failure.message : null,
                onChanged: (_) => setState(() {}),
                suffix: _toggle(_hideNext, () => setState(() => _hideNext = !_hideNext)),
              ),
              PasswordRulesView(password: _next.text),
              const SizedBox(height: 16),
              UiField(
                label: 'Repite la contraseña nueva',
                controller: _repeat,
                obscureText: _hideNext,
                autofillHints: const [AutofillHints.newPassword],
                error: mismatch ? 'No coincide con la nueva' : null,
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        );
      },
    );
  }
}

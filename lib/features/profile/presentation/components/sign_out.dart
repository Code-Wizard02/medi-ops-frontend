import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';

/// «¿Cerrar sesión?» con la casilla «También en mis otros dispositivos». La usan el Perfil
/// y el menú de la cuenta.
Future<void> confirmSignOut(BuildContext context) async {
  final auth = context.read<AuthCubit>();
  final everywhere = await showUiDialog<bool>(
    context: context,
    builder: (dctx) => const _SignOutDialog(),
  );
  if (everywhere != null) auth.signOut(allDevices: everywhere);
}

/// Cerrar la sesión en todos los dispositivos, desde «Datos y contraseña».
Future<void> confirmSignOutEverywhere(BuildContext context) async {
  final auth = context.read<AuthCubit>();
  final ok = await showUiConfirm(
    context,
    title: '¿Cerrar sesión en todos tus dispositivos?',
    body:
        'Se cierra aquí y en cualquier teléfono o computadora donde hayas entrado. Para volver '
        'a entrar te pediremos tu correo y tu contraseña.',
    confirmLabel: 'Cerrar en todos',
    cancelLabel: 'Seguir aquí',
    danger: true,
    icon: Icons.logout_rounded,
  );
  if (ok) auth.signOut(allDevices: true);
}

class _SignOutDialog extends StatefulWidget {
  const _SignOutDialog();

  @override
  State<_SignOutDialog> createState() => _SignOutDialogState();
}

class _SignOutDialogState extends State<_SignOutDialog> {
  bool _everywhere = false;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return UiConfirmDialog(
      title: '¿Cerrar sesión?',
      body: 'Para volver a entrar te pediremos tu correo y tu contraseña.',
      icon: Icons.logout_rounded,
      danger: true,
      confirmLabel: 'Cerrar sesión',
      keepLabel: 'Seguir aquí',
      onConfirm: () => Navigator.of(context).pop(_everywhere),
      onKeep: () => Navigator.of(context).pop(),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiCheckRow(
            value: _everywhere,
            onChanged: (v) => setState(() => _everywhere = v),
            label: 'También en mis otros dispositivos',
          ),
          Padding(
            padding: const EdgeInsets.only(left: 34, top: 2),
            child: Text(
              'Si perdiste un teléfono o usaste una computadora prestada.',
              style: ui.text.meta,
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../auth/presentation/widgets/sign_in_layout.dart';
import '../../domain/entities/invitation.dart';
import '../../domain/repositories/invitation_repository.dart';
import '../components/invitation_widgets.dart';

/// El enlace del correo de invitación (`/invitaciones/<código>`).
///
/// - Sin sesión: la invitación y «Ingresa con `<correo>` para aceptarla», con Ingresar y
///   Crear cuenta; al volver se regresa aquí.
/// - Con sesión del mismo correo: «Unirme a `<clínica>».`
/// - Con sesión de otro correo: lo dice y ofrece cambiar de cuenta.
class InvitationResolutionPage extends StatefulWidget {
  const InvitationResolutionPage({super.key, required this.token, this.now});

  final String token;
  final DateTime? now;

  @override
  State<InvitationResolutionPage> createState() => _InvitationResolutionPageState();
}

class _InvitationResolutionPageState extends State<InvitationResolutionPage> {
  final _repo = serviceLocator<InvitationRepository>();

  Invitation? _invitation;
  bool _failed = false;
  bool _joining = false;

  String get _returnTo => Uri.encodeComponent('/invitaciones/${widget.token}');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await _repo.getInvitationDetails(widget.token);
    if (!mounted) return;
    setState(() {
      switch (result) {
        case Success(value: final inv):
          _invitation = inv;
        case FailureResult():
          _failed = true;
      }
    });
  }

  Future<void> _join(Invitation inv) async {
    setState(() => _joining = true);
    final result = await _repo.acceptInvitation(widget.token);
    if (!mounted) return;
    switch (result) {
      case Success():
        showUiToast(
          context,
          'Te uniste a ${invitationOrganization(inv)}',
          subtitle: 'Como ${invitationRole(inv)}',
          icon: Icons.check_circle_outline_rounded,
          tone: UiTone.success,
        );
        await context.read<AuthCubit>().refreshProfile();
        if (mounted) context.go('/home');
      case FailureResult(failure: final failure):
        setState(() => _joining = false);
        showUiToast(
          context,
          'No pudimos unirte',
          subtitle: failure.message,
          icon: Icons.error_outline_rounded,
          tone: UiTone.error,
        );
    }
  }

  Future<void> _switchAccount() async {
    await context.read<AuthCubit>().signOut();
    if (mounted) context.go('/?returnTo=$_returnTo');
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthCubit>().state;
    return SignInLayout(child: _body(auth));
  }

  Widget _body(AuthState auth) {
    final inv = _invitation;
    if (_failed) {
      return InvitationProblem(
        action: UiButton(
          label: auth is Authenticated ? 'Ir al inicio' : 'Ir a ingresar',
          variant: UiButtonVariant.secondary,
          expand: true,
          onPressed: () => context.go(auth is Authenticated ? '/home' : '/'),
        ),
      );
    }
    if (inv == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (auth is! Authenticated) {
      return InvitationOffer(
        invitation: inv,
        now: widget.now,
        notice: UiNotice(
          tone: UiTone.info,
          icon: Icons.login_rounded,
          body: 'Ingresa con ${inv.email} para aceptarla.',
        ),
        actions: [
          UiButton(
            label: 'Ingresar',
            icon: Icons.login_rounded,
            expand: true,
            onPressed: () => context.go('/?returnTo=$_returnTo'),
          ),
          UiButton(
            label: 'Crear cuenta',
            icon: Icons.person_add_alt_rounded,
            variant: UiButtonVariant.secondary,
            expand: true,
            onPressed: () => context.go('/?registro=1&returnTo=$_returnTo'),
          ),
        ],
      );
    }

    final signedAs = auth.session.user.email;
    if (signedAs.toLowerCase() != inv.email.toLowerCase()) {
      return InvitationOffer(
        invitation: inv,
        now: widget.now,
        notice: UiNotice(
          tone: UiTone.warning,
          icon: Icons.switch_account_rounded,
          title: 'Esta invitación es para otro correo',
          body: 'Ingresaste con $signedAs. Para aceptarla, ingresa con ${inv.email}.',
        ),
        actions: [
          UiButton(
            label: 'Usar otra cuenta',
            icon: Icons.switch_account_rounded,
            expand: true,
            onPressed: _switchAccount,
          ),
          UiButton(
            label: 'Ir al inicio',
            variant: UiButtonVariant.text,
            expand: true,
            onPressed: () => context.go('/home'),
          ),
        ],
      );
    }

    return InvitationOffer(
      invitation: inv,
      now: widget.now,
      actions: [
        UiButton(
          label: 'Unirme a ${invitationOrganization(inv)}',
          icon: Icons.verified_user_outlined,
          expand: true,
          loading: _joining,
          onPressed: _joining ? null : () => _join(inv),
        ),
      ],
    );
  }
}

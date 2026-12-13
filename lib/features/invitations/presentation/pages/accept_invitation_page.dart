import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/widgets/sign_in_layout.dart';
import '../../../onboarding/presentation/cubits/onboarding_cubit.dart';
import '../../../onboarding/presentation/cubits/onboarding_state.dart';
import '../../domain/entities/invitation.dart';
import '../../domain/repositories/invitation_repository.dart';
import '../components/invitation_widgets.dart';

/// Unirse a la clínica durante el alta (personal invitado).
///
/// - Con el código del enlace ([initialToken]): «Te invitaron a `<clínica>»` y «Unirme».
/// - Sin él: las invitaciones pendientes del correo y un campo para pegar el enlace o el
///   código; al verificarlo se muestra la misma invitación.
class AcceptInvitationPage extends StatelessWidget {
  const AcceptInvitationPage({super.key, this.initialToken, this.now});

  final String? initialToken;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => serviceLocator<OnboardingCubit>(),
      child: _AcceptInvitationView(initialToken: initialToken, now: now),
    );
  }
}

class _AcceptInvitationView extends StatefulWidget {
  const _AcceptInvitationView({this.initialToken, this.now});

  final String? initialToken;
  final DateTime? now;

  @override
  State<_AcceptInvitationView> createState() => _AcceptInvitationViewState();
}

class _AcceptInvitationViewState extends State<_AcceptInvitationView> {
  final _repo = serviceLocator<InvitationRepository>();
  final _paste = TextEditingController();

  List<Invitation>? _list;
  bool _listFailed = false;

  /// Invitación abierta (por el enlace o por el código pegado) y su código.
  Invitation? _offer;
  String? _token;
  bool _verified = false;
  bool _offerFailed = false;

  bool _opening = false;
  bool _checking = false;
  bool _joining = false;
  String? _pasteError;

  @override
  void initState() {
    super.initState();
    final token = widget.initialToken?.trim();
    if (token != null && token.isNotEmpty) {
      _openLink(token);
    } else {
      _loadList();
    }
  }

  @override
  void dispose() {
    _paste.dispose();
    super.dispose();
  }

  Future<void> _loadList() async {
    setState(() {
      _list = null;
      _listFailed = false;
    });
    final result = await _repo.getMyInvitations();
    if (!mounted) return;
    setState(() {
      switch (result) {
        case Success(value: final list):
          _list = list;
        case FailureResult():
          _listFailed = true;
      }
    });
  }

  Future<void> _openLink(String token) async {
    setState(() => _opening = true);
    final result = await _repo.getInvitationDetails(token);
    if (!mounted) return;
    setState(() {
      _opening = false;
      switch (result) {
        case Success(value: final inv):
          _offer = inv;
          _token = token;
        case FailureResult():
          _offerFailed = true;
      }
    });
  }

  Future<void> _verify() async {
    final token = invitationTokenFrom(_paste.text);
    if (token == null) return;
    setState(() {
      _checking = true;
      _pasteError = null;
    });
    final result = await _repo.getInvitationDetails(token);
    if (!mounted) return;
    setState(() {
      _checking = false;
      switch (result) {
        case Success(value: final inv):
          _offer = inv;
          _token = token;
          _verified = true;
        case FailureResult():
          _pasteError =
              'No encontramos una invitación vigente con ese código. Revisa que esté completo.';
      }
    });
  }

  Future<void> _join() async {
    final token = _token;
    final offer = _offer;
    if (token == null || offer == null) return;
    setState(() => _joining = true);
    final result = await _repo.acceptInvitation(token);
    if (!mounted) return;
    switch (result) {
      case Success():
        showUiToast(
          context,
          'Te uniste a ${invitationOrganization(offer)}',
          subtitle: 'Como ${invitationRole(offer)}',
          icon: Icons.check_circle_outline_rounded,
          tone: UiTone.success,
        );
        await context.read<OnboardingCubit>().advanceStep(
          expectedStep: 'ROUTE_SELECTED',
          nextStep: 'COMPLETED',
        );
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

  /// La flecha: de la invitación verificada a la lista; si no, a elegir perfil.
  void _back() {
    if ((_offer != null || _offerFailed) && widget.initialToken == null) {
      setState(() {
        _offer = null;
        _token = null;
        _verified = false;
        _offerFailed = false;
      });
      return;
    }
    context.go('/onboarding/route-selection');
  }

  void _showList() {
    setState(() {
      _offer = null;
      _token = null;
      _offerFailed = false;
    });
    if (_list == null) _loadList();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<OnboardingCubit, OnboardingState>(
      listener: (context, state) {
        if (state is OnboardingFailureState) {
          setState(() => _joining = false);
          showUiToast(
            context,
            'Ya eres parte del equipo, pero no pudimos terminar tu alta',
            subtitle: state.message,
            icon: Icons.error_outline_rounded,
            tone: UiTone.error,
          );
        } else if (state is OnboardingLoaded && state.status.currentStep == 'COMPLETED') {
          context.read<AuthCubit>().initialize();
        }
      },
      child: SignInLayout(
        onBack: _joining ? null : _back,
        backLabel: _offer != null && widget.initialToken == null
            ? 'Volver a tus invitaciones'
            : 'Volver a elegir perfil',
        child: _body(),
      ),
    );
  }

  Widget _body() {
    if (_opening) return const _Loading();
    final offer = _offer;
    if (offer != null) {
      return InvitationOffer(
        invitation: offer,
        verified: _verified,
        now: widget.now,
        actions: [
          UiButton(
            label: 'Unirme a ${invitationOrganization(offer)}',
            icon: Icons.verified_user_outlined,
            expand: true,
            loading: _joining,
            onPressed: _joining ? null : _join,
          ),
        ],
      );
    }
    if (_offerFailed) {
      return InvitationProblem(
        action: UiButton(
          label: 'Ver mis invitaciones',
          icon: Icons.mail_outline_rounded,
          variant: UiButtonVariant.secondary,
          expand: true,
          onPressed: _showList,
        ),
      );
    }
    return _Pending(
      list: _list,
      failed: _listFailed,
      onRetry: _loadList,
      paste: _paste,
      pasteError: _pasteError,
      checking: _checking,
      onVerify: _verify,
      onChanged: () => setState(() => _pasteError = null),
      now: widget.now,
    );
  }
}

/// «Tus invitaciones»: las pendientes del correo y el campo para pegar el enlace.
class _Pending extends StatelessWidget {
  const _Pending({
    required this.list,
    required this.failed,
    required this.onRetry,
    required this.paste,
    required this.pasteError,
    required this.checking,
    required this.onVerify,
    required this.onChanged,
    this.now,
  });

  final List<Invitation>? list;
  final bool failed;
  final VoidCallback onRetry;
  final TextEditingController paste;
  final String? pasteError;
  final bool checking;
  final VoidCallback onVerify;
  final VoidCallback onChanged;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final items = list;
    final email = items == null || items.isEmpty ? null : items.first.email;
    final empty = items != null && items.isEmpty;

    final Widget content;
    if (failed) {
      content = UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar tus invitaciones',
        body: 'Revisa tu conexión e inténtalo de nuevo.',
        action: UiButton(
          label: 'Reintentar',
          size: UiButtonSize.sm,
          variant: UiButtonVariant.secondary,
          onPressed: onRetry,
        ),
      );
    } else if (items == null) {
      content = const _Loading(compact: true);
    } else if (empty) {
      content = const UiNotice(
        tone: UiTone.neutral,
        icon: Icons.mail_outline_rounded,
        body:
            'Pide a la clínica que te invite con este correo. La invitación llega con un '
            'enlace para unirte.',
      );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiItemList(
            children: [
              for (final inv in items)
                UiListItem(
                  leading: const UiIconBox(icon: Icons.apartment_rounded),
                  title: invitationOrganization(inv),
                  detail: invitationRole(inv),
                  meta: 'Vale hasta el ${invitationValidUntil(inv.expiresAt, now: now)}',
                  trailing: const UiStatusChip('Pendiente', tone: UiTone.warning, dot: true),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text('Para unirte, abre el enlace del correo de invitación.', style: ui.text.meta),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SignInHeading(
          icon: const UiIconBox(icon: Icons.mail_outline_rounded, size: 56),
          title: empty ? 'Aún no tienes invitaciones' : 'Tus invitaciones',
          help: email == null
              ? const Text('Las que enviaron a tu correo.')
              : Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Las que enviaron a '),
                      TextSpan(
                        text: email,
                        style: TextStyle(color: ui.colors.text, fontWeight: FontWeight.w600),
                      ),
                      const TextSpan(text: '.'),
                    ],
                  ),
                ),
        ),
        content,
        const SizedBox(height: 24),
        ListenableBuilder(
          listenable: paste,
          builder: (context, _) {
            final hasCode = invitationTokenFrom(paste.text) != null;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                UiField(
                  label: '¿No encuentras el correo?',
                  controller: paste,
                  lines: 2,
                  prefixIcon: Icons.link_rounded,
                  hint: 'Pega aquí el enlace o el código de la invitación',
                  help: 'El enlace completo también sirve.',
                  error: pasteError,
                  onChanged: (_) => onChanged(),
                ),
                const SizedBox(height: 12),
                UiButton(
                  label: 'Verificar',
                  variant: UiButtonVariant.secondary,
                  expand: true,
                  loading: checking,
                  reason: hasCode ? null : 'Pega el enlace o el código',
                  onPressed: hasCode && !checking ? onVerify : null,
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 16 : 48),
      child: const Center(child: CircularProgressIndicator()),
    );
  }
}

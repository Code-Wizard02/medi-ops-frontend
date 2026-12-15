import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/widgets/sign_in_layout.dart';
import '../../domain/prescription_models.dart';
import '../../infrastructure/prescriptions_repository.dart';

/// Verificación pública de una receta por su código, sin sesión (HU-039, §9.15), con la
/// propuesta de la etapa 26.
///
/// Con la marca arriba (teléfono) o el panel que explica qué se verifica (ventana ancha). El
/// resultado manda: una banda «Receta vigente» / «Receta cancelada» con lo que significa, el
/// código grande para cotejarlo con el papel y los datos en pares; dice que no se muestran el
/// paciente ni los medicamentos. El código se escribe sólo si no vino en el enlace o se quiere
/// verificar otro.
class VerifyPrescriptionPage extends StatefulWidget {
  const VerifyPrescriptionPage({super.key, this.code});

  final String? code;

  @override
  State<VerifyPrescriptionPage> createState() => _VerifyPrescriptionPageState();
}

enum _Problem { notFound, offline, other }

/// Letras y números del código, sin guiones ni espacios.
String _bare(String code) => code.replaceAll(RegExp('[^A-Za-z0-9]'), '');

class _VerifyPrescriptionPageState extends State<VerifyPrescriptionPage> {
  final _repo = serviceLocator<PrescriptionsRepository>();
  late final _controller = TextEditingController(text: widget.code ?? '');
  bool _loading = false;
  PublicVerification? _result;
  _Problem? _problem;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onEdit);
    if ((widget.code ?? '').trim().isNotEmpty) _verify();
  }

  String _lastText = '';

  void _onEdit() {
    // Al corregir el código se quita «no existe»; el aviso de conexión sigue hasta reintentar.
    if (_controller.text == _lastText) return;
    _lastText = _controller.text;
    if (_problem == _Problem.notFound) setState(() => _problem = null);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _controller.text.trim();
    if (code.isEmpty) return;
    setState(() {
      _loading = true;
      _problem = null;
      _result = null;
    });
    final result = await _repo.verify(code);
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case Success(value: final v):
          _result = v;
        case FailureResult(failure: final f):
          final code = f is PrescriptionFailure ? f.code : null;
          _problem = switch (code) {
            'RECETA_NO_ENCONTRADA' || 'NOT_FOUND' => _Problem.notFound,
            PrescriptionFailure.offline => _Problem.offline,
            _ => _Problem.other,
          };
      }
    });
  }

  void _verifyAnother() {
    _controller.clear();
    setState(() {
      _result = null;
      _problem = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final result = _result;
    final Widget body;
    if (result != null) {
      body = _ResultView(result: result, onAnother: _verifyAnother);
    } else if (_loading &&
        _problem == null &&
        _bare(_controller.text) == _bare(widget.code ?? '')) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Title(help: l10n.rxVerifyResultHelp),
          const SizedBox(height: 24),
          Center(
            child: SizedBox(
              width: 32,
              height: 32,
              child: CircularProgressIndicator(strokeWidth: 3.5, color: context.ui.colors.primary),
            ),
          ),
        ],
      );
    } else {
      body = _CodeForm(
        controller: _controller,
        problem: _problem,
        loading: _loading,
        onVerify: _verify,
      );
    }
    return _PublicFrame(child: body);
  }
}

class _Title extends StatelessWidget {
  const _Title({required this.help});

  final String help;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.rxVerifyTitle, style: ui.text.screen.copyWith(fontSize: 26)),
          const SizedBox(height: 6),
          Text(help, style: ui.text.body.copyWith(color: ui.colors.textSecondary)),
        ],
      ),
    );
  }
}

class _CodeForm extends StatelessWidget {
  const _CodeForm({
    required this.controller,
    required this.problem,
    required this.loading,
    required this.onVerify,
  });

  final TextEditingController controller;
  final _Problem? problem;
  final bool loading;
  final VoidCallback onVerify;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final complete = _bare(controller.text).length >= 12;
    final failed = problem == _Problem.offline || problem == _Problem.other;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Title(help: l10n.rxVerifyHelp),
        if (failed) ...[
          UiNotice(
            tone: UiTone.error,
            icon: problem == _Problem.offline
                ? Icons.wifi_off_rounded
                : Icons.warning_amber_rounded,
            title: problem == _Problem.offline ? l10n.offlineTitle : l10n.rxErrorTitle,
            body: problem == _Problem.offline ? l10n.rxOfflineBody : l10n.serverErrorBody,
          ),
          const SizedBox(height: 18),
        ],
        UiField(
          label: l10n.rxCodeLabel,
          controller: controller,
          hint: l10n.rxCodeHint,
          prefixIcon: Icons.qr_code_2_rounded,
          autofocus: controller.text.isEmpty,
          textInputAction: TextInputAction.search,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9 -]')),
            LengthLimitingTextInputFormatter(16),
            TextInputFormatter.withFunction(
              (_, value) => value.copyWith(text: value.text.toUpperCase()),
            ),
          ],
          help: problem == _Problem.notFound ? null : l10n.rxCodeHelp,
          error: problem == _Problem.notFound ? l10n.rxNotFound : null,
          onSubmitted: (_) => complete && !loading ? onVerify() : null,
        ),
        const SizedBox(height: 18),
        UiButton(
          label: failed ? l10n.rxTryAgain : l10n.rxVerifyButton,
          icon: failed ? Icons.refresh_rounded : null,
          expand: true,
          loading: loading,
          onPressed: complete ? onVerify : null,
          reason: l10n.rxCodeMissing,
        ),
        if (problem == _Problem.notFound) ...[
          const SizedBox(height: 20),
          UiNotice(tone: UiTone.neutral, icon: Icons.search_off_rounded, body: l10n.rxNotFoundHint),
        ],
      ],
    );
  }
}

class _ResultView extends StatelessWidget {
  const _ResultView({required this.result, required this.onAnother});

  final PublicVerification result;
  final VoidCallback onAnother;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ui = context.ui;
    final c = ui.colors;
    final cancelled = result.isCancelled;
    final tone = cancelled ? UiTone.error : UiTone.success;
    final fg = tone.foreground(c);
    final issued = result.issuedAt == null
        ? null
        : DateFormat(
            "d MMM y '·' HH:mm",
            Localizations.localeOf(context).toLanguageTag(),
          ).format(result.issuedAt!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Title(help: l10n.rxVerifyResultHelp),
        UiCard(
          padding: EdgeInsets.zero,
          clip: true,
          borderColor: tone.border(c),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Banda de estado: lo primero que se lee.
              Semantics(
                header: true,
                child: Container(
                  color: tone.container(c),
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          cancelled ? Icons.cancel_outlined : Icons.verified_outlined,
                          size: 28,
                          color: fg,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cancelled ? l10n.rxCancelled : l10n.rxValid,
                              style: ui.text.section.copyWith(fontSize: 19, color: fg),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              cancelled ? l10n.rxCancelledBody : l10n.rxValidBody,
                              style: ui.typography.strong(
                                13.5,
                                weight: FontWeight.w600,
                                color: uiBodyText(c),
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.rxCode, style: ui.text.meta),
                    const SizedBox(height: 4),
                    SelectableText(
                      result.code,
                      style: ui.text.figure.copyWith(
                        fontSize: 24,
                        letterSpacing: 1.5,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        decoration: cancelled ? TextDecoration.lineThrough : null,
                        decorationThickness: 2,
                      ),
                    ),
                    const SizedBox(height: 14),
                    UiDataGrid(
                      children: [
                        UiDatum(label: l10n.rxIssued, value: issued, emptyLabel: '—'),
                        UiDatum(
                          label: l10n.rxClinic,
                          value: result.organizationName,
                          emptyLabel: '—',
                        ),
                        UiDatum(label: l10n.rxDoctor, value: result.doctorName, emptyLabel: '—'),
                        UiDatum(
                          label: l10n.rxLicense,
                          value: result.doctorLicense,
                          emptyLabel: '—',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                      decoration: BoxDecoration(
                        color: c.surfaceAlt,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.visibility_off_outlined,
                              size: 17,
                              color: c.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              l10n.rxPrivacy,
                              style: ui.text.support.copyWith(height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (result.legend.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(result.legend, style: ui.text.meta.copyWith(height: 1.45)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        UiButton(
          label: l10n.rxVerifyOther,
          icon: Icons.qr_code_scanner_rounded,
          variant: UiButtonVariant.secondary,
          expand: true,
          onPressed: onAnother,
        ),
      ],
    );
  }
}

/// Marco de la página pública: la marca arriba (teléfono) o el panel a la izquierda
/// (ventana ancha), como Ingresar; tema e idioma al pie.
class _PublicFrame extends StatelessWidget {
  const _PublicFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final l10n = AppLocalizations.of(context)!;
    final signIn = _SignInLink(label: l10n.rxGoToApp, onTap: () => context.go('/'));
    return Scaffold(
      backgroundColor: ui.colors.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth >= kUiWideBreakpoint) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 52,
                      child: SignInBrandPanel(
                        headline: l10n.rxPanelHeadline,
                        points: [
                          (Icons.qr_code_2_rounded, l10n.rxPanelScanTitle, l10n.rxPanelScanText),
                          (
                            Icons.verified_outlined,
                            l10n.rxPanelStatusTitle,
                            l10n.rxPanelStatusText,
                          ),
                          (
                            Icons.shield_outlined,
                            l10n.rxPanelPrivacyTitle,
                            l10n.rxPanelPrivacyText,
                          ),
                        ],
                        disclaimer: l10n.rxPanelDisclaimer,
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      flex: 48,
                      child: Column(
                        children: [
                          Align(
                            alignment: Alignment.topRight,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(0, 12, 12, 0),
                              child: signIn,
                            ),
                          ),
                          Expanded(
                            child: Center(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 440),
                                  child: child,
                                ),
                              ),
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.only(bottom: 4),
                            child: SignInPreferences(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 14, 8, 6),
                          child: Row(
                            children: [
                              const UiBrandMark(size: 32),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'MediOps',
                                  style: ui.text.section.copyWith(color: ui.colors.primary),
                                ),
                              ),
                              signIn,
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 520),
                              child: child,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 8, 20, 16),
                      child: SignInPreferences(),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SignInLink extends StatelessWidget {
  const _SignInLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return UiPressable(
      onTap: onTap,
      semanticLabel: label,
      focusRadius: ui.shape.pillRadius,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: ui.typography.strong(13.5, weight: FontWeight.w700, color: c.primary),
            ),
            const SizedBox(width: 6),
            Icon(Icons.arrow_forward_rounded, size: 16, color: c.primary),
          ],
        ),
      ),
    );
  }
}

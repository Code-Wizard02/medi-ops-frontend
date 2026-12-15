import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../domain/entities/mfa_models.dart';
import '../../infrastructure/repositories/mfa_repository.dart';
import '../widgets/code_boxes.dart';

/// Verificación en dos pasos (HU-002d, AP-12): si está activada, qué piden tus clínicas,
/// y activarla en dos pasos (agregar MediOps a la app de autenticación y escribir su
/// código) o desactivarla con un código.
///
/// También es el destino cuando una clínica responde `403 MFA_REQUERIDO` sin cerrar la
/// sesión (`?required=1`).
class MfaSecurityPage extends StatefulWidget {
  const MfaSecurityPage({super.key, this.requiredByPolicy = false, this.repository});

  final bool requiredByPolicy;

  /// Para pruebas; por omisión, el del localizador.
  final MfaRepository? repository;

  @override
  State<MfaSecurityPage> createState() => _MfaSecurityPageState();
}

class _MfaSecurityPageState extends State<MfaSecurityPage> {
  late final MfaRepository _repo = widget.repository ?? serviceLocator<MfaRepository>();
  final _code = TextEditingController();
  final _deviceName = TextEditingController();

  MfaStatus? _status;
  String? _error;
  bool _loading = true;
  bool _busy = false;

  /// Mientras se activa: la clave que dio el servidor y el paso (1 o 2).
  TotpAssociation? _association;
  int _step = 1;
  String? _codeError;

  @override
  void initState() {
    super.initState();
    _code.addListener(_onCode);
    _loadStatus();
  }

  @override
  void dispose() {
    _code.dispose();
    _deviceName.dispose();
    super.dispose();
  }

  void _onCode() {
    if (_codeError != null) setState(() => _codeError = null);
    setState(() {});
  }

  void _toast(String message, {bool error = false}) {
    showUiToast(
      context,
      message,
      icon: error ? Icons.error_outline_rounded : Icons.check_rounded,
      accent: error ? context.ui.colors.danger : null,
    );
  }

  Future<void> _loadStatus() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await _repo.getStatus();
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case Success(value: final status):
          _status = status;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  Future<void> _startSetup() async {
    setState(() => _busy = true);
    final result = await _repo.associateTotp();
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Success(value: final assoc):
        _code.clear();
        setState(() {
          _association = assoc;
          _step = 1;
        });
      case FailureResult(failure: final f):
        _toast(f.message, error: true);
    }
  }

  void _leaveSetup() => setState(() {
    _association = null;
    _step = 1;
    _code.clear();
    _codeError = null;
  });

  Future<void> _verifyAndEnable() async {
    final code = _code.text.trim();
    if (!isValidTotpCode(code)) return;
    setState(() => _busy = true);
    final result = await _repo.verifyTotp(code: code, deviceName: _deviceName.text);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Success():
        _deviceName.clear();
        _leaveSetup();
        _toast('Listo: la próxima vez que ingreses te pediremos el código.');
        await _loadStatus();
      case FailureResult():
        _code.clear();
        setState(
          () => _codeError = 'Ese código no es válido. Escribe el que muestra la app ahora.',
        );
    }
  }

  Future<void> _confirmDisable() async {
    final status = _status;
    if (status == null) return;
    final code = await showUiSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _DisableSheet(status: status),
    );
    if (code == null || !mounted) return;
    setState(() => _busy = true);
    final result = await _repo.disableTotp(code: code);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Success():
        _toast('Desactivamos la verificación en dos pasos.');
        await _loadStatus();
      case FailureResult(failure: final f):
        _toast(f.message, error: true);
    }
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) _toast('Clave copiada.');
  }

  Future<void> _openApp(String uriString) async {
    final uri = Uri.tryParse(uriString);
    final launched = uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      _toast('No se abrió ninguna app. Copia la clave y pégala en la app.', error: true);
    }
  }

  void _back() => context.canPop() ? context.pop() : context.go('/profile');

  @override
  Widget build(BuildContext context) {
    final association = _association;
    if (association != null) return _setup(association);
    final pad = context.uiPagePad;
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        UiSubpageHeader(
          title: 'Verificación en dos pasos',
          subtitle: 'Además de tu contraseña, un código de tu teléfono al ingresar.',
          backLabel: 'Perfil',
          onBack: _back,
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: _statusBody(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _statusBody() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final status = _status;
    if (status == null) {
      return UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos ver si está activada',
        body: _error,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.sm,
          onPressed: _loadStatus,
        ),
      );
    }
    final ui = context.ui;
    final on = status.mfaEnabled;
    final orgs = status.requiredByOrganizations;
    final requiring = orgs.isEmpty ? null : orgs.first.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 20,
      children: [
        if (widget.requiredByPolicy && !on)
          UiNotice(
            tone: UiTone.warning,
            icon: Icons.warning_amber_rounded,
            title: requiring == null ? 'Tu clínica la exige' : '$requiring la exige',
            body: 'Actívala para seguir usando sus módulos. Tu sesión sigue abierta.',
          ),
        UiCard(
          padding: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UiIconBox(
                  icon: on ? Icons.verified_user_rounded : Icons.shield_outlined,
                  tone: on ? UiTone.success : UiTone.neutral,
                  size: 44,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(on ? 'Activada' : 'Desactivada', style: ui.text.section),
                      const SizedBox(height: 4),
                      Text(
                        on
                            ? 'Al ingresar te pedimos la contraseña y el código de 6 dígitos de '
                                  'tu app de autenticación.'
                            : 'Hoy sólo te pedimos la contraseña. Con la verificación en dos '
                                  'pasos, nadie entra a tu cuenta aunque la sepa.',
                        style: ui.text.support,
                      ),
                      const SizedBox(height: 14),
                      UiButton(
                        label: on ? 'Desactivar' : 'Activar',
                        variant: on ? UiButtonVariant.secondary : UiButtonVariant.primary,
                        loading: _busy,
                        onPressed: _busy ? null : (on ? _confirmDisable : _startSetup),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        UiSection(
          title: 'Lo que piden tus clínicas',
          bare: orgs.isNotEmpty,
          child: orgs.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Ninguna de tus clínicas la exige. Te la recomendamos de todos modos: '
                    'protege tus datos y los de tus pacientes.',
                    style: ui.text.support,
                  ),
                )
              : UiItemList(
                  children: [
                    for (final o in orgs)
                      UiListItem(
                        leading: UiAvatar(name: o.name, size: 36),
                        title: o.name,
                        detail: o.mfaPolicy == MfaPolicyValues.requiredAll
                            ? 'La exige a todas las personas'
                            : 'La exige a su personal',
                        trailing: on
                            ? const UiStatusChip('Cumples', tone: UiTone.success)
                            : const UiStatusChip('Falta', tone: UiTone.warning),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _setup(TotpAssociation association) {
    final ui = context.ui;
    final c = ui.colors;
    final pad = context.uiPagePad;
    final wide = context.uiWide;
    final digits = _code.text.trim().length;

    final key = Row(
      children: [
        Expanded(
          child: SelectableText(
            association.formattedSecret,
            style: ui.text.item.copyWith(fontFamily: 'monospace', letterSpacing: 1),
          ),
        ),
        UiButton(
          label: 'Copiar',
          icon: Icons.copy_rounded,
          variant: UiButtonVariant.text,
          size: UiButtonSize.sm,
          onPressed: () => _copy(association.secretCode),
        ),
      ],
    );

    final List<Widget> step = _step == 1
        ? [
            Text('Agrega MediOps a tu app de autenticación', style: ui.text.section),
            const SizedBox(height: 6),
            Text(
              'Sirve cualquiera: Google Authenticator, Microsoft Authenticator, 1Password…',
              style: ui.text.support,
            ),
            const SizedBox(height: 18),
            if (wide) ...[
              UiCard(
                padding: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: c.border),
                        ),
                        child: QrImageView(
                          data: association.otpauthUri,
                          size: 168,
                          padding: EdgeInsets.zero,
                          backgroundColor: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Abre la app en tu teléfono, toca «Agregar» y escanea este '
                              'código.',
                              style: ui.text.body,
                            ),
                            const SizedBox(height: 14),
                            Text('¿No puedes escanearlo? Escribe esta clave:', style: ui.text.meta),
                            const SizedBox(height: 4),
                            key,
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ] else ...[
              UiButton(
                label: 'Abrir mi app de autenticación',
                icon: Icons.open_in_new_rounded,
                expand: true,
                onPressed: () => _openApp(association.otpauthUri),
              ),
              const SizedBox(height: 18),
              Text('¿No se abre? Copia esta clave y pégala en la app:', style: ui.text.meta),
              const SizedBox(height: 6),
              UiCard(
                padding: EdgeInsets.zero,
                child: Padding(padding: const EdgeInsets.fromLTRB(14, 6, 6, 6), child: key),
              ),
            ],
          ]
        : [
            Text('Escribe el código que muestra la app', style: ui.text.section),
            const SizedBox(height: 6),
            Text(
              'Son 6 dígitos y cambian cada 30 segundos. Escribe el que ves ahora.',
              style: ui.text.support,
            ),
            const SizedBox(height: 18),
            CodeBoxes(
              controller: _code,
              autofocus: true,
              error: _codeError != null,
              onCompleted: (_) => _verifyAndEnable(),
            ),
            if (_codeError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_codeError!, style: ui.text.meta.copyWith(color: c.danger)),
              ),
            const SizedBox(height: 20),
            UiField(
              label: 'Nombre de este dispositivo (opcional)',
              controller: _deviceName,
              hint: 'Mi teléfono',
            ),
          ];

    final actions = _step == 1
        ? [
            UiButton(
              label: 'Ya la agregué',
              expand: !wide,
              onPressed: () => setState(() => _step = 2),
            ),
          ]
        : [
            UiButton(
              label: 'Atrás',
              variant: UiButtonVariant.secondary,
              expand: !wide,
              onPressed: _busy ? null : () => setState(() => _step = 1),
            ),
            UiButton(
              label: 'Activar',
              expand: !wide,
              loading: _busy,
              reason: digits < 6
                  ? (6 - digits == 1 ? 'Falta 1 dígito' : 'Faltan ${6 - digits} dígitos')
                  : null,
              onPressed: digits == 6 && !_busy ? _verifyAndEnable : null,
            ),
          ];

    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        UiSubpageHeader(
          title: 'Activar verificación en dos pasos',
          backLabel: 'Verificación en dos pasos',
          onBack: _busy ? () {} : _leaveSetup,
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Paso $_step de 2', style: ui.text.meta),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: _step / 2,
                      minHeight: 4,
                      color: c.primary,
                      backgroundColor: c.border,
                    ),
                  ),
                  const SizedBox(height: 22),
                  ...step,
                  const SizedBox(height: 24),
                  if (wide)
                    Row(mainAxisAlignment: MainAxisAlignment.end, spacing: 10, children: actions)
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 10,
                      children: actions.reversed.toList(),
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

class _DisableSheet extends StatefulWidget {
  const _DisableSheet({required this.status});

  final MfaStatus status;

  @override
  State<_DisableSheet> createState() => _DisableSheetState();
}

class _DisableSheetState extends State<_DisableSheet> {
  final _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    _code.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    final ok = isValidTotpCode(_code.text.trim());
    final orgs = widget.status.requiredByOrganizations;
    return UiSheet(
      title: '¿Desactivar la verificación en dos pasos?',
      actions: [
        UiButton(
          label: 'Mantenerla',
          variant: UiButtonVariant.secondary,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Desactivar',
          variant: UiButtonVariant.danger,
          expand: !wide,
          reason: ok ? null : 'Escribe el código',
          onPressed: ok ? () => Navigator.of(context).pop(_code.text.trim()) : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (orgs.isNotEmpty) ...[
            UiNotice(
              tone: UiTone.warning,
              icon: Icons.warning_amber_rounded,
              title: orgs.first.mfaPolicy == MfaPolicyValues.requiredAll
                  ? '${orgs.first.name} la exige a todas las personas'
                  : '${orgs.first.name} la exige al personal',
              body: 'Sin ella no podrás usar sus módulos hasta que la vuelvas a activar.',
            ),
            const SizedBox(height: 16),
          ],
          Text('Para confirmar, escribe el código de tu app:', style: ui.text.body),
          const SizedBox(height: 12),
          CodeBoxes(controller: _code, autofocus: true),
        ],
      ),
    );
  }
}

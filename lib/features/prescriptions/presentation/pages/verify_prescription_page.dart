import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../auth/presentation/widgets/auth_page_layout.dart';
import '../../domain/prescription_models.dart';
import '../../infrastructure/prescriptions_repository.dart';
import '../components/prescription_widgets.dart';

/// Verificación pública de una receta por su código, sin sesión (HU-039, §9.15).
///
/// Sólo dice si está vigente, cuándo se emitió, quién la firmó con su cédula y en qué
/// clínica: nada del paciente ni de los medicamentos.
class VerifyPrescriptionPage extends StatefulWidget {
  const VerifyPrescriptionPage({super.key, this.code});

  final String? code;

  @override
  State<VerifyPrescriptionPage> createState() => _VerifyPrescriptionPageState();
}

class _VerifyPrescriptionPageState extends State<VerifyPrescriptionPage> {
  final _repo = serviceLocator<PrescriptionsRepository>();
  late final _controller = TextEditingController(text: widget.code ?? '');
  bool _loading = false;
  PublicVerification? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    if ((widget.code ?? '').trim().isNotEmpty) _verify();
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
      _error = null;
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
          final notFound =
              f is PrescriptionFailure &&
              (f.code == 'RECETA_NO_ENCONTRADA' || f.code == 'NOT_FOUND');
          _error = notFound
              ? 'No encontramos una receta con ese código. Revísalo e intenta de nuevo.'
              : f.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final result = _result;
    return AuthPageLayout(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('Verificar receta', style: AppTypography.heading2(context)),
          AppDimensions.gap8,
          Text(
            'Escribe el código impreso en la receta (XXXX-XXXX-XXXX) o escanea su QR.',
            style: muted,
          ),
          AppDimensions.gap16,
          Row(
            children: [
              Expanded(
                child: ShadInput(
                  controller: _controller,
                  placeholder: const Text('Código de verificación'),
                  onSubmitted: (_) => _verify(),
                ),
              ),
              AppDimensions.hGap8,
              ShadButton(onPressed: _loading ? null : _verify, child: const Text('Verificar')),
            ],
          ),
          AppDimensions.gap24,
          if (_loading) const Center(child: CircularProgressIndicator()),
          if (_error != null)
            Text(_error!, style: AppTypography.bodyMedium(context).copyWith(color: colors.error)),
          if (result != null)
            Container(
              padding: const EdgeInsets.all(AppDimensions.space16),
              decoration: BoxDecoration(
                border: Border.all(color: result.isCancelled ? colors.error : colors.border),
                borderRadius: AppDimensions.borderRadiusLg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        result.isCancelled ? LucideIcons.circleX : LucideIcons.badgeCheck,
                        color: result.isCancelled ? colors.error : colors.primary,
                      ),
                      AppDimensions.hGap8,
                      Expanded(
                        child: Text(
                          result.isCancelled
                              ? 'Esta receta fue cancelada'
                              : 'Receta emitida en MEDI OPS',
                          style: AppTypography.labelLarge(context),
                        ),
                      ),
                      PrescriptionStatusBadge(result.isCancelled),
                    ],
                  ),
                  AppDimensions.gap12,
                  _Row('Código', result.code),
                  _Row('Emitida', formatDateTime(result.issuedAt)),
                  _Row('Médico', result.doctorName),
                  if (result.doctorLicense.isNotEmpty) _Row('Cédula', result.doctorLicense),
                  _Row('Clínica', result.organizationName),
                  AppDimensions.gap12,
                  Text(result.legend, style: muted),
                ],
              ),
            ),
          AppDimensions.gap24,
          Center(
            child: ShadButton.link(
              onPressed: () => context.go('/'),
              child: const Text('Ir a MEDI OPS'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted),
            ),
          ),
          Expanded(
            child: Text(value.isEmpty ? '—' : value, style: AppTypography.bodyMedium(context)),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_card.dart';
import '../../../scheduling/domain/scheduling_models.dart';
import '../../../scheduling/infrastructure/scheduling_repository.dart';
import '../../../panic/presentation/components/panic_section.dart';

/// Inicio del paciente y del tutor (D-05).
///
/// No tienen membresía: su vínculo con una clínica es la asociación del expediente. Por
/// eso el inicio no muestra «organización activa» sino sus clínicas, su próxima cita y
/// los accesos a su expediente y al de cada representado.
class SubjectHome extends StatefulWidget {
  const SubjectHome({super.key, required this.fallback});

  /// Lo que se muestra si la cuenta no tiene expediente vinculado ni representados.
  final Widget fallback;

  @override
  State<SubjectHome> createState() => _SubjectHomeState();
}

class _SubjectHomeState extends State<SubjectHome> {
  final _repo = serviceLocator<SchedulingRepository>();
  late final Future<(SubjectAppointments?, List<RepresentedAppointments>)> _future = _load();

  Future<(SubjectAppointments?, List<RepresentedAppointments>)> _load() async {
    final results = await Future.wait([_repo.subjectAppointments(), _repo.guardianAgenda()]);
    final mine = switch (results[0]) {
      Success(value: final SubjectAppointments v) => v,
      _ => null,
    };
    final represented = switch (results[1]) {
      Success(value: final List<RepresentedAppointments> v) => v,
      _ => const <RepresentedAppointments>[],
    };
    return (mine, represented);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final (mine, represented) = snapshot.data ?? (null, const <RepresentedAppointments>[]);
        if (mine == null && represented.isEmpty) return widget.fallback;
        return _content(context, mine, represented);
      },
    );
  }

  Widget _content(
    BuildContext context,
    SubjectAppointments? mine,
    List<RepresentedAppointments> represented,
  ) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final next = mine?.appointments.where((a) => a.isOpen).firstOrNull;
    return SingleChildScrollView(
      padding: AppDimensions.paddingPage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            mine != null ? 'Hola, ${mine.patientName}' : 'Hola',
            style: AppTypography.heading2(context),
          ),
          AppDimensions.gap4,
          Text(
            mine == null || mine.organizations.isEmpty
                ? 'Aquí ves a quienes representas.'
                : 'Te atienden en ${mine.organizations.map((o) => o.$2.isNotEmpty ? o.$2 : o.$1).join(', ')}.',
            style: muted,
          ),
          AppDimensions.gap16,
          Wrap(
            spacing: AppDimensions.space12,
            runSpacing: AppDimensions.space12,
            children: [
              if (mine != null) ...[
                _Shortcut(
                  icon: LucideIcons.fileHeart,
                  title: 'Mi expediente',
                  subtitle: 'Notas, signos vitales y accesos',
                  onTap: () => context.push('/profile/patient'),
                ),
                _Shortcut(
                  icon: LucideIcons.calendarDays,
                  title: 'Mis citas',
                  subtitle: next == null
                      ? 'Agenda una cita'
                      : 'Próxima: ${formatDay(next.date)} a las ${next.time}',
                  onTap: () => context.go('/citas'),
                ),
                _Shortcut(
                  icon: LucideIcons.creditCard,
                  title: 'Mis pagos',
                  subtitle: 'Historial y estado de tus pagos',
                  onTap: () => context.go('/mis-pagos'),
                ),
              ],
              _Shortcut(
                icon: LucideIcons.building2,
                title: 'Directorio de clínicas',
                subtitle: 'Busca organizaciones y solicita tu alta',
                onTap: () => context.go('/directorio'),
              ),
            ],
          ),
          AppDimensions.gap16,
          if (represented.isNotEmpty) ...[
            Text('Personas que representas', style: AppTypography.heading3(context)),
            AppDimensions.gap8,
            for (final r in represented)
              Padding(
                padding: const EdgeInsets.only(bottom: AppDimensions.space8),
                child: AppCard(
                  onTap: () => context.push('/profile/represented/${r.patientId}'),
                  child: Row(
                    children: [
                      Icon(LucideIcons.user, color: colors.primary, size: 20),
                      AppDimensions.hGap12,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.patientName.isNotEmpty ? r.patientName : r.patientId,
                              style: AppTypography.labelLarge(context),
                            ),
                            Text(
                              r.appointments.isEmpty
                                  ? 'Sin citas próximas'
                                  : 'Próxima cita: ${formatDay(r.appointments.first.date)} a las ${r.appointments.first.time}',
                              style: muted,
                            ),
                          ],
                        ),
                      ),
                      Icon(LucideIcons.chevronRight, color: colors.textMuted, size: 18),
                    ],
                  ),
                ),
              ),
          ],
          // HU-041: el botón de pánico del propio paciente.
          if (mine != null) ...[AppDimensions.gap16, const PanicSection()],
        ],
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 360),
      child: AppCard(
        onTap: onTap,
        child: Row(
          children: [
            Icon(icon, color: colors.primary, size: 22),
            AppDimensions.hGap12,
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.labelLarge(context)),
                  Text(
                    subtitle,
                    style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

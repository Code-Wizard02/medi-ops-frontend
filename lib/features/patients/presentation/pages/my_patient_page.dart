import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../clinical/domain/clinical_models.dart';
import '../../../clinical/infrastructure/clinical_repository.dart';
import '../../../clinical/presentation/components/subject_access_widgets.dart';
import '../../../clinical/presentation/components/subject_clinical_section.dart';
import '../../../clinical/presentation/components/vitals_widgets.dart';
import '../../../prescriptions/presentation/components/subject_prescriptions_section.dart';
import '../../domain/patient_models.dart';
import '../../infrastructure/patients_repository.dart';

/// Las pestañas de «Mi expediente»; el inicio abre directo la que toca (`?ver=signos`).
enum RecordTab {
  notas('Notas'),
  signos('Signos'),
  recetas('Recetas'),
  acceso('Acceso');

  const RecordTab(this.label);

  final String label;

  static RecordTab? parse(String? name) =>
      RecordTab.values.where((t) => t.name == name).firstOrNull;
}

/// Ruta de una pestaña de «Mi expediente».
String myRecordPath([RecordTab? tab]) =>
    tab == null ? '/profile/patient' : '/profile/patient?ver=${tab.name}';

/// Mi expediente como paciente (HU-019, HU-020, HU-022, HU-039).
///
/// Cuatro pestañas: las notas que comparten sus médicos, sus signos, sus recetas y quién
/// puede ver el expediente. Una solicitud por decidir va arriba de todo. Los datos
/// personales van aparte, en «Mis datos».
class MyPatientPage extends StatefulWidget {
  const MyPatientPage({super.key, this.initialTab, this.now});

  final RecordTab? initialTab;
  final DateTime? now;

  @override
  State<MyPatientPage> createState() => _MyPatientPageState();
}

class _MyPatientPageState extends State<MyPatientPage> {
  final _patients = serviceLocator<PatientsRepository>();
  final _clinical = serviceLocator<ClinicalRepository>();
  late RecordTab _tab = widget.initialTab ?? RecordTab.notas;
  AppResult<MyPatient>? _mine;
  AppResult<List<DoctorAccess>>? _accesses;
  String? _granted;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(MyPatientPage old) {
    super.didUpdateWidget(old);
    if (widget.initialTab != null && widget.initialTab != old.initialTab) {
      _tab = widget.initialTab!;
    }
  }

  Future<void> _load() async {
    final (mine, accesses) = await (_patients.me(), _clinical.subjectAccesses()).wait;
    if (!mounted) return;
    setState(() {
      _mine = mine;
      _accesses = accesses;
    });
  }

  Future<void> _reloadAccesses() async {
    final accesses = await _clinical.subjectAccesses();
    if (mounted) setState(() => _accesses = accesses);
  }

  List<DoctorAccess> get _pending => switch (_accesses) {
    Success(value: final list) => [
      for (final a in list)
        if (a.isPending) a,
    ],
    _ => const [],
  };

  Future<void> _decide(DoctorAccess a) async {
    final granted = await decideSubjectAccess(context, a);
    _granted = granted?.doctorUserId ?? _granted;
    await _reloadAccesses();
  }

  Future<void> _revoke(DoctorAccess a) async {
    if (await revokeSubjectAccess(context, a)) await _reloadAccesses();
  }

  void _review() {
    final pending = _pending;
    setState(() => _tab = RecordTab.acceso);
    if (pending.length == 1) _decide(pending.first);
  }

  void _back() => context.canPop() ? context.pop() : context.go('/home');

  @override
  Widget build(BuildContext context) {
    final mine = _mine;
    if (mine == null) return const Center(child: CircularProgressIndicator());
    return switch (mine) {
      Success(value: final m) => _record(m),
      FailureResult(failure: final f) => _NoRecord(
        unlinked: f is PatientsFailure && f.code == 'SIN_EXPEDIENTE',
        message: f.message,
        onBack: _back,
        onRetry: () {
          setState(() => _mine = null);
          _load();
        },
      ),
    };
  }

  Widget _record(MyPatient m) {
    final ui = context.ui;
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final pending = _pending;
    final myData = UiButton(
      label: 'Mis datos',
      icon: Icons.person_outline_rounded,
      variant: UiButtonVariant.secondary,
      size: UiButtonSize.sm,
      onPressed: () => context.push('/profile/patient/datos'),
    );
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: UiSubpageHeader(
            title: 'Mi expediente',
            subtitle: m.patient.fullName,
            backLabel: 'Inicio',
            onBack: _back,
            actions: [myData],
            phoneAction: myData,
          ),
        ),
        SliverPersistentHeader(
          pinned: true,
          delegate: _TabsDelegate(
            color: ui.colors.background,
            tabs: UiTabs<RecordTab>(
              tabs: [
                for (final t in RecordTab.values)
                  UiTabItem(
                    id: t,
                    label: t.label,
                    count: t == RecordTab.acceso && pending.isNotEmpty ? pending.length : null,
                  ),
              ],
              active: _tab,
              onChanged: (t) => setState(() => _tab = t),
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, wide ? 24 : 18, pad, 40),
          sliver: SliverToBoxAdapter(
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: wide && _tab != RecordTab.signos ? 760 : double.infinity,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (pending.isNotEmpty && _tab != RecordTab.acceso) ...[
                      SubjectAccessRequestNotice(pending: pending, onReview: _review),
                      const SizedBox(height: 20),
                    ],
                    KeyedSubtree(key: ValueKey(_tab), child: _content()),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _content() => switch (_tab) {
    RecordTab.notas => SubjectNotes(now: widget.now),
    RecordTab.signos => const SubjectVitalsSection(),
    RecordTab.recetas => SubjectPrescriptionsSection(now: widget.now),
    RecordTab.acceso => switch (_accesses) {
      null => const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      ),
      FailureResult(failure: final f) => UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar los accesos',
        body: f.message,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.sm,
          onPressed: () {
            setState(() => _accesses = null);
            _reloadAccesses();
          },
        ),
      ),
      Success(value: final list) => SubjectAccessPanel(
        accesses: list,
        highlight: _granted,
        onDecide: _decide,
        onRevoke: _revoke,
      ),
    },
  };
}

/// Sin expediente vinculado, o no se pudo cargar.
class _NoRecord extends StatelessWidget {
  const _NoRecord({
    required this.unlinked,
    required this.message,
    required this.onBack,
    required this.onRetry,
  });

  final bool unlinked;
  final String message;
  final VoidCallback onBack;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final pad = context.uiPagePad;
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        UiSubpageHeader(title: 'Mi expediente', backLabel: 'Inicio', onBack: onBack),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: unlinked
                  ? UiCard(
                      child: UiEmptyState(
                        icon: Icons.folder_shared_outlined,
                        title: 'Aún no tienes expediente',
                        body:
                            'Tu cuenta aún no está ligada a una clínica. Búscala en el '
                            'directorio para pedir tu alta, o pídele que ligue tu cuenta.',
                        action: UiButton(
                          label: 'Buscar clínicas',
                          icon: Icons.search_rounded,
                          variant: UiButtonVariant.soft,
                          onPressed: () => context.go('/directorio'),
                        ),
                      ),
                    )
                  : UiNotice(
                      tone: UiTone.error,
                      icon: Icons.error_outline_rounded,
                      title: 'No pudimos cargar tu expediente',
                      body: message,
                      action: UiButton(
                        label: 'Reintentar',
                        variant: UiButtonVariant.secondary,
                        size: UiButtonSize.sm,
                        onPressed: onRetry,
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TabsDelegate extends SliverPersistentHeaderDelegate {
  _TabsDelegate({required this.tabs, required this.color});

  final Widget tabs;
  final Color color;

  @override
  double get minExtent => 48;

  @override
  double get maxExtent => 48;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => SizedBox(
    height: maxExtent,
    child: ColoredBox(
      color: color,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [tabs],
      ),
    ),
  );

  @override
  bool shouldRebuild(_TabsDelegate old) => true;
}

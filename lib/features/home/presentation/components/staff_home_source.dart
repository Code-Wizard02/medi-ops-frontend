import '../../../../app/di/service_locator.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/result/app_result.dart';
import '../../../administration/domain/administration_models.dart' hide isoDay;
import '../../../administration/infrastructure/administration_repository.dart';
import '../../../clinical/domain/clinical_models.dart';
import '../../../clinical/infrastructure/clinical_repository.dart';
import '../../../../core/domain/entities/paginated_list.dart';
import '../../../memberships/domain/entities/membership.dart';
import '../../../memberships/domain/repositories/memberships_repository.dart';
import '../../../organizations/domain/entities/organization.dart';
import '../../../organizations/domain/repositories/organization_repository.dart';
import '../../../organizations/presentation/state/clinic_created.dart';
import '../../../panic/domain/panic_models.dart';
import '../../../panic/infrastructure/panic_repository.dart';
import '../../../payments/domain/payments_models.dart';
import '../../../payments/infrastructure/payments_repository.dart';
import '../../../scheduling/domain/scheduling_models.dart';
import '../../../scheduling/infrastructure/scheduling_repository.dart';
import '../../../telemedicine/domain/telemedicine_models.dart';
import '../../../telemedicine/infrastructure/telemedicine_repository.dart';

/// Falla genérica de una sección del inicio (la API ya trae su propio mensaje).
class HomeFailure extends Failure {
  const HomeFailure(super.message);
}

/// Lo que falta para que una clínica reciba pacientes (inicio de quien la gobierna).
///
/// Lo opcional es `null` cuando no se pudo saber: no se marca como hecho ni se insiste.
class ClinicSetup {
  const ClinicSetup({
    required this.services,
    this.schedule,
    this.team,
    this.payments,
    this.inDirectory,
    this.city,
  });

  /// Al menos un servicio activo.
  final bool services;

  /// Reglas de horario de quien gobierna; `null` si no atiende.
  final bool? schedule;

  /// Alguien más en el equipo.
  final bool? team;

  /// Cobro en línea habilitado.
  final bool? payments;
  final bool? inDirectory;
  final String? city;

  /// Ya se puede agendar: hay servicios y, si atiende, horario.
  bool get ready => services && (schedule ?? true);
}

/// Quién soy en la organización activa y qué puedo ver en el inicio.
///
/// Las compuertas siguen las del mapa de navegación (`MainLayout`) para que el inicio no
/// ofrezca nada que la barra no ofrezca.
class StaffHomeProfile {
  const StaffHomeProfile({
    required this.userId,
    required this.displayName,
    required this.organizationId,
    required this.organizationName,
    required this.capabilities,
    this.governs = false,
    this.isDoctor = false,
    this.isNurse = false,
    this.independent = false,
    this.soloPractice = false,
  });

  final String userId;
  final String displayName;

  /// Nulo para el médico independiente sin organización: no hay datos que pedir.
  final String? organizationId;
  final String organizationName;
  final List<String> capabilities;

  /// OWNER o ADMIN de la organización.
  final bool governs;
  final bool isDoctor;
  final bool isNurse;
  final bool independent;

  /// En una práctica individual el médico dueño resuelve sus propias solicitudes.
  final bool soloPractice;

  bool has(String capability) => capabilities.contains(capability);

  bool get hasOrganization => organizationId != null;

  /// Igual que la agenda: médico o quien administra citas.
  bool get seesAgenda => hasOrganization && (isDoctor || has('appointments.manage'));

  /// Las citas de la clínica requieren `appointments.manage` (el servidor responde 403 a la
  /// agenda de otro médico sin ella); sin esa capacidad el médico ve sólo las suyas, aunque
  /// gobierne la clínica.
  bool get ownAgendaOnly => isDoctor && !has('appointments.manage');

  bool get seesPanic => hasOrganization && has('panicAlerts.manage');
  bool get seesAccess => hasOrganization && has('access.authorize');
  bool get seesReferrals => hasOrganization && isDoctor;
  bool get seesFigures => hasOrganization && has('dashboard.read');

  /// Quien gobierna una clínica ve lo que falta para recibir pacientes.
  bool get seesSetup => hasOrganization && governs && !soloPractice;

  bool get canCreateAppointment => independent || isDoctor || has('appointments.manage');
  bool get canRegisterPatient => independent || governs || has('patients.write');
  bool get canWriteNote => independent || isDoctor;
  bool get canInvite => has('members.manage') || governs;

  /// Id con el que se filtran mis propias solicitudes de acceso (no las resuelvo yo).
  String? get ownRequesterId => soloPractice ? null : userId;
}

/// Origen de datos del inicio. Se inyecta para poder probar las secciones sin API.
abstract class StaffHomeSource {
  /// Alertas de pánico abiertas (OPEN), de la primera página de la bandeja.
  Future<AppResult<List<PanicAlert>>> openAlerts(String org);

  /// Solicitudes de acceso en espera (PENDING) de la bandeja.
  Future<AppResult<List<DoctorAccess>>> pendingAccess(String org);

  /// Interconsultas recibidas sin responder (PENDING).
  Future<AppResult<List<Referral>>> pendingReferrals(String org);

  /// Citas del día, ordenadas por hora. Con [doctorUserId] sólo las de ese médico; sin él,
  /// las de cada médico del catálogo.
  Future<AppResult<List<Appointment>>> todayAppointments(
    String org, {
    required DateTime day,
    String? doctorUserId,
  });

  /// Cifras de los últimos 30 días hasta [today].
  Future<AppResult<Dashboard>> last30Days(String org, DateTime today);

  /// Pide el enlace de la sala para entrar como personal.
  Future<AppResult<RoomJoin>> joinRoom(String org, String appointmentId);

  /// Qué falta para recibir pacientes. Con [doctorUserId] también revisa su horario.
  Future<AppResult<ClinicSetup>> clinicSetup(String org, {String? doctorUserId});
}

/// Implementación con los repositorios registrados en `serviceLocator`.
class RepositoryStaffHomeSource implements StaffHomeSource {
  RepositoryStaffHomeSource();

  /// Tope de médicos a consultar para la agenda de una clínica (una petición por médico).
  static const maxDoctors = 12;

  PanicRepository get _panic => serviceLocator<PanicRepository>();
  ClinicalRepository get _clinical => serviceLocator<ClinicalRepository>();
  TelemedicineRepository get _tele => serviceLocator<TelemedicineRepository>();
  SchedulingRepository get _scheduling => serviceLocator<SchedulingRepository>();
  AdministrationRepository get _admin => serviceLocator<AdministrationRepository>();
  MembershipsRepository get _members => serviceLocator<MembershipsRepository>();
  OrganizationRepository get _orgs => serviceLocator<OrganizationRepository>();
  PaymentsRepository get _payments => serviceLocator<PaymentsRepository>();

  @override
  Future<AppResult<List<PanicAlert>>> openAlerts(String org) async =>
      switch (await _panic.inbox(org)) {
        Success(value: final page) => Success([
          for (final a in page.items)
            if (a.isOpen) a,
        ]),
        FailureResult(failure: final f) => FailureResult(f),
      };

  @override
  Future<AppResult<List<DoctorAccess>>> pendingAccess(String org) async =>
      switch (await _clinical.inbox(org)) {
        Success(value: final list) => Success([
          for (final a in list)
            if (a.status == 'PENDING') a,
        ]),
        FailureResult(failure: final f) => FailureResult(f),
      };

  @override
  Future<AppResult<List<Referral>>> pendingReferrals(String org) async =>
      switch (await _tele.inbox(org)) {
        Success(value: final page) => Success([
          for (final r in page.items)
            if (r.isPending) r,
        ]),
        FailureResult(failure: final f) => FailureResult(f),
      };

  @override
  Future<AppResult<List<Appointment>>> todayAppointments(
    String org, {
    required DateTime day,
    String? doctorUserId,
  }) async {
    final iso = isoDay(day);
    var doctors = <String>[?doctorUserId];
    if (doctorUserId == null) {
      final catalog = await _scheduling.catalog(org);
      switch (catalog) {
        case Success(value: final c):
          doctors = [for (final d in c.doctors.take(maxDoctors)) d.userId];
        case FailureResult(failure: final f):
          return FailureResult(f);
      }
    }
    final results = await Future.wait([
      for (final d in doctors) _scheduling.agenda(org, d, iso, iso),
    ]);
    final items = <Appointment>[];
    for (final r in results) {
      switch (r) {
        case Success(value: final agenda):
          for (final d in agenda.days) {
            items.addAll(d.appointments);
          }
        case FailureResult(failure: final f):
          // Una agenda a medias haría creer que no hay citas: se informa el error.
          return FailureResult(f);
      }
    }
    items.sort((a, b) => a.time.compareTo(b.time));
    return Success(items);
  }

  @override
  Future<AppResult<Dashboard>> last30Days(String org, DateTime today) => _admin.dashboard(
    org,
    granularity: 'DAY',
    from: isoDay(today.subtract(const Duration(days: 29))),
    to: isoDay(today),
  );

  @override
  Future<AppResult<RoomJoin>> joinRoom(String org, String appointmentId) =>
      _tele.joinAsStaff(org, appointmentId);

  @override
  Future<AppResult<ClinicSetup>> clinicSetup(String org, {String? doctorUserId}) async {
    final catalog = await _scheduling.catalog(org);
    final services = switch (catalog) {
      Success(value: final c) => c.services.any((s) => s.active),
      FailureResult() => null,
    };
    // Sin el catálogo no se sabe si ya se puede agendar: mejor no mostrar nada que mentir.
    if (services == null) return FailureResult((catalog as FailureResult).failure);
    final results = await Future.wait<Object?>([
      if (doctorUserId != null)
        _scheduling.availability(org, doctorUserId)
      else
        Future<Object?>.value(),
      _members.getMembers(organizationId: org, status: 'ACTIVE', limit: 2),
      _payments.getPaymentSettings(org),
      _orgs.getOrganization(org),
    ]);
    final schedule = switch (results[0]) {
      Success(value: final Availability a) => a.rules.any((r) => !r.isBreak),
      FailureResult() => false,
      _ => null,
    };
    final team = switch (results[1]) {
      Success(value: final PaginatedList<Membership> page) =>
        page.items.length > 1 || page.nextToken != null,
      _ => null,
    };
    // Sin ajustes de cobro (404) es que no se ha conectado.
    final payments = switch (results[2]) {
      Success(value: final PaymentSettings p) => p.chargesEnabled,
      _ => false,
    };
    final info = switch (results[3]) {
      Success(value: final Organization o) => o,
      _ => null,
    };
    return Success(
      ClinicSetup(
        services: services,
        schedule: schedule,
        team: team,
        payments: payments,
        inDirectory: info?.inDirectory ?? createdClinics[org]?.inDirectory,
        city: info?.city ?? createdClinics[org]?.city,
      ),
    );
  }
}

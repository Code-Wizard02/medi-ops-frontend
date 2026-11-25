import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/features/patients/domain/directory_models.dart';

void main() {
  group('DirectoryOrganization (HU-008d, AP-140)', () {
    test('parses full payload and maps Spanish labels', () {
      final org = DirectoryOrganization.fromJson({
        'organizationId': 'org-1',
        'name': 'Clínica San Lucas',
        'type': 'CLINIC',
        'city': 'Guadalajara',
      });
      expect(org.organizationId, 'org-1');
      expect(org.displayName, 'Clínica San Lucas');
      expect(org.type, 'CLINIC');
      expect(org.city, 'Guadalajara');
      expect(organizationTypeLabel(org.type), 'Clínica');
      expect(organizationTypeLabel('MEDICAL_CENTER'), 'Centro médico');
      expect(
        organizationTypeLabel('SOLO_PRACTICE'),
        'Consultorio independiente',
      );
      expect(organizationTypeLabel('OTHER'), 'OTHER');
    });

    test('falls back displayName to organizationId when name is blank', () {
      final org = DirectoryOrganization.fromJson({
        'organizationId': 'org-2',
        'name': '',
        'type': 'MEDICAL_CENTER',
      });
      expect(org.displayName, 'org-2');
      expect(org.city, isNull);
    });
  });

  group('DirectorySettingsResult (HU-008d, AP-141)', () {
    test('parses visibility, city and indexedSuffixes', () {
      final result = DirectorySettingsResult.fromJson({
        'organizationId': 'org-1',
        'inDirectory': true,
        'city': 'Monterrey',
        'indexedSuffixes': 4,
      });
      expect(result.organizationId, 'org-1');
      expect(result.inDirectory, isTrue);
      expect(result.city, 'Monterrey');
      expect(result.indexedSuffixes, 4);
    });
  });

  group('PatientJoinRequest (HU-008d, AP-142..146)', () {
    test('parses JoinRequestView and derives status helpers', () {
      final req = PatientJoinRequest.fromJson({
        'organizationId': 'org-1',
        'organizationName': 'Centro Médico Norte',
        'userId': 'u-patient-1',
        'fullName': 'Ana López',
        'birthDate': '1992-05-14',
        'phone': '+525512345678',
        'email': 'ana@example.com',
        'documentType': 'CURP',
        'documentNumber': 'LOPA920514MDF',
        'reason': 'Consulta general',
        'status': 'PENDING',
        'createdAt': '2026-11-20T10:00:00.000Z',
        'updatedAt': '2026-11-20T10:00:00.000Z',
      });
      expect(req.isPending, isTrue);
      expect(req.isApproved, isFalse);
      expect(req.displayOrganizationName, 'Centro Médico Norte');
      expect(req.formattedBirthDate, '14/05/1992');
      expect(req.formattedDocument, 'CURP LOPA920514MDF');
      expect(joinRequestStatusLabel(req.status), 'Pendiente');
      expect(req.createdAt, DateTime.utc(2026, 11, 20, 10));
    });

    test('parses rejected request with resolution metadata', () {
      final req = PatientJoinRequest.fromJson({
        'organizationId': 'org-9',
        'userId': 'u-2',
        'fullName': 'Luis Pérez',
        'birthDate': '1985-01-03',
        'status': 'REJECTED',
        'resolutionReason': 'Datos incompletos de identificación.',
        'resolvedBy': 'u-staff-1',
        'resolvedAt': '2026-11-21T15:30:00.000Z',
      });
      expect(req.isRejected, isTrue);
      expect(req.displayOrganizationName, 'org-9');
      expect(req.resolutionReason, 'Datos incompletos de identificación.');
      expect(req.resolvedBy, 'u-staff-1');
      expect(req.resolvedAt, DateTime.utc(2026, 11, 21, 15, 30));
      expect(joinRequestStatusLabel(req.status), 'Rechazada');
    });
  });

  group('CreateJoinRequestInput & ApproveJoinRequest (AP-142, AP-145)', () {
    test('CreateJoinRequestInput omits empty optional fields', () {
      const input = CreateJoinRequestInput(
        organizationId: 'org-1',
        fullName: '  María Ruiz  ',
        birthDate: '1990-07-22',
        phone: '   ',
        email: 'maria@example.com ',
        documentType: 'CURP',
        documentNumber: '',
        reason: ' Primera consulta ',
      );
      expect(input.toJson(), {
        'organizationId': 'org-1',
        'fullName': 'María Ruiz',
        'birthDate': '1990-07-22',
        'email': 'maria@example.com',
        'reason': 'Primera consulta',
      });
    });

    test('CreateJoinRequestInput includes document when type and number set', () {
      const input = CreateJoinRequestInput(
        organizationId: 'org-1',
        fullName: 'María Ruiz',
        birthDate: '1990-07-22',
        documentType: 'INE',
        documentNumber: ' 123456 ',
      );
      expect(input.toJson(), {
        'organizationId': 'org-1',
        'fullName': 'María Ruiz',
        'birthDate': '1990-07-22',
        'documentType': 'INE',
        'documentNumber': '123456',
      });
    });

    test('ApproveJoinRequestInput serializes only provided optional fields', () {
      expect(const ApproveJoinRequestInput().toJson(), isEmpty);
      expect(
        const ApproveJoinRequestInput(
          existingPatientId: ' pat-123 ',
          documentType: 'CURP',
          documentNumber: 'ABCD',
        ).toJson(),
        {
          'existingPatientId': 'pat-123',
          'documentType': 'CURP',
          'documentNumber': 'ABCD',
        },
      );
    });

    test('ApproveJoinRequestResult parses patientId and duplicateCandidates', () {
      final result = ApproveJoinRequestResult.fromJson({
        'patientId': 'pat-new-1',
        'request': {
          'organizationId': 'org-1',
          'userId': 'u-1',
          'fullName': 'Ana López',
          'birthDate': '1992-05-14',
          'status': 'APPROVED',
          'patientId': 'pat-new-1',
        },
        'duplicateCandidates': [
          {
            'patientId': 'pat-old-9',
            'fullName': 'Ana López García',
            'birthDate': '1992-05-14',
            'reasons': ['NOMBRE_Y_FECHA'],
          },
        ],
      });
      expect(result.patientId, 'pat-new-1');
      expect(result.request.isApproved, isTrue);
      expect(result.duplicateCandidates, hasLength(1));
      expect(result.duplicateCandidates.single.patientId, 'pat-old-9');
      expect(result.duplicateCandidates.single.reasons, ['NOMBRE_Y_FECHA']);
    });
  });
}

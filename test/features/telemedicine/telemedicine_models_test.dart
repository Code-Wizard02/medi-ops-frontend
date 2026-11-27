import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/features/telemedicine/domain/telemedicine_models.dart';

void main() {
  group('meetCodeOf (HU-034)', () {
    test('acepta enlaces de Google Meet y devuelve el código', () {
      for (final raw in [
        'https://meet.google.com/abc-defg-hij',
        '  HTTPS://MEET.GOOGLE.COM/ABC-DEFG-HIJ ',
        'meet.google.com/abc-defg-hij/',
        'https://meet.google.com/abc-defg-hij?authuser=0',
      ]) {
        expect(meetCodeOf(raw), 'abc-defg-hij', reason: raw);
      }
    });

    test('rechaza lo que no es un enlace de Meet', () {
      for (final raw in [
        '',
        'https://zoom.us/j/123',
        'https://meet.google.com/abcdefghij',
        'https://meet.google.com.evil.com/abc-defg-hij',
      ]) {
        expect(meetCodeOf(raw), isNull, reason: raw);
      }
    });
  });

  test('la sala sólo admite entrar a un participante, con enlace y abierta (HU-035)', () {
    VideoRoom room({bool participant = true, bool openNow = true, bool hasLink = true}) =>
        VideoRoom.fromJson({
          'appointmentId': 'apt_1',
          'hasLink': hasLink,
          'openNow': openNow,
          'participant': participant,
          'canEdit': false,
          'opensAt': '2026-11-20T15:45:00Z',
          'closesAt': '2026-11-20T16:45:00Z',
        });
    expect(room().canJoin, isTrue);
    expect(room(participant: false).canJoin, isFalse);
    expect(room(openNow: false).canJoin, isFalse);
    expect(room(hasLink: false).canJoin, isFalse);
    expect(room().opensAt, DateTime.utc(2026, 11, 20, 15, 45).toLocal());
  });

  test('una interconsulta se lee con su conclusión (HU-037)', () {
    final r = Referral.fromJson({
      'referralId': 'ref20261120150007abcdefghij',
      'patientId': 'p1',
      'patientName': 'Ana López',
      'organizationId': 'o1',
      'requesterUserId': 'u1',
      'requesterName': 'Dra. Ruiz',
      'receiverUserId': 'u2',
      'receiverName': '',
      'reason': 'Segunda opinión',
      'scope': 'NOTAS',
      'days': 7,
      'status': 'CLOSED',
      'conclusion': 'Control en 6 meses.',
    });
    expect(r.requesterLabel, 'Dra. Ruiz');
    expect(r.receiverLabel, 'u2');
    expect(r.isPending || r.isAccepted, isFalse);
    expect(r.conclusion, 'Control en 6 meses.');
    expect(referralStatusLabels.keys, containsAll(['PENDING', 'ACCEPTED', 'CLOSED', 'EXPIRED']));
  });

  test('una interconsulta expone whatsappRoutingUri seguro sólo para enlaces https (Épica 9)', () {
    final withWa = Referral.fromJson({
      'referralId': 'ref_1',
      'whatsappRoutingUrl': 'https://wa.me/525512345678',
    });
    final unsafe = Referral.fromJson({
      'referralId': 'ref_2',
      'whatsappRoutingUrl': 'javascript:alert(1)',
    });
    final withoutWa = Referral.fromJson({'referralId': 'ref_3'});

    expect(withWa.whatsappRoutingUri, Uri.parse('https://wa.me/525512345678'));
    expect(unsafe.whatsappRoutingUri, isNull);
    expect(withoutWa.whatsappRoutingUri, isNull);
  });
}

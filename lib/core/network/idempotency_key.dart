import 'package:uuid/uuid.dart';

class IdempotencyKey {
  static const _uuid = Uuid();
  static String generate() => _uuid.v4();
}
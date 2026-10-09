import 'value_object.dart';

class VerificationCode extends ValueObject<String> {
  const VerificationCode(super.value);

  @override
  String? validate() {
    if (value.isEmpty) {
      return 'El código es requerido.';
    }
    final regex = RegExp(r'^\d{6}$');
    if (!regex.hasMatch(value)) {
      return 'El código debe tener 6 dígitos numéricos.';
    }
    return null;
  }
}
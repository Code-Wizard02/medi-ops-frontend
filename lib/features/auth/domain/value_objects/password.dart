import 'value_object.dart';

class Password extends ValueObject<String> {
  const Password(super.value);

  /// Para contraseñas existentes (login, contraseña actual): la política sólo
  /// aplica al crear una nueva, y Cognito es quien decide si es correcta.
  String? validateNotEmpty() =>
      value.isEmpty ? 'Ingresa una contraseña.' : null;

  @override
  String? validate() {
    if (value.isEmpty) return 'Ingresa una contraseña.';

    final rules = {
      'La contraseña debe tener al menos 8 caracteres.': value.length >= 8,
      'Debe contener al menos una letra mayúscula.': RegExp(r'[A-Z]').hasMatch(value),
      'Debe contener al menos una letra minúscula.': RegExp(r'[a-z]').hasMatch(value),
      'Debe contener al menos un número.': RegExp(r'[0-9]').hasMatch(value),
    };

    for (final rule in rules.entries) {
      if (!rule.value) return rule.key;
    }

    return null;
  }
}
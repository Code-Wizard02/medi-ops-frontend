import 'package:flutter/foundation.dart';

/// Nombre de la clínica que se acaba de crear, para que el inicio lo diga una vez
/// («Creaste Clínica del Valle») después de la redirección. El inicio lo vuelve a `null`.
final clinicJustCreated = ValueNotifier<String?>(null);

/// Lo que se eligió al crear una clínica en esta sesión. El API no deja leer después si está
/// en el directorio ni su ciudad (no hay `GET /organizations/{id}`), así que el inicio usa esto
/// mientras tanto.
final createdClinics = <String, ({bool inDirectory, String? city})>{};

# MEDI OPS — Frontend (`medi-ops-frontend`)

Aplicación web y multiplataforma en **Flutter** para la plataforma clínica multi-tenant **MEDI OPS** (Épicas 1 a 13, decisiones `D-01..D-22`).

> Para la arquitectura detallada, rutas, autenticación/MFA, sistema de diseño y reglas de dominio, consulta [docs/ARQUITECTURA_FRONTEND.md](docs/ARQUITECTURA_FRONTEND.md).

---

## Stack tecnológico

- **Flutter**: `3.44.8` (fijado en CI/CD) · **Dart**: `3.12.x` (`sdk: >=3.9.0 <4.0.0`)
- **Estado e inyección**: `flutter_bloc` (`Cubit`), `get_it` (`serviceLocator`), `flutter_hooks`
- **Navegación**: `go_router` con enrutamiento por hash (`#/...`) compatible con AWS Amplify y Cognito Hosted UI
- **Red y seguridad**: `dio` (clientes `public` y `authenticated`), `flutter_secure_storage`, `Idempotency-Key` UUID v4
- **UI y gráficas**: sistema de diseño propio en `lib/ui/design_system/` (fuente Nunito + shader `edge_fade.frag`) + `shadcn_ui`, `fl_chart`, `url_launcher`, `file_picker`

---

## Requisitos y ejecución local

1. Instala Flutter `3.44.8` y verifica tu entorno:
   ```bash
   flutter --version
   flutter doctor
   ```
2. Descarga dependencias:
   ```bash
   flutter pub get
   ```
3. Ejecuta en Web inyectando `API_BASE_URL` (obligatoria en tiempo de compilación; debe apuntar a la URL base `/v1` de la API):
   ```bash
   flutter run -d chrome \
     --dart-define=API_BASE_URL=http://localhost:8000/v1
   ```
   > `AppConfig.apiBaseUrl` falla de forma explícita si `API_BASE_URL` no fue inyectada con `--dart-define`. No guardes URLs de producción ni secretos en el repositorio.

---

## Comandos de calidad, pruebas y build

```bash
# Análisis estático (debe cerrar con 0 issues)
flutter analyze --no-pub

# Suite de pruebas unitarias y de widgets
flutter test --no-pub

# Build web de producción
flutter build web --release \
  --dart-define=API_BASE_URL=https://<tu-api>/v1
```

---

## Entornos y CI/CD (Épica 12, HU-062..HU-066)

- **Buildspec de Amplify (`amplify.yml`)**:
  - Fija Flutter a `3.44.8`, ejecuta `flutter pub get`, exige compuertas de calidad (`flutter analyze --no-pub` y `flutter test --no-pub`), valida que `API_BASE_URL` esté definida en el entorno de Amplify y genera `build/web` con `flutter build web --release`.
- **Disparador multi-entorno (`infra/amplify-trigger.yaml`)**:
  - Plantilla CloudFormation/SAM en `us-east-1` (perfil AWS `mediops`) que crea una regla de EventBridge sobre CodeCommit (`medi-ops-frontend`) y una Lambda Python 3.13/arm64 que invoca `amplify:StartJob` para el commit recibido.
  - Soporta los entornos `dev`, `qa` y `prod` mediante parámetros (`Entorno`, `Rama` y opcionalmente `RamaAmplify`), manteniendo `dev` como valor por defecto:
    ```bash
    # Validación local de la plantilla
    sam validate --lint --template-file infra/amplify-trigger.yaml

    # Ejemplos de parámetros por entorno (región us-east-1, perfil mediops)
    # dev:  --parameter-overrides Entorno=dev  Rama=dev
    # qa:   --parameter-overrides Entorno=qa   Rama=qa
    # prod: --parameter-overrides Entorno=prod Rama=main RamaAmplify=main
    ```

---

## Mapa de módulos (Épicas 1–11)

| Épica | Módulos en `lib/features/` | Rutas principales | Cobertura funcional |
| :--- | :--- | :--- | :--- |
| **1 — Identidad, Auth y Organizaciones** | `auth`, `onboarding`, `organizations`, `memberships`, `invitations`, `doctors`, `privacy`, `profile`, `home` | `/`, `/auth/callback`, `/onboarding/*`, `/memberships`, `/invitaciones/:token`, `/profile/*`, `/profile/seguridad` | Correo/contraseña, Google Hosted UI PKCE (`CUENTA_VINCULADA`), MFA TOTP y política organizacional (`HU-002d`), consentimiento de privacidad, alta de clínica/consultorio (`HU-003b`), membresías híbridas (`D-03`) e invitaciones. |
| **2 — Pacientes y Representación** | `patients` | `/patients`, `/patients/:patientId`, `/patients/join-requests`, `/directorio`, `/profile/patient`, `/profile/represented` | Registro con detección de duplicados, asociación por organización, verificación de contactos, tutores con permisos granulares (`D-05`), directorio público y solicitudes de asociación (`HU-008d`). |
| **3 y 4 — Expediente Clínico y Signos Vitales** | `clinical` | `/clinical/my-patients`, `/clinical/access-requests`, `/profile/represented/:patientId` | Solicitud/aprobación de `DoctorPatientAccess` (`D-06`), notas versionadas append-only (`D-12`), adjuntos S3 firmados (`D-10`), signos vitales separados por origen `NURSE`/`DOCTOR`/`PATIENT`. |
| **5 — Agenda y Citas** | `scheduling` | `/agenda`, `/agenda/disponibilidad`, `/agenda/servicios`, `/citas` | Disponibilidad y bloqueos en rejilla de 5 min (`D-11`), catálogo de servicios (`requiresPayment`), política de confirmación, agenda de personal y autogestión de paciente/tutor. |
| **6 — Telemedicina e Interconsultas** | `telemedicine` | `/interconsultas` (+ panel en `/agenda` y `/citas`) | Sala Google Meet por ventana temporal con términos informativos, bandeja de interconsultas internas y enlace opcional `wa.me`. |
| **7 — Recetas Electrónicas** | `prescriptions` | `/recetas`, `/verificar`, `/verificar/:code` | Emisión informativa con descarga PDF firmada, cancelación y verificación pública por código/QR. |
| **8 — Botón de Pánico** | `panic` | `/alertas` (+ botón en inicio/expediente) | Activación de alerta por paciente/tutor (`raisePanicAlert`), atención operativa (`panicAlerts.manage`) y destinatarios por organización. |
| **9 — Notificaciones y WhatsApp** | `notifications` | `/notificaciones`, `/notificaciones/preferencias` | Preferencias con opt-in explícito de WhatsApp (`AP-104`), bitácora minimizada sin PHI (`AP-102`), recordatorios programados (`AP-98`) y línea de tiempo por cita (`AP-103`). |
| **10 — Administración, Indicadores y Auditoría** | `administration` | `/indicadores`, `/auditoria` | Dashboard incremental (`dashboard.read`, incluye `confirmedPayments`), bitácora de auditoría por día/actor y exportación CSV auditada (`audit.read`). |
| **11 — Pagos Electrónicos** | `payments` | `/pagos`, `/pagos/resultado`, `/pagos/mock-checkout`, `/mis-pagos` | Cobro directo a la organización (`D-17`), onboarding Connect, reembolsos con `Idempotency-Key`, conciliación operativa, historial del pagador y verificación por polling contra servidor (`D-18`). |

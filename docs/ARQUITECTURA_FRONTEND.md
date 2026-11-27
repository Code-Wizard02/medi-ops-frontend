# Arquitectura del Frontend — MEDI OPS (HU-067, HU-070, HU-071)

Este documento describe la arquitectura, convenciones técnicas y reglas de dominio implementadas en `medi-ops-frontend`. Está alineado con las decisiones `D-01..D-22` y el contrato unificado de API (`/v1`).

---

## 1. Estructura de módulos y patrones coexistentes

El código vive bajo `lib/` organizado en cuatro capas principales:

- `lib/app/`: arranque (`app.dart`), `SettingsCubit` y registro central de dependencias (`lib/app/di/service_locator.dart` con `GetIt`).
- `lib/core/`: configuración (`AppConfig`), enrutamiento (`app_router.dart`), interceptor de autenticación (`auth_interceptor.dart`), utilidades de idempotencia (`IdempotencyKey`), modelo de errores RFC 7807 (`ProblemDetails`, `BackendErrorCode`) y tipo suma `AppResult<T>` (`Success` / `FailureResult`).
- `lib/ui/` y `lib/shared/`: sistema de diseño vendoreado (`lib/ui/design_system/`), tema clínico (`clinic_theme.dart`), layout principal (`MainLayout`) y widgets reutilizables (`StatusBadge`, `AppAlertBanner`, `AppCard`).
- `lib/features/`: módulos funcionales. Coexisten dos estilos deliberados según la complejidad de estado:
  1. **Clean Architecture completa (Épica 1)**: `auth`, `doctors`, `home`, `invitations`, `memberships`, `onboarding`, `organizations`, `privacy`, `profile`. Separan `application/use_cases`, `domain/{entities,errors,repositories,value_objects}`, `infrastructure/` y `presentation/{cubits,pages,widgets}`.
  2. **Feature slice ligero (Épicas 2–11)**: `patients`, `clinical`, `scheduling`, `prescriptions`, `panic`, `telemedicine`, `notifications`, `administration`, `payments`. Cada módulo contiene:
     - `di/register_dependencies.dart` (registra el repositorio contra `Dio(instanceName: 'authenticated')`),
     - `domain/<feature>_models.dart` (DTOs inmutables `camelCase`, enums/etiquetas en español, constantes de capacidades y `Failure`),
     - `infrastructure/<feature>_repository.dart` (métodos que retornan `Future<AppResult<T>>`),
     - `presentation/{pages,components}/` (`StatefulWidget`s conectados a `serviceLocator<...Repository>()` y a `AuthCubit` / `OrganizationsCubit`).

---

## 2. Enrutamiento (`GoRouter`, Hash URLs y enlaces profundos)

El router vive en `lib/core/router/app_router.dart` y utiliza URLs con `#/...` para operar sobre alojamiento estático en AWS Amplify sin reescrituras complejas.

- **Pre-arranque web (`web/index.html`)**: antes de cargar Flutter, un script ligero redirige:
  - el regreso de Cognito Hosted UI (`?code=` o `?error=` en la raíz) hacia `#/auth/callback`, y
  - enlaces directos sin `#` (por ejemplo `/verificar/<código>` desde el QR de una receta o `/invitaciones/<token>`) hacia `#<ruta><query>`.
- **Rutas públicas (sin sesión)**: `/`, `/splash`, `/forgot-password`, `/reset-password`, `/verify-email`, `/auth/callback`, `/invitaciones/:token`, `/verificar`, `/verificar/:code`.
- **Redirecciones reactivas**: `GoRouterRefreshStream(_authCubit.stream)` dirige automáticamente según el estado de `AuthCubit`:
  - `AuthInitial` / `AuthLoading` → `/splash` (conservando `returnTo`),
  - `PrivacyConsentRequired` → `/privacy-consent`,
  - `OnboardingRequired` → `/onboarding/route-selection` o `/onboarding/accept-invitation?token=...`,
  - `Authenticated` → `/home` (o `returnTo` si existe).
- **Guardas por capacidad en rutas sensibles**: rutas como `/notificaciones`, `/pagos` y `/patients/join-requests` validan las capacidades vigentes de la membresía activa en su propio `redirect` (y de nuevo en la pantalla), redirigiendo a `/home` si no corresponden. Las subrutas de paciente/pagador (`/pagos/resultado`, `/pagos/mock-checkout`, `/mis-pagos`, `/notificaciones/preferencias`) son rutas hermanas o explícitamente exentas para no bloquear a pacientes ni tutores.

---

## 3. Autenticación, refresco de JWT y MFA TOTP (D-02, HU-001a, HU-002d)

- **Dos instancias de `Dio`**: `public` (login, registro, verificación, federado, consulta pública de recetas) y `authenticated` (adjunta `AuthInterceptor`).
- **Almacenamiento seguro**: `SecureTokenStorage` persiste la sesión con `FlutterSecureStorage` serializando escrituras para evitar condiciones de carrera en Web.
- **Google Hosted UI PKCE**: `GoogleSignInService` implementa flujo PKCE (`S256`) y reintento controlado ante `CUENTA_VINCULADA` cuando Cognito vincula identidades por correo verificado (`HU-001a`).
- **`AuthInterceptor` (`lib/core/network/auth_interceptor.dart`)**:
  - Adjunta `Authorization: Bearer <accessToken>` en cada petición autenticada.
  - Ante `401`, ejecuta un único refresco en vuelo (`POST /v1/auth/refresh`), encola peticiones concurrentes y reintenta con el token renovado; si el refresco falla, limpia la sesión y dispara `logoutController`.
  - Ante `403`, inspecciona `problemDetails.code` (RFC 7807):
    - `AVISO_PRIVACIDAD_PENDIENTE` → notifica `privacyPendingController`,
    - `ALTA_INCOMPLETA` → notifica `onboardingPendingController`,
    - `CUENTA_SUSPENDIDA` / `CUENTA_DESACTIVADA` → limpia sesión y cierra acceso,
    - **`MFA_REQUERIDO` (HU-002d, AP-12)**: emite por `mfaRequiredController` **sin borrar la sesión**, permitiendo que `MainLayout` redirija a `/profile/seguridad?required=1` para que el usuario configure TOTP sin ser expulsado.
- **Desafío MFA en login**: si `POST /v1/auth/login` responde `mfaRequired: true` con `challengeName: SOFTWARE_TOKEN_MFA`, la pantalla de inicio de sesión solicita el código de 6 dígitos y completa con `POST /v1/auth/mfa/challenge`.

---

## 4. Organización activa y control por capacidades (D-01, D-03, D-07)

- **Sin encabezado `X-Organization-Id`**: la organización activa se persiste en el backend mediante `GET/PUT /v1/users/me/active-organization` (`OrganizationsCubit`). Todas las rutas operativas incluyen `organizationId` explícitamente en la URL (`/organizations/{o}/...`).
- **El backend conserva la autoridad de autorización**: ocultar botones o entradas en `MainLayout` y `app_router.dart` es únicamente ergonomía de interfaz; cada endpoint vuelve a verificar membresía vigente, capacidades (`AP-17`/`AP-18`), enrollment (`AP-35`) y acceso clínico (`AP-50`/`AP-48`).
- **Sin atajos de gobierno a lo clínico (D-03)**: tener `governanceRole` (`OWNER`/`ADMIN`) nunca habilita pestañas clínicas (`/clinical/my-patients`, `/recetas`, `/interconsultas`), que se controlan estrictamente por `operationalRole == 'DOCTOR'` o por la capacidad explícita (`panicAlerts.manage`, `notifications.read`, `payments.read`, `payments.settings.manage`, `payments.refund`, `dashboard.read`, `audit.read`, `patients.write`).
- **Pacientes y tutores (D-05)**: cuando la cuenta no tiene membresía laboral activa (ni perfil de médico independiente), `MainLayout` muestra la navegación de sujeto (`/home`, `/citas`, `/mis-pagos`, `/directorio`, `/profile`) y `SubjectHome` presenta sus clínicas asociadas, citas y representados.

---

## 5. Sistema de diseño vendoreado (`lib/ui/design_system/`)

- El sistema de diseño está vendoreado directamente en `lib/ui/design_system/` (tokens `UiTheme`, `UiColors`, `UiTypography`, `UiShape`, `UiShell`, `UiGlassSurface`, `UiPressable`, `UiPill`, `UiSheet`, `UiToast`, tipografía `Nunito` y shader `shaders/edge_fade.frag`).
- `lib/ui/clinic_theme.dart` define la base clínica teal y las paletas de acento en modo claro/oscuro; `AppTheme` sincroniza los mismos tokens hacia Material (`AppColors` `ThemeExtension`) y `shadcn_ui` (`ShadApp.router`).
- `MainLayout` utiliza `UiShell`: barra inferior flotante en pantallas estrechas y riel lateral a partir de `kUiShellRailBreakpoint` (840 px), con ancho máximo de contenido de 1100 px.
- Los flujos de escritura que exigen idempotencia generan una clave por intento con `IdempotencyKey.generate()` y la envían en el encabezado `Idempotency-Key`.

---

## 6. Reglas clave de Pagos (Épica 11, D-17, D-18, D-22)

- **Unidades menores enteras**: todos los importes se reciben y formatean desde enteros (`amountMinor`, p. ej. `50000` → `$500.00 MXN`) mediante `formatMoneyMinor` y `parseMajorToMinor` para evitar errores de punto flotante.
- **Cobro directo sin custodia ni CFDI (D-17, D-22)**: el frontend nunca captura ni muestra números de tarjeta ni cuentas bancarias. La pestaña de configuración en `/pagos` informa explícitamente que los fondos van directo a la cuenta conectada de la organización y que la facturación fiscal (CFDI) corresponde a esta.
- **El webhook firmado es la única fuente de verdad (D-18)**:
  - Al iniciar el cobro de una cita `PENDING_PAYMENT` (`SubjectPayAppointmentButton` o `StaffAppointmentPaymentPanel`), el importe siempre lo deriva el servidor y se envía `Idempotency-Key`.
  - La pantalla `/pagos/resultado` ignora cualquier parámetro de estado en la query string de regreso del navegador y realiza polling acotado contra `GET /v1/users/me/payments/{paymentId}` (o pagos de la cita) hasta recibir un estado terminal (`SUCCEEDED`, `FAILED`, `CANCELLED`, `REFUNDED`).
  - Los reembolsos (`POST .../refunds` con `Idempotency-Key` y motivo de 5..500 caracteres) advierten que el pago permanece en `SUCCEEDED` hasta confirmación del webhook del proveedor.
  - Cuando `PAYMENT_PROVIDER=mock` está activo en desarrollo, el flujo abre `/pagos/mock-checkout` con instrucciones claras sin simular confirmación desde el cliente.

---

## 7. Reglas clave de Notificaciones y WhatsApp (Épica 9, D-14, D-15, D-20)

- **Cero PHI en bitácoras y avisos**: la consola organizacional (`/notificaciones`, `notifications.read`) y la línea de tiempo por cita (`AP-103`) muestran únicamente metadatos operativos minimizados (canal `EMAIL`/`WHATSAPP`, plantilla, estado honesto `PENDING|SENDING|SENT|DELIVERED|READ|FAILED|SKIPPED`, intentos y marca temporal), nunca el cuerpo del mensaje, teléfonos crudos ni datos clínicos.
- **Consentimiento explícito de WhatsApp (`AP-104`)**: activar WhatsApp en `/notificaciones/preferencias`, ficha de paciente o representado exige aceptar el consentimiento y contar con contacto verificado; la interfaz maneja de forma guiada los conflictos `409 WHATSAPP_NO_VERIFICADO` y `409 CONSENTIMIENTO_REQUERIDO`.
- **Paginación explícita**: todas las listas paginadas (auditoría, notificaciones, recordatorios, pagos, conciliación, directorio y solicitudes) exponen botones explícitos «Cargar más» usando `nextToken`, sin bucles silenciosos.

---

## 8. Estrategia de pruebas y verificación

Las pruebas viven en `test/` y se ejecutan localmente y en `amplify.yml` (`flutter test --no-pub`):

- **Sistema de diseño (`test/ui/design_system/`)**: 4 suites de widgets y temas (`navigation_test.dart`, `overlays_test.dart`, `theme_test.dart`, `widgets_test.dart`).
- **Módulos de negocio (`test/features/`)**:
  - `administration/administration_models_test.dart` (dashboard, `confirmedPayments`, filtros y registros de auditoría),
  - `auth/mfa_models_test.dart` (modelos TOTP, política organizacional y comportamiento no destructivo de `AuthInterceptor` ante `403 MFA_REQUERIDO`),
  - `notifications/notifications_models_test.dart` y `notifications_repository_test.dart` (preferencias `AP-104`, bitácora `AP-102`, recordatorios `AP-98`, línea de tiempo `AP-103`, códigos `409`),
  - `panic/panic_models_test.dart` (alertas y estados de entrega por destinatario),
  - `patients/directory_models_test.dart` (directorio `HU-008d` y solicitudes de asociación),
  - `payments/payments_models_test.dart` (`formatMoneyMinor`, `parseMajorToMinor`, capacidades `D-03/D-07`, modelos de cobro/reembolso/conciliación y `PaymentSummaryTile`),
  - `telemedicine/telemedicine_models_test.dart` (salas, interconsultas y enlace `whatsappRoutingUrl`).

Al agregar comportamiento nuevo:
1. Mantener `flutter analyze --no-pub` en **0 issues**.
2. Añadir pruebas unitarias/widget de regresión con `flutter_test` y `mocktail` sin depender de servicios AWS reales.
3. No incluir credenciales, tokens, datos reales de pacientes ni secretos en código, documentación ni pruebas.

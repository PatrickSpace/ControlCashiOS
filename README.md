# ControlCash iOS

Aplicación iOS de ControlCash desarrollada con SwiftUI. Usa Firebase
Authentication, Firestore y Firebase Functions.

## Funcionalidades

- Widget de pago rápido, con tarjeta predeterminada por usuario, captura de
  importe, descripción y categoría, fecha local del día y notificación local tras confirmar
  el guardado. Consulta [WIDGET_SETUP.md](WIDGET_SETUP.md) para añadirlo al iPhone.
- Inicio de sesión con Google mediante Firebase Authentication.
- Consulta y edición de cuentas, tarjetas, categorías, presupuestos y
  transacciones.
- Pestaña Consumo con filtros de mes, año y tarjeta, total mensual y categorías
  ordenadas por gasto con su porcentaje. Incluye gastos y compras con tarjeta;
  excluye pagos de tarjeta y transferencias para evitar contar consumos dos veces.
- Pestaña Configuración con CRUD de cuentas, tarjetas, categorías y
  presupuestos, además de reglas de categorías para correos.
- Conexión persistente de Gmail mediante un código de autorización que el
  backend intercambia por un refresh token cifrado.
- Reglas personales para filtrar correos por remitente y asunto y asociarlos a
  una tarjeta o cuenta.
- Reglas personales para asignar categorías por texto; si ninguna coincide, el
  backend usa IA contra las categorías de gasto activas del usuario.
- Vista previa de consumos BBVA y BCP, selección obligatoria de categoría y
  renderizado aislado del HTML del correo antes de importar.
- Importación idempotente: el ID de Gmail se conserva en la transacción para
  evitar duplicados.
- Sincronización automática desde el backend a las 07:00 y 19:00, zona
  `America/Lima`, aunque la aplicación esté cerrada.

## Arquitectura de Gmail

```text
iOS autoriza gmail.readonly y obtiene un serverAuthCode
  -> connectGmail intercambia el código en Firebase Functions
  -> el refresh token queda cifrado únicamente en el backend
  -> iOS solicita vista previa o importación manual
  -> el scheduler procesa Gmail aunque ninguna app esté abierta
```

La conexión de Gmail pertenece al usuario de Firebase, por lo que se comparte
entre web, iOS y el scheduler. El inicio de sesión normal no solicita Gmail; el
permiso se pide solamente al pulsar **Autorizar Gmail** en la pestaña Correos.

## Estructura

```text
ControlCash/
├── Models/       Dominio, reglas y resultados de Gmail
├── Services/     Firestore y callables de Gmail
├── ViewModels/   Estado de autenticación, catálogos, transacciones y Gmail
├── Views/Gmail/  Vista previa, HTML y configuración de reglas
├── Views/        Resto de pantallas SwiftUI
└── Support/      Formateadores y extensiones compartidas
```

Los datos del usuario permanecen en:

```text
users/{uid}/accounts
users/{uid}/cards
users/{uid}/categories
users/{uid}/transactions
users/{uid}/budgets
users/{uid}/gmailFilterRules
users/{uid}/gmailCategoryRules
```

## Configuración requerida

- `ControlCash/GoogleService-Info.plist` del proyecto Firebase correcto.
- Cliente iOS de Google con el bundle ID `boxell.Control-Cash`.
- `GIDServerClientID` con el ID del cliente OAuth web/backend.
- Gmail API habilitada y consentimiento OAuth en producción o con testers.

No se debe agregar ningún client secret ni refresh token al código o al
repositorio. Consulta [GMAIL_SETUP.md](GMAIL_SETUP.md) para el detalle.

## Compilación

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project ControlCash.xcodeproj \
  -scheme ControlCash \
  -sdk iphonesimulator \
  -configuration Debug \
  CODE_SIGNING_ALLOWED=NO \
  -disableAutomaticPackageResolution \
  -onlyUsePackageVersionsFromResolvedFile build
```

La app puede firmarse con un Personal Team porque actualmente no declara el
entitlement de Push Notifications. El backend conserva su soporte de FCM para
una futura compilación firmada con Apple Developer Program.

## Funcionalidad retirada

La creación de transacciones mediante grabaciones de audio fue eliminada. La
app no solicita permiso de micrófono ni llama a `createTransactionFromAudio`.

# ControlCash iOS

Aplicación iOS de ControlCash desarrollada con SwiftUI. Usa Firebase
Authentication, Firestore y Firebase Functions.

## Funcionalidades

- Widget de pago rápido, con tarjeta predeterminada por usuario, captura de
  importe, descripción y categoría, fecha local del día y notificación local tras confirmar
  el guardado. Consulta [WIDGET_SETUP.md](WIDGET_SETUP.md) para añadirlo al iPhone.
- Inicio de sesión con Apple, Google o correo y contraseña mediante Firebase Authentication.
- Eliminación de cuenta con reautenticación desde Configuración y enlaces de privacidad y soporte.
- Consulta y edición de cuentas, tarjetas, categorías, presupuestos y
  transacciones.
- Planificación de ingresos previstos y gastos recurrentes con altas, edición,
  eliminación y activación. Reutiliza `recurringExpenses` y sus nueve frecuencias
  del modelo web; los ingresos previstos se guardan en `monthlyIncomes`.
- Monto para presupuestar: ingresos previstos activos menos gastos recurrentes
  mensualizados activos. Presupuestos muestra ese monto, lo asignado y el saldo
  por asignar; el editor calcula el saldo después del límite propuesto y avisa
  si se excede. El límite y estado de cada presupuesto se aplican a todos los meses, también a los anteriores.
- Inicio muestra ingresos recibidos frente a gastos totales del mes y consumo
  de los presupuestos mensuales activos. Los gastos recurrentes
  cuentan en el total real, pero se excluyen del consumo de presupuestos
  variables porque ya se reservan en Planificación.
- Revisión de gastos sin categoría (incluidas categorías eliminadas) o con
  `gmailCategoryConfidence == "low"` guardado. La revisión manual conserva la
  clasificación original y persiste `gmailCategoryReviewed`. Incluye un filtro
  adicional de gastos no recurrentes sin presupuesto en el mes actual.
- Indicador `isRecurring` editable en transacciones y pagos rápidos. Los
  registros antiguos sin ese campo se leen como `false`, sin migración masiva.
- Etiquetas y filtro por origen de categoría en Transacciones: IA (con confianza
  registrada), Manual y Regla por nombre (con el nombre de la regla). Se usa
  `categorySource` y, para registros anteriores, `gmailCategorySource`.
  Cambiar la categoría registra `manual`; editar otro dato conserva el origen.
  Los metadatos originales de Gmail se conservan. Los registros sin evidencia
  suficiente, incluidas revisiones antiguas ambiguas, muestran Sin información.
- Pestaña Consumo con filtros de mes, año y tarjeta, total mensual y categorías
  ordenadas por gasto con su porcentaje. Incluye gastos y compras con tarjeta;
  excluye pagos de tarjeta y transferencias para evitar contar consumos dos veces.
- Pestaña Configuración con CRUD de cuentas, tarjetas, categorías y
  presupuestos, además de reglas de categorías para correos.
- Conexión persistente de Gmail mediante un código de autorización que el
  backend intercambia por un refresh token cifrado.
- Reglas personales para filtrar correos por remitente y asunto y asociarlos a
  una tarjeta o cuenta.
- Reglas personales para asignar categorías por texto; si ninguna coincide,
  se selecciona la categoría manualmente. La IA externa está desactivada.
- Vista previa de consumos BBVA y BCP, selección obligatoria de categoría y
  renderizado aislado del HTML del correo antes de importar.
- Filtros de vista previa de correos: todos, transacciones sin categoría válida
  y sugerencias originales con `category.source == "ai"` y confianza `low`.
  Incluyen contadores; la selección manual actualiza el filtro sin categoría.
  El filtro solo cambia la lista: la importación conserva todas las transacciones
  preparadas y exige categorías válidas, incluidas las ocultas por el filtro.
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
users/{uid}/recurringExpenses
users/{uid}/monthlyIncomes
users/{uid}/gmailFilterRules
users/{uid}/gmailCategoryRules
```

La planificación usa importes estimados que se repiten mientras estén activos;
no crea transacciones automáticamente. Los cobros y pagos reales se registran
por separado. El prorrateo redondea cada entrada a dos decimales, igual que la
web (`weekly = 52/12`, `biweekly = 26/12`, `semimonthly = 2`, etc.).

Las reglas Firestore existentes permiten las nuevas entradas bajo el usuario
autenticado. No se necesitan nuevos índices ni migraciones. El importador de
Gmail del backend inicializa los nuevos registros con `isRecurring: false`;
ese cambio requiere desplegar la función de importación. iOS también interpreta
la ausencia del campo como `false`, por lo que funciona con el backend anterior.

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

Las compilaciones para dispositivos usan un perfil de Apple Developer Program
con Push Notifications. Para configurar APNs y probar la recepción de avisos
de sincronización de Gmail, consulta [GMAIL_SETUP.md](GMAIL_SETUP.md).

Para ejecutar las pruebas de planificación, consumo y pago rápido, utiliza un
simulador disponible (`xcrun simctl list devices available`):

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project ControlCash.xcodeproj -scheme ControlCash \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO -disableAutomaticPackageResolution \
  -onlyUsePackageVersionsFromResolvedFile test
```

## Funcionalidad retirada

La creación de transacciones mediante grabaciones de audio fue eliminada. La
app no solicita permiso de micrófono ni llama a `createTransactionFromAudio`.

## Presupuestos compartidos entre periodos

El presupuesto es una configuración mensual por categoría, sin mes/año de
vigencia. Cambiar su límite, categoría o estado actualiza todos los periodos;
las transacciones y el consumo conservan sus fechas originales. No hay un
selector de mes/año al configurar el límite.

Los campos antiguos `month` y `year` se ignoran. Si hay copias de distintos
periodos para una categoría, se usa la editada más recientemente (desempate
estable por ID), incluso si está inactiva. Al guardar se sincronizan sus copias
en un lote atómico; al eliminar se eliminan también las copias de esa categoría
para evitar que reaparezca una configuración anterior. No se modifican
transacciones ni se requiere una migración masiva de Firestore.

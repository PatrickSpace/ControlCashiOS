# Widgets de ControlCash

## Presupuestos

Desde la pantalla de inicio del iPhone, mantén pulsado y selecciona
**Editar → Añadir widget → ControlCash**.

- **Resumen de presupuestos** (pequeño o mediano) muestra el límite total,
  cuánto has consumido y el monto disponible o excedido.
- **Consumo por presupuesto** (mediano o grande) muestra el límite, consumo,
  saldo y porcentaje de cada presupuesto. Usa las flechas para ver más
  presupuestos. Toca el resto del widget para abrir Presupuestos en la app.

Ambos usan el mes actual y los mismos cálculos que Presupuestos en la app.
ControlCash guarda los totales en el App Group `group.boxell.Control-Cash`
cuando recibe datos. Abre la app después de instalarla o para sincronizar
movimientos recibidos mientras estaba suspendida. Al cerrar sesión se elimina
la copia compartida de los importes.

Para instalar en un iPhone desde Xcode, los targets `ControlCash` y
`ControlCashWidgets` deben estar firmados con el mismo equipo y tener
habilitado el mismo App Group en **Signing & Capabilities**.

## Pago rápido

### Uso

1. Abre ControlCash e inicia sesión.
2. En **Configuración → Widget de pagos**, elige una tarjeta activa. La selección
   se conserva en este iPhone por usuario, incluyendo su moneda.
3. Pulsa **Activar notificaciones** y acepta el permiso de iOS. Si lo rechazaste,
   el enlace de la misma pantalla abre Ajustes para habilitarlo.
4. Mantén pulsada la pantalla de inicio → **Editar → Añadir widget** →
   **ControlCash → Pago rápido**. Hay tamaños pequeño y mediano.
5. Toca el widget. Escribe importe y descripción, elige una categoría de gasto en el desplegable y pulsa **Registrar pago**.

La tarjeta ya está seleccionada; puede cambiarse antes de registrar. La fecha se
toma al pulsar Registrar, según la zona horaria del iPhone. La categoría es obligatoria
y el desplegable muestra únicamente las categorías de gasto activas.

### Comportamiento de iOS

WidgetKit no admite campos de texto ni teclado en la pantalla de inicio. El widget
abre directamente una pantalla breve de la app mediante `controlcash://quick-payment`.
El importe, la descripción y la categoría se introducen allí. La tarjeta predeterminada se elige
en la app, no en «Editar widget». El widget no muestra datos financieros privados
ni el último pago en la pantalla de inicio.

Firebase y la sesión permanecen en la app. El widget de Pago rápido usa
márgenes de WidgetKit, fondo de contenedor, SF Symbols, tipografía adaptable,
etiquetas VoiceOver y representación tintada.

### Guardado y notificación

- Se crea `users/{uid}/transactions/{UUID}` con `type: expense`,
  `paymentMethod: credit`, tarjeta, moneda, importe, descripción, `categoryId`, fecha y
  `source: ios_widget`. Es un consumo con tarjeta, no un abono de su deuda.
- Una transacción Firestore comprueba que la tarjeta siga activa y tenga la
  moneda elegida, valida que la categoría siga activa y sea de gasto, y crea el
  documento de forma atómica.
- Antes de enviar se conserva la solicitud en UserDefaults, separada por usuario.
  Un reintento, incluso después de cerrar la app, utiliza el mismo UUID y fecha.
  La categoría también se conserva y se muestra en el resumen del pago.
  Un documento ya creado se reconoce sin volver a insertar el gasto.
  Los pagos pendientes de la versión anterior sin categoría pueden reintentarse
  con su ID original para evitar pérdida de datos o duplicados.
- Mientras hay una solicitud pendiente se impide crear otra desde este flujo.
  Si no hay conexión se muestra un error y **Reintentar registro**. No hay
  confirmación de éxito basada únicamente en la caché local de Firestore.
- Solo después de confirmar Firestore se programa la notificación local con
  monto y descripción. Su identificador es estable para la transacción.
- Rechazar notificaciones no impide registrar. La pantalla informa que el pago
  quedó guardado aunque no se pueda enviar la alerta. El modo Concentración,
  los ajustes de avisos y el resumen programado pueden afectar su presentación.
- Si se cambia de cuenta durante una operación, su resultado no se muestra en
  la nueva sesión. La cuenta original conserva su solicitud para comprobarla.

## Cuenta Apple y firma

- **Simulador:** no requiere cuenta Apple ni firma de dispositivo.
- **iPhone personal:** requiere una cuenta Apple gratuita en Xcode (Personal
  Team). La app y la extensión deben estar firmadas con el mismo equipo; usa
  identificadores de bundle disponibles para ese equipo. La firma gratuita
  vence a los 7 días y requiere recompilar/reinstalar.
- **App Store o TestFlight:** requiere Apple Developer Program.
- **Notificaciones locales:** requieren consentimiento del usuario, pero no
  requieren Push Notifications, servidor APNs ni membresía de pago.

El proyecto conserva su mínimo existente de **iOS 26.5**. El nuevo target
`ControlCashWidgets` se incorpora automáticamente al compilar `ControlCash`.

## Verificación

El scheme compartido `ControlCash` incluye `ControlCashTests`. Ejecuta `Cmd+U`
en Xcode con un simulador iOS 26.5. Las pruebas usan guardado y notificaciones
inyectados, sin crear transacciones reales en Firebase.

Casos manuales en un iPhone con sesión:

- Elegir tarjeta, añadir ambos tamaños y abrir desde la pantalla de inicio.
- Registrar un monto con coma decimal y comprobar tarjeta, categoría, fecha y descripción.
- Aceptar notificaciones y comprobar el banner con la app en primer plano.
- Rechazar el permiso y comprobar que el pago igualmente se registre.
- Desconectar internet, registrar, cerrar y abrir; reintentar con conexión y
  verificar que solo exista una transacción.
- Desactivar la tarjeta desde otra sesión antes de registrar y comprobar el error.
- Desactivar o eliminar la categoría antes de registrar y comprobar que permita
  elegir otra conservando la tarjeta seleccionada.
- Probar texto grande, VoiceOver y widgets tintados.

## Referencias de Apple

- [Crear una extensión y limitaciones de entrada](https://developer.apple.com/documentation/widgetkit/creating-a-widget-extension)
- [Enlaces a pantallas específicas](https://developer.apple.com/documentation/widgetkit/linking-to-specific-app-scenes-from-your-widget-or-live-activity)
- [Diseño de widgets](https://developer.apple.com/design/human-interface-guidelines/widgets)
- [Permisos de notificaciones](https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications)
- [Notificaciones locales](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app)
- [Cuenta gratuita y Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account)

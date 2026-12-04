# Configuración de Gmail en iOS

## Google Sign-In y Gmail

1. Usa un `GoogleService-Info.plist` cuyo `PROJECT_ID` sea
   `controlcash-5d66f` y cuyo bundle ID coincida con `boxell.Control-Cash`.
2. Conserva el URL scheme reverso del cliente iOS en el target.
3. Configura `GIDServerClientID` en `Info.plist` con el mismo cliente OAuth web
   definido como `GOOGLE_OAUTH_CLIENT_ID` en Firebase Functions.
4. Habilita Gmail API y publica la pantalla de consentimiento OAuth. En modo
   Testing, Google puede invalidar los refresh tokens y pedir autorización con
   mayor frecuencia.

La app solicita `gmail.readonly` solo desde la pestaña Correos. Google Sign-In
entrega un `serverAuthCode`; `connectGmail` lo intercambia en el backend usando
un redirect URI vacío, verifica que el correo coincida con el usuario de
Firebase y guarda el refresh token cifrado. Ningún secreto de Google se incluye
en la app.

## Notificaciones push

Cada dispositivo se registra al elegir **Correos → Activar notificaciones**.
Al terminar cada sincronización automática de la conexión Gmail, ControlCash
envía el resultado al iPhone o iPad. Tocar el aviso abre Correos.

1. Habilita **Push Notifications** en el App ID `boxell.Control-Cash` del equipo
   de Apple Developer Program y usa un perfil de firma con `aps-environment`.
   Para TestFlight o App Store, exporta con un perfil de distribución regenerado
   con la capacidad habilitada y verifica `aps-environment = production`.
2. En Firebase Console, abre la configuración de Cloud Messaging de la app iOS
   y carga la clave de autenticación APNs del equipo para el entorno correspondiente.
3. Despliega `registerPushDevice`, `unregisterPushDevice` y
   `syncGmailExpensesScheduled`. Prueba el aviso en un dispositivo físico con
   Gmail conectado y la app en segundo plano, también en una ejecución con cero
   gastos nuevos.

La clave privada de APNs se administra fuera del repositorio. Consulta la
[configuración de Firebase Cloud Messaging](https://firebase.google.com/docs/cloud-messaging/ios/get-started).

## Configuración local

`LocalConfig.xcconfig.example` documenta la región de Functions. El archivo
local `LocalConfig.xcconfig` y `GoogleService-Info.plist` están ignorados por
Git. No agregues a estos archivos `GOOGLE_OAUTH_CLIENT_SECRET`,
`GMAIL_TOKEN_ENCRYPTION_KEY` ni `OPENAI_API_KEY`.

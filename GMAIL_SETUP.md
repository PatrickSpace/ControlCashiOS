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

La integración push está deshabilitada en el target iOS para permitir el
firmado con un Personal Team gratuito. No se declara `aps-environment`, no se
solicitan permisos y la app no registra un token FCM. Las Functions del backend
se mantienen disponibles para reactivar esta función cuando el proyecto use un
equipo inscrito en Apple Developer Program.

## Configuración local

`LocalConfig.xcconfig.example` documenta la región de Functions. El archivo
local `LocalConfig.xcconfig` y `GoogleService-Info.plist` están ignorados por
Git. No agregues a estos archivos `GOOGLE_OAUTH_CLIENT_SECRET`,
`GMAIL_TOKEN_ENCRYPTION_KEY` ni `OPENAI_API_KEY`.

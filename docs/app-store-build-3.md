# ControlCash 1.0 (3) — validación del 25 de noviembre de 2026

Se conservaron la interfaz, los modelos, Google, correo/contraseña y el registro
restringido. No hay excepciones para revisión ni fusiones automáticas por correo.

## Implementación

- Botón oficial de Apple, AuthenticationServices, nonce de 32 bytes aleatorios,
  SHA-256 y Firebase. El nombre se conserva cuando Apple ya no lo devuelve.
- Capability y entitlement de Sign in with Apple; grupo de llavero para Firebase.
- Única opción «Eliminar cuenta» en Configuración, confirmación irreversible y
  reautenticación según proveedor. Apple revoca mediante el SDK oficial de Firebase.
- Función `deleteAccount`: UID de la sesión, autenticación de menos de cinco minutos,
  bloqueo de sincronizaciones/escrituras, revocación de Gmail antes de borrar
  credenciales, borrado recursivo y Firebase Auth al final. Permite reintentos.
- Marca técnica `accountDeletions/{uid}`, sin correo ni registros financieros,
  bloqueada para clientes; evita recrear datos mediante tokens antiguos.
- IA externa desactivada para clientes/importación manual/tarea programada.
  Se mantienen reglas, selección manual y datos existentes.
- Privacidad y soporte accesibles desde Configuración y páginas públicas actualizadas.
- App y widget en versión 1.0, compilación 3.

## Verificación realizada

- Xcode: compilación de simulador firmada, 15 pruebas correctas, archivado Release
  y exportación para App Store Connect correctos. IPA y widget: equipo R4DALBQGQZ,
  perfiles de distribución, build 3, `get-task-allow=false`. Firma verificada.
- 78 pruebas Node correctas y ESLint sin errores. Build web correcto (no desplegado).
- En simulador: cierre de sesión, error de contraseña, acceso de una cuenta
  desechable, persistencia tras terminar y abrir la app, apertura de Apple,
  cancelación de Google, cancelación de borrado, reautenticación incorrecta y
  borrado correcto desde Configuración. No se modificaron los datos de la cuenta
  de demostración que estaba iniciada.
- Dos cuentas desechables creadas solo para estas pruebas fueron eliminadas.
  Comprobación remota de Auth, raíz, todas las colecciones de prueba, descendientes
  anidados, conexión Gmail y push; un token anterior recibe 403 al intentar escribir.
  Se retiraron las entradas temporales de la allowlist.
- Endpoint de borrado: peticiones anónimas rechazadas y UID ajeno rechazado.
- Registro no autorizado sigue rechazado tras separar cuentas por proveedor.
  Correo/contraseña autorizado funciona y Gmail sigue desconectado por defecto.
- Revocación de Gmail, fallos y reintentos comprobados con dobles de prueba;
  no se conectó ni revocó un Gmail real para estas pruebas.
- Código sin solicitudes a proveedores de IA; funciones manual y programada
  desplegadas ACTIVE sin enlace al secreto OPENAI_API_KEY. Pruebas de ausencia
  de solicitudes y bindings. No se tocaron secretos existentes.

## Despliegue y preservación de cambios

Las funciones se prepararon desde su fuente publicada y se aplicó exclusivamente
el delta de esta tarea, fuera del checkout. Se actualizaron las 11 funciones
necesarias para borrado/protección de sincronización/IA y posteriormente el hook
`validateRegistrationEmail` para admitir correo del proveedor sin abrir la allowlist.
Las reglas de Firestore publicadas conservaron el acceso por UID y añadieron el
bloqueo por marca de eliminación.

En Vercel se publicó solo `public/privacidad/index.html` y
`public/soporte/index.html`, mediante el commit
`2da405978a1f92a4cb6eb8e58fde2f265cafdff5` de `PatrickSpace/ControlCashFrontWeb`.
Ambas URLs respondieron 200 con el contenido nuevo. No se publicaron los cambios
pendientes de la aplicación web ni los cambios ajenos del backend. El checkout
local conserva sus cambios; no se hizo reset, stash, merge ni commit local.

Configuración remota necesaria para evitar la unión automática de proveedores:
`signIn.allowDuplicateEmails=true`. La allowlist también se mantiene para las
cuentas independientes. No se migra ni fusiona ninguna cuenta existente.

## Configuracion de Apple completada

El 25 de noviembre de 2026 se creo en Apple Developer la clave
`ControlCash Firebase Apple` (`82CH5VGZSB`), habilitada solo para Sign in with
Apple y asociada al App ID principal `boxell.Control-Cash` del equipo
`R4DALBQGQZ`. El archivo privado se descargo fuera del repositorio, en Descargas,
con permisos de lectura/escritura exclusivos del usuario. No se incluyo en Git,
en la app ni en este informe.

Se registro el Services ID `boxell.controlcash.auth`, asociado al mismo App ID,
al dominio `controlcash-5d66f.firebaseapp.com` y a la URL de retorno
`https://controlcash-5d66f.firebaseapp.com/__/auth/handler`.

Se guardaron en el proveedor Apple de Firebase el Services ID, el Team ID, el
Key ID y la clave privada, con el Bundle ID `boxell.Control-Cash`. Una lectura
posterior de la API confirmo los identificadores y la coincidencia criptografica
de la clave guardada con la descargada. Se verifico que siguen activos
`signIn.allowDuplicateEmails=true` y el hook de registro restringido.
No hizo falta modificar ni recompilar la app para esta configuracion remota.

## Validacion nativa de Apple completada

Se inicio sesion en el simulador con un Apple ID real, con las verificaciones
personales completadas por el titular sin compartir contrasenas ni codigos.
Se comprobo la cancelacion sin error y se selecciono «Ocultar mi correo».

La primera solicitud fue rechazada por `registrationAllowlist`, como corresponde.
Tras consultar la direccion privada asignada especificamente a ControlCash,
se autorizo temporalmente esa direccion mediante una entrada normal de la
allowlist. El registro siguio cerrado para las demas direcciones. Se mejoro
el mensaje iOS de acceso restringido para mostrar una explicacion en espanol,
en lugar del codigo tecnico `REGISTRATION_EMAIL_NOT_ALLOWED`.

Se verifico por la API administrativa que se creo un unico UID Apple nuevo,
posterior al inicio de la prueba, separado de las cinco cuentas preexistentes.
El proveedor fue exclusivamente `apple.com` y el correo fue de Apple Private
Relay. La sesion se mantuvo al terminar y volver a abrir la app, sin necesitar
que Apple reenviara el nombre o correo inicial. Gmail no estuvo conectado ni
solicito permisos.

Solo despues de comprobar que el UID era nuevo se crearon fixtures ficticios
bajo esa cuenta, incluidos descendientes anidados. Se ejecuto «Eliminar cuenta»
desde Configuracion y se completo la reautenticacion de Apple. La llamada del
SDK a `revokeToken(withAuthorizationCode:)` termino correctamente antes de
invocar el borrado del backend. La app volvio a la pantalla de acceso.

La verificacion administrativa confirmo la ausencia del usuario en Auth, del
perfil y de todos los fixtures anidados; no habia conexion Gmail. La marca de
eliminacion quedo completada. Las identidades de las cinco cuentas anteriores
se conservaron y se retiro la entrada temporal de la allowlist. No se elimino
el Apple ID: se revoco su autorizacion para ControlCash y se borro unicamente
la cuenta nueva de ControlCash creada para esta prueba.

Con el mensaje corregido volvieron a pasar las 15 pruebas iOS, el archivado
Release y la exportacion App Store Connect de app y widget 1.0 (3). Se verifico
la firma Apple Distribution, el equipo, Sign in with Apple, el grupo de llavero
y `get-task-allow=false` en el IPA actualizado.

El IPA y el archivo Xcode están en `../Builds/1.0-3/` respecto a la carpeta del proyecto.
La compilación 3 se cargo a App Store Connect el 26 de noviembre de 2026,
por indicacion del titular. Xcode confirmo `Upload succeeded` y
`EXPORT SUCCEEDED`. App Store Connect termino de procesar la version 1.0 (3),
con identificador `b252704d-7397-418d-9904-35b1a44552c4`, y mostro el estado
«Falta informacion de exportacion», resuelto posteriormente como se detalla abajo.
No se envio la app a revision. El registro de la carga esta en
`../Builds/1.0-3/upload-2026-11-26.log` respecto a la carpeta del proyecto.
Estos cambios no garantizan aprobacion.

La carga genero avisos no bloqueantes por dSYMs ausentes de los frameworks
precompilados de Firestore/gRPC/OpenSSL. Apple acepto el binario; los avisos
limitan la simbolizacion de fallos dentro de esas dependencias.

## Preparacion final en App Store Connect — 26 de noviembre de 2026

- Se selecciono y guardo la compilacion 1.0 (3), reemplazando la seleccion de la 2.
- Se completo export compliance declarando algoritmos estandar adicionales al
  sistema Apple, por las dependencias Firestore/gRPC/BoringSSL del binario.
  Francia no esta incluida: se confirmo que la disponibilidad existente es
  exclusivamente Peru (1 pais disponible y 174 no disponibles). No se cambiaron
  paises, precios, compatibilidad Mac/Vision Pro ni la liberacion automatica.
  El aviso de exportacion desaparecio y Apple acepto el borrador.
- Se actualizaron la descripcion y las notas de revision para explicar Apple,
  allowlist uniforme, Gmail opcional, eliminacion y ausencia de IA externa.
  Se conservaron las credenciales y los datos de contacto existentes.
- Se revisaron la politica publicada y las 14 categorias de privacidad contra
  los manifiestos incluidos en el archivo Release y la documentacion de Google
  y Firebase. Se conservaron las declaraciones de los SDK, incluidos los tipos
  que GoogleSignIn declara aunque el codigo propio no los solicite directamente.
  No se publico una reduccion de las categorias.
- Se confirmaron las tres capturas de iPhone y las tres de iPad existentes,
  sin reemplazarlas ni eliminarlas.
- El cuestionario de edad existente se reviso completo: sin las capacidades ni
  contenidos sensibles enumerados, resultado 4+, sin cambios pendientes.
- Las advertencias regionales de China y de la UE no impidieron preparar el
  borrador para la disponibilidad actual en Peru. Ampliar los territorios exige
  revisar sus requisitos, incluido Francia para cifrado y DSA para la UE.
- Se pulso exclusivamente «Add for Review», que segun la documentacion oficial
  agrega la version a un borrador sin enviarla. App Store Connect confirmo
  «1.0 Ready for Review» y «Item Ready to Submit», con «1.0 (3)».
  **No se pulso «Submit for Review» ni se envio a Apple Review.**

No se observaron bloqueos pendientes para enviar el borrador actual. El paso
pendiente es la decision del titular de enviarlo. Evidencia visual en
`../Builds/1.0-3/app-store-ready-for-review-2026-11-26.jpg`.

## Documentación oficial consultada

- https://firebase.google.com/docs/auth/ios/apple
- https://firebase.google.com/docs/auth/users
- https://docs.cloud.google.com/identity-platform/docs/link-accounts
- https://firebase.google.com/docs/firestore/manage-data/delete-data
- https://developer.apple.com/documentation/technotes/tn3194-handling-account-deletions-and-revoking-tokens-for-sign-in-with-apple
- https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption
- https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-app/
- https://firebase.google.com/docs/ios/app-store-data-collection
- https://developers.google.com/identity/sign-in/ios/app-privacy

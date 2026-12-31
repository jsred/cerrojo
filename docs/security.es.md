[← Cerrojo](../README.es.md) · [English](security.md)

# Seguridad y límites

Cerrojo es experimental. Tiene firma ad hoc y no cuenta con notarización de Apple ni con una auditoría de seguridad independiente. Probalo primero con una cuenta de prueba.

## Verificar la descarga

Guardá el ZIP y los archivos correspondientes `.zip.sig` y `.zip.sha256` en Descargas. Desde una copia de confianza de este repositorio, ejecutá estos comandos con el nombre del ZIP que descargaste. Se comprueba la firma Ed25519 con la clave pública de `Info.plist`. El último comando comprueba la suma SHA-256.

```sh
archive="$HOME/Downloads/Cerrojo-1.7.0-arm64.zip"
swift Tools/verify.swift "$archive" "$archive.sig"
(cd "$HOME/Downloads" && shasum -a 256 -c "$archive.sha256")
```

## Bitwarden

- La CLI se ejecuta bajo demanda desde `/opt/homebrew/bin/bw`. No se inicia un servicio HTTP. El perfil de Bitwarden reside en `~/Library/Application Support/Cerrojo/Bitwarden` y permanece conectado entre usos hasta cerrar sesión.
- Al crear un elemento, Cerrojo envía el contenido del formulario a la CLI elegida por una tubería anónima. La CLI puede devolver el elemento descifrado al confirmar el guardado.
- La contraseña de desbloqueo viaja a la CLI por una tubería anónima. Cerrojo no guarda la contraseña maestra en disco. La clave de sesión se pasa a la CLI mediante `BW_SESSION` solo en los procesos que la necesitan. Un proceso con privilegios suficientes para inspeccionar memoria o el entorno de otro proceso podría leer esos secretos.
- La CLI de Bitwarden entrega registros descifrados al listar elementos. Un proceso corto filtra esa salida antes de devolver identificadores, tipos, nombres, usuarios, dominios, estado de favorito y referencias a organizaciones y carpetas al panel. Cerrojo consulta los nombres de las organizaciones y carpetas por separado. Al abrir un detalle, Cerrojo pide el elemento por identificador y descarta sus campos cuando volvés a la lista, ocultás el panel o lo bloqueás. Durante la actualización del índice, los atajos de copia de accesos consultan el elemento actual y comprueban sus restricciones. Una vez actualizada la lista, consultan el campo elegido por separado. No hay garantía de borrado físico de todas las copias transitorias en memoria.
- Con Touch ID persistente, Cerrojo guarda los datos de búsqueda de Bitwarden en `cerrojo-bitwarden-index.sealed` dentro del perfil privado. El índice usa AES-GCM con una clave independiente vinculada a la cuenta y a la activación de Touch ID. Excluye contraseñas, notas, semillas TOTP y datos de tarjetas. Al desactivar Touch ID, volver a configurarlo o cerrar sesión, Cerrojo elimina el índice.

## Touch ID

- **Con Touch ID persistente** se guarda la clave de sesión de la CLI cifrada con HPKE en `cerrojo-session.sealed`, dentro del perfil privado de Cerrojo. La clave de descifrado está protegida por el Secure Enclave de esta Mac y las [huellas registradas al activarla](https://developer.apple.com/documentation/security/secaccesscontrolcreateflags/biometrycurrentset). Cualquier huella de ese conjunto puede autorizar el acceso. Aprobá solo solicitudes que hayas iniciado.
- Al ocultar el panel se descarta el índice descifrado. Con Touch ID persistente y el bloqueo predeterminado, Cerrojo descarta la clave en memoria al ocultar el panel o a los cinco minutos del desbloqueo. Si elegís otro plazo, conserva la clave en memoria hasta que se bloquee. La sesión cifrada se conserva en disco. La sesión de la CLI sigue vigente y una copia expuesta de su clave seguiría funcionando hasta que se revoque.
- **Sin guardar la sesión**, con el bloqueo predeterminado, Touch ID solo permite volver durante los cinco minutos posteriores al desbloqueo. Sin biometría, ocultar el panel bloquea la sesión. La suspensión y el bloqueo de pantalla o manual revocan la sesión temporal.

## Elementos fijados y enlaces privados

Al fijar un acceso o una tarjeta, Cerrojo queda abierto cuando cambiás de app. Se ven el título y, para los accesos, el usuario. Cada botón de la tarjeta consulta el elemento al copiar. Cualquiera que use tu Mac puede copiar los datos hasta que cierres la ventana o se bloquee Cerrojo. Se conserva el plazo de bloqueo original. Para finalizar la sesión de inmediato, pulsá el candado.

Los enlaces privados contienen el identificador del elemento y pueden incluir los de la bóveda y la cuenta. Solo quienes tienen acceso al elemento original pueden abrirlo. A los 30 segundos se borra la copia del portapapeles. Los enlaces que pegaste en otros lugares siguen funcionando mientras el destinatario tenga acceso.

## Portapapeles

Las copias se marcan como confidenciales, transitorias y locales. Se limpian a los 30 segundos si el contenido no cambió. Otros programas con acceso al portapapeles podrían conservarlas. Evitá usar un gestor de historial que ignore esas marcas.

## 1Password

La [caché cifrada](1password.es.md#caché-cifrada) y la [sesión manual](1password.es.md#inicio-manual-de-1password) pueden seguir dando acceso a datos aunque bloquees la app de 1Password.

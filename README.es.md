<p align="right"><a href="README.md">English</a> · <strong>Español</strong></p>

<p align="center"><img src="assets/icon.svg" width="88" height="88" alt="Cerrojo"></p>
<h1 align="center">Cerrojo</h1>
<p align="center">Buscá accesos, notas y tarjetas de Bitwarden y 1Password desde la barra de menús de tu Mac.</p>
<p align="center">
  <a href="https://github.com/jsred/cerrojo/releases/latest"><strong>Descargar para macOS</strong></a>
  · Apple Silicon · macOS 14 o posterior · <a href="LICENSE">MIT</a>
</p>

<p align="center"><img src="assets/panel.png" width="490" alt="Accesos ficticios de Bitwarden y 1Password en una sola lista, con el gestor indicado junto a cada resultado."></p>

Presioná **Control + Opción + B**, buscá un elemento y pulsá **⌘I** para verlo. En los inicios de sesión, **Retorno** copia la contraseña. Los favoritos aparecen primero.

**Necesitás Bitwarden.** Si también usás 1Password, [sumalo a la misma búsqueda](#buscar-también-en-1password) después de conectar Bitwarden.

Cerrojo es un cliente independiente hecho con Swift y AppKit.

> [!IMPORTANT]
> Es un proyecto experimental sin auditoría de seguridad independiente. La app tiene firma ad hoc y Apple no la ha notarizado. Revisá el código y los [límites de seguridad](#seguridad-y-límites). Probala primero con una cuenta de prueba.

## Instalación

1. Instalá la CLI oficial de Bitwarden con `brew install bitwarden-cli`. Cerrojo la busca en `/opt/homebrew/bin/bw`.
2. [Descargá el ZIP](https://github.com/jsred/cerrojo/releases/latest) que termina en `-arm64.zip` y el archivo `.zip.sig` correspondiente. [Verificá la descarga](#verificar-la-descarga), descomprimí el ZIP y mové **Cerrojo.app** a Aplicaciones. Si macOS la bloquea, consultá la [guía de Apple](https://support.apple.com/es-es/102445).

## Primera conexión

1. Abrí **Cerrojo** desde Aplicaciones o con **Control + Opción + B** si ya está en ejecución. También podés usar el escudo con candado en la barra de menús.
2. Elegí **Conectar en Terminal…** y seleccioná la región de tu cuenta. Las cuentas de bitwarden.com y bitwarden.eu son independientes.
3. Iniciá sesión localmente mediante la [CLI oficial](https://bitwarden.com/help/cli/). Usá el correo, la contraseña maestra y el segundo factor que solicite Bitwarden. También podés elegir una [clave API personal](https://bitwarden.com/help/personal-api-key/). No compartas contraseñas ni claves en chats ni en reportes de errores.
4. Cuando Terminal confirme la conexión, volvé a abrir el panel. Si hace falta, pulsá **Comprobar conexión**. Si elegiste **Usar Touch ID en esta Mac** al iniciar sesión con correo y contraseña, confirmá con la huella. Una clave API por sí sola no descifra la bóveda.

### Configurar Bitwarden

En **Configuración → Bitwarden** podés comprobar si hay una cuenta conectada, iniciar sesión desde Terminal o cerrar la sesión de Cerrojo. Comprobar la conexión consulta el estado del perfil local sin abrir la bóveda.

**Sincronizar ahora** actualiza solo Bitwarden. Si activás **Sincronizar al desbloquear Cerrojo**, la app también busca cambios cada vez que te autenticás. La opción viene desactivada. Volver a abrir el panel durante una sesión desbloqueada no repite la sincronización. Si falla, Cerrojo intenta mostrar los datos locales y te avisa.

### Desbloquear con Touch ID

Abrí **Configuración → Seguridad → Activar Touch ID…** e ingresá tu contraseña maestra. **Si ya estás en la pantalla de desbloqueo**, marcá **Usar Touch ID en esta Mac** antes de desbloquear con tu contraseña maestra una vez. Por defecto, Cerrojo te pedirá la huella cada vez que abras el panel. También funciona después de reiniciar la app. Si cancelás, la bóveda sigue bloqueada.

Para eliminar la sesión guardada y revocar la clave de la CLI, elegí **Configuración → Seguridad → Desactivar Touch ID y bloquear…**. También podés cerrar sesión. Si cambiás las huellas registradas, Bitwarden invalida la sesión o cambiás de cuenta, vas a necesitar la contraseña de nuevo.

La integración usa un perfil de la CLI separado de la app, la extensión y la configuración predeterminada de la terminal. No hace falta cerrar la aplicación oficial. El desbloqueo biométrico de la extensión y el agente SSH de la app oficial siguen dependiendo de ella.

### Elegir cuándo se bloquea Cerrojo

Abrí **⋯ → Configuración…** o pulsá **⌘,** en el panel. También podés hacer clic derecho en el ícono de la barra de menús. En **Seguridad → Mantener desbloqueado**, elegí **Pedir acceso cada vez** (predeterminado), **5, 15 o 30 minutos**, **1 hora** o **Hasta bloquear la Mac**. Cambiar la opción bloquea la sesión actual. Tu elección se guarda en esta Mac y se aplica desde el próximo desbloqueo.

El plazo cuenta desde que desbloqueás Cerrojo. Ocultar y volver a abrir el panel no lo reinicia. Mientras dure, cualquiera que use tu Mac puede consultar Bitwarden y las copias locales de 1Password sin otra huella. La consulta directa a 1Password conserva sus propios controles. Para bloquear antes, pulsá **⌘L** en Cerrojo o elegí **Bloquear ahora** en el menú del ícono. Bloquear la pantalla, cambiar de usuario, suspender la Mac o salir de Cerrojo siempre bloquea la sesión.

## Buscar también en 1Password

1. Conectá Bitwarden como se indica arriba. Instalá 1Password para Mac. Para instalar su CLI oficial, ejecutá `brew install --cask 1password-cli`.
2. Abrí y desbloqueá 1Password. En **Ajustes → Desarrollador**, [activá la integración con la CLI](https://developer.1password.com/docs/cli/app-integration/). Si tenés varias cuentas, elegí una con `op signin` en Terminal.
3. En **Configuración → 1Password**, marcá **Incluir 1Password**. Pulsá **Cargar 1Password** en esa ventana o en el panel y autorizá la primera carga.

**Abrir Cerrojo y buscar no inicia una consulta a 1Password.** Una vez cargada la lista, podés volver a buscar con la huella de Cerrojo mientras siga vigente la misma sesión. En consulta directa, la fecha junto al botón **Actualizar 1Password** indica la última carga. Usá ese botón si cambiaste de cuenta o modificaste elementos en otro dispositivo. En ese modo, tras reiniciar Cerrojo o cambiar de sesión, volvé a pulsar **Cargar 1Password** para ver la lista completa.

Con la integración de escritorio, al cargar o actualizar la lista, abrir, copiar o crear un elemento, 1Password puede pedirte [autorización independiente](https://www.1password.dev/cli/app-integration-security).

**Todas las bóvedas** reúne los elementos de ambos gestores e indica el origen de cada resultado. Podés filtrar por gestor o bóveda. Las carpetas se aplican solo a Bitwarden. Si 1Password no responde, elegí **Continuar solo con Bitwarden** y reintentá con **⌘R**. Para excluirlo de la búsqueda, desmarcá **Incluir 1Password**.

Cerrojo busca `op` en `/opt/homebrew/bin/op` y `/usr/local/bin/op`. Lista los elementos de la cuenta seleccionada y los consulta por identificador al abrirlos. En el modo predeterminado, la app de 1Password gestiona la autorización y Cerrojo no recibe la sesión. Al ocultar o bloquear el panel se descartan los datos descifrados. Se conserva en memoria una copia cifrada del índice de búsqueda de 1Password, vinculada a la cuenta y sesión de Bitwarden. Incluye títulos, tipos, bóvedas, identificadores, favoritos y, para los accesos, usuarios y dominios. No contiene contraseñas, números de tarjeta ni el contenido de las notas. Esos metadatos pueden seguir apareciendo en Cerrojo aunque bloquees 1Password. Para borrar la copia, desmarcá **Incluir 1Password** o salí de Cerrojo. Bloquear o cerrar sesión en Cerrojo no cierra la sesión de 1Password.

### Elegir cómo acceder a 1Password

Con **Incluir 1Password** activado, entrá en **Configuración → 1Password → Acceso a 1Password**. Si Cerrojo está bloqueado, te pedirá que lo desbloquees para aplicar el cambio.

- **Consulta directa** es el modo inicial. Cerrojo pide a 1Password los datos al abrir o copiar un elemento.
- **Caché cifrada · Todos los elementos** guarda automáticamente los elementos activos de todas las bóvedas accesibles de la cuenta seleccionada, incluso si estás buscando o filtrando una sola bóveda. Requiere **Usar Touch ID en esta Mac**.

Al activar la caché, autorizá la carga en 1Password. Cerrojo descarga los campos por lotes y guarda los datos necesarios para buscarlos. También incorpora los elementos que crees en 1Password desde Cerrojo al confirmar el guardado. Después podés abrir y copiar los datos locales con la huella de Cerrojo, incluso tras reiniciar la app o vencer la sesión de 1Password. Los archivos adjuntos y las semillas de códigos temporales quedan fuera. Para generar códigos TOTP, crear elementos y sincronizar se sigue consultando a 1Password.

**Las copias pueden quedar desactualizadas.** Siguen disponibles si se bloquea 1Password o cambian tus permisos. Podés ver la fecha de la copia en el detalle. Usá **Actualizar 1Password** o **⌘R** para incorporar altas y cambios externos y quitar elementos que ya no figuran en las bóvedas. Si ya usabas la caché por elemento, actualizá una vez para completarla. Abrir el panel por sí solo no inicia otra descarga. Si se cancela o falla la descarga, la caché anterior se conserva. Si la CLI devuelve solo parte de los elementos solicitados, Cerrojo muestra cuántos pudo guardar.

**Vaciar caché** borra las copias de esta Mac hasta la próxima carga. Volver a consulta directa, cambiar entre la app y el inicio manual, desmarcar **Incluir 1Password**, reemplazar o desactivar la sesión persistente de Touch ID y cerrar sesión en Cerrojo también eliminan las copias anteriores. Los originales siguen en 1Password.

Cerrojo cifra el índice local y los campos por separado con AES-GCM en `cerrojo-1password.sealed`, dentro de su perfil privado de Bitwarden. La clave de caché se obtiene con [HPKE de CryptoKit](https://developer.apple.com/documentation/cryptokit/hpke/recipient/exportsecret%28context%3Aoutputbytecount%3A%29) al recuperar la sesión mediante Touch ID. Se descarta al bloquear Cerrojo y nunca se pasa a las CLI. Si elegís mantenerlo desbloqueado, la clave queda en memoria aunque ocultes el panel.

### Inicio manual de 1Password

Si tu cuenta tiene contraseña y Secret Key, podés usar el [inicio manual de 1Password](https://www.1password.dev/cli/sign-in-manually). Instalá la CLI oficial y, con Cerrojo desbloqueado, elegí **Configuración → 1Password → Inicio de sesión → Inicio manual sin huella**. No hace falta cambiar la configuración de la app de 1Password.

1. Confirmá en Terminal y seguí las indicaciones de la CLI. La primera vez te pedirá la dirección de inicio de sesión, el correo, la Secret Key y la contraseña de 1Password.
2. Volvé a abrir Cerrojo antes de cinco minutos y pulsá **Cargar 1Password**. El panel respeta el plazo de bloqueo que elegiste. Podés copiar, ver y crear elementos sin una segunda huella mientras dure la sesión.
3. Tras 30 minutos sin usar la CLI, al salir de Cerrojo o al cambiar la sesión de Bitwarden, usá **Conectar 1Password** para volver a iniciar sesión. Para cambiar de método, elegí **Configuración → 1Password → Inicio de sesión → App de 1Password**.

**Seguridad.** La sesión manual es independiente del bloqueo de la app de 1Password. 1Password recomienda la integración de escritorio porque otros procesos de tu usuario podrían acceder a la sesión manual. La CLI conserva un perfil con datos de la cuenta y la Secret Key en `~/Library/Application Support/Cerrojo/1Password` y gestiona la sesión cifrada en disco. Cerrojo recibe el token por una tubería, lo transfiere cifrado al panel y lo mantiene cifrado en memoria, vinculado a tu cuenta y sesión de Bitwarden. Solo se lo pasa a la CLI al usar 1Password. Desactivar la búsqueda o volver a la app descarta el token en Cerrojo y conserva el perfil de la CLI. Si también querés olvidar la cuenta de ese perfil, usá `OP_BIOMETRIC_UNLOCK_ENABLED=false OP_CONFIG_DIR="$HOME/Library/Application Support/Cerrojo/1Password" op account forget --all`.

## Crear elementos

Con el panel desbloqueado, pulsá **+** o **⌘N**. Elegí el proveedor y el tipo de elemento. Revisá **Guardar en** antes de pulsar **Guardar** o **⌘↩**. Podés elegir tu bóveda personal, una carpeta o una colección compartida de Bitwarden, o una bóveda de 1Password. Elegir 1Password en el formulario consulta sus bóvedas aunque lo hayas excluido de la búsqueda.

Ambos proveedores admiten inicios de sesión, notas seguras, tarjetas e identidades. Para las tarjetas podés elegir la marca y guardar crédito, débito o prepaga en un campo personalizado. En 1Password también podés guardar una contraseña suelta. En Bitwarden podés agregar claves SSH y, si tu cuenta y la CLI lo admiten, cuentas bancarias, licencias de conducir y pasaportes.

**Esc** cancela el formulario. Ocultar el panel o bloquearlo descarta el borrador. Si interrumpís un guardado o no recibís confirmación, revisá la bóveda antes de reintentar para evitar duplicados.

## Buscar y ver elementos

Buscá por título o tipo de elemento, por ejemplo, `nota viaje`. Para los inicios de sesión también podés buscar por usuario o dominio. El menú **Todos los tipos** permite filtrar por categoría. El buscador excluye el contenido de las notas, los números de tarjeta, las contraseñas y los campos personalizados.

Pulsá **Ver** o **⌘I** para abrir el detalle. Usá el ojo para mostrar u ocultar un dato y el botón de copia para copiar ese campo. **Esc** vuelve a los resultados y conserva la selección. Los adjuntos se muestran por nombre. Para abrir los archivos, usá la app del proveedor.

En **Todas las bóvedas**, elegí **Mi bóveda** para ver tus elementos personales o seleccioná una organización. En **Todas las carpetas**, elegí una carpeta personal o compartida. Las subcarpetas aparecen con su ruta completa, por ejemplo, `Equipo/Apps`. Cada carpeta muestra solo los elementos que contiene directamente.

Al cambiar de bóveda se conserva el texto de búsqueda y se vuelve a **Todas las carpetas**. Al sincronizar, se mantiene la selección si sigue disponible. Al ocultar o bloquear el panel, se borra la selección.

| Acción | Atajo |
| --- | --- |
| Mostrar u ocultar el panel | ⌃⌥B |
| Buscar por nombre, tipo, usuario o dominio | Escribí en el buscador |
| Crear un elemento y guardarlo | ⌘N y luego ⌘↩ |
| Cambiar de resultado | ↑ o ↓ |
| Ver el detalle de cualquier elemento | ⌘I |
| Copiar la contraseña de un inicio de sesión o abrir otro tipo de elemento | ↩ o doble clic |
| Copiar usuario | ⌘↩ |
| Copiar código TOTP si está configurado y tu plan lo admite | ⌥↩ |
| Generar y copiar una contraseña de 24 caracteres | ⌘G o menú de opciones |
| Sincronizar Bitwarden y actualizar los elementos de 1Password si está activo | ⌘R o flechas circulares |
| Abrir Configuración | ⌘, |
| Ocultar el panel | Esc |
| Bloquear y descartar la sesión en memoria | ⌘L |
| Desconectar la cuenta del perfil de Cerrojo | Configuración → Bitwarden → Cerrar sesión de Cerrojo… |

Los atajos locales requieren que el panel esté activo. El generador copia una contraseña y no modifica la bóveda. Guardala donde corresponda antes de que se borre. Los elementos de Bitwarden que requieren volver a ingresar la contraseña maestra quedan fuera del buscador. Usá el cliente oficial para esos elementos y para editar elementos, usar passkeys o completar formularios.

## Seguridad y límites

- La CLI se ejecuta bajo demanda desde `/opt/homebrew/bin/bw`. No se inicia un servicio HTTP. El perfil de Bitwarden reside en `~/Library/Application Support/Cerrojo/Bitwarden` y permanece conectado entre usos hasta cerrar sesión.
- Al crear un elemento, Cerrojo envía el contenido del formulario a la CLI elegida por una tubería anónima. La CLI puede devolver el elemento descifrado al confirmar el guardado.
- La contraseña de desbloqueo viaja a la CLI por una tubería anónima. Cerrojo no guarda la contraseña maestra en disco. La clave de sesión se pasa a la CLI mediante `BW_SESSION` solo en los procesos que la necesitan. Un proceso con privilegios suficientes para inspeccionar memoria o el entorno de otro proceso podría leer esos secretos.
- La CLI de Bitwarden entrega registros descifrados al listar elementos. Un proceso corto filtra esa salida antes de devolver identificadores, tipos, nombres, usuarios, dominios, estado de favorito y referencias a organizaciones y carpetas al panel. Cerrojo consulta los nombres de las organizaciones y carpetas por separado. Al abrir un detalle, Cerrojo pide el elemento por identificador y descarta sus campos cuando volvés a la lista, ocultás el panel o lo bloqueás. Los atajos de copia de los inicios de sesión consultan el campo elegido por separado. No hay garantía de borrado físico de todas las copias transitorias en memoria.
- **Con Touch ID persistente** se guarda la clave de sesión de la CLI cifrada con HPKE en `cerrojo-session.sealed`, dentro del perfil privado de Cerrojo. La clave de descifrado está protegida por el Secure Enclave de esta Mac y las [huellas registradas al activarla](https://developer.apple.com/documentation/security/secaccesscontrolcreateflags/biometrycurrentset). Cualquier huella de ese conjunto puede autorizar el acceso. Aprobá solo solicitudes que hayas iniciado.
- Al ocultar el panel se descarta el índice descifrado. Con Touch ID persistente y el bloqueo predeterminado, Cerrojo descarta la clave en memoria al ocultar el panel o a los cinco minutos del desbloqueo. Si elegís otro plazo, conserva la clave en memoria hasta que se bloquee. La sesión cifrada se conserva en disco. La sesión de la CLI sigue vigente y una copia expuesta de su clave seguiría funcionando hasta que se revoque.
- **Sin guardar la sesión**, con el bloqueo predeterminado, Touch ID solo permite volver durante los cinco minutos posteriores al desbloqueo. Sin biometría, ocultar el panel bloquea la sesión. La suspensión y el bloqueo de pantalla o manual revocan la sesión temporal.
- Las copias se marcan como confidenciales, transitorias y locales. Se limpian a los 30 segundos si el contenido no cambió. Otros programas con acceso al portapapeles podrían conservarlas. Evitá usar un gestor de historial que ignore esas marcas.
- Elegí **Configuración → General → Abrir al iniciar sesión** para que Cerrojo se inicie en la barra de menús cuando ingreses a tu Mac. Si macOS requiere aprobación, volvé a elegir la opción para abrir Ajustes del Sistema.

## Actualizaciones

Cerrojo consulta la última versión estable en GitHub al iniciar si pasaron 24 horas desde la última comprobación y luego una vez al día. Descarga el ZIP y verifica la firma Ed25519 con la clave pública incluida en la app antes de extraerlo. Comprueba la identidad, la versión, la compilación y la firma de código de la app. Si la carpeta de instalación permite escribir, Cerrojo reemplaza la app y se reinicia cuando está bloqueado, con las ventanas cerradas y sin copias pendientes en el portapapeles.

En **Configuración → General** podés desactivar **Instalar actualizaciones automáticamente** o pulsar **Buscar actualizaciones**. Si hay una versión lista, podés elegir **Instalar y reiniciar**. **Ver repositorio en GitHub** es un acceso opcional al código del proyecto. Al abrirlo se bloquea Cerrojo.

## Verificar la descarga

Guardá el ZIP y los archivos correspondientes `.zip.sig` y `.zip.sha256` en Descargas. Desde una copia de confianza de este repositorio, ejecutá estos comandos con el nombre del ZIP que descargaste. Se comprueba la firma Ed25519 con la clave pública de `Info.plist`. El segundo comando comprueba la suma SHA-256.

```sh
archive="$HOME/Downloads/Cerrojo-1.5.0-arm64.zip"
swift Tools/verify.swift "$archive" "$archive.sig"
(cd "$HOME/Downloads" && shasum -a 256 -c "$archive.sha256")
```

## Desarrollar

Con las herramientas de línea de comandos de Xcode y Homebrew instalados, ejecutá desde esta carpeta

```sh
brew install bitwarden-cli
./test.sh
./build.sh
open build/Cerrojo.app --args --welcome
```

Las pruebas de creación, búsqueda y copia simulan las CLI de Bitwarden y 1Password y usan un portapapeles aislado. La prueba de la CLI oficial de Bitwarden usa un perfil temporal vacío. El comando de compilación genera `build/Cerrojo.app`. [GitHub Actions](https://github.com/jsred/cerrojo/actions/workflows/ci.yml) compila la app y mide la cobertura de las pruebas en macOS. Para preparar un ZIP local, ejecutá `./release.sh prepare`. Las herramientas de Sparkle se usan únicamente para firmar las publicaciones.

[Licencia MIT](LICENSE) · Otros proyectos del autor [Compás](https://github.com/jsred/compas) y [Minuto](https://github.com/jsred/minuto).

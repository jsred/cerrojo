[← Cerrojo](../README.es.md) · [English](1password.md)

# 1Password

[Conexión](#conectar-la-app-de-1password) · [Consulta directa y caché](#elegir-cómo-acceder-a-1password) · [Inicio manual](#inicio-manual-de-1password)

## Conectar la app de 1Password

1. [Conectá Bitwarden](../README.es.md#instalación). Instalá 1Password para Mac. Para instalar su CLI oficial, ejecutá `brew install --cask 1password-cli`.
2. Abrí y desbloqueá 1Password. En **Ajustes → Desarrollador**, [activá la integración con la CLI](https://developer.1password.com/docs/cli/app-integration/). Si tenés varias cuentas, elegí una con `op signin` en Terminal.
3. En **Configuración → 1Password**, marcá **Incluir 1Password**. Pulsá **Cargar 1Password** en esa ventana o en el panel y autorizá la primera carga.

**Abrir Cerrojo y buscar no inicia una consulta a 1Password.** Una vez cargada la lista, podés volver a buscar con la huella de Cerrojo mientras siga vigente la misma sesión. En consulta directa, la fecha junto al botón **Actualizar 1Password** indica la última carga. Usá ese botón si cambiaste de cuenta o modificaste elementos en otro dispositivo. En ese modo, tras reiniciar Cerrojo o cambiar de sesión, volvé a pulsar **Cargar 1Password** para ver la lista completa.

Con la integración de escritorio, al cargar o actualizar la lista, abrir, copiar o crear un elemento, 1Password puede pedirte [autorización independiente](https://www.1password.dev/cli/app-integration-security).

## Buscar en ambos gestores

**Todas las bóvedas** reúne los elementos de ambos gestores e indica el origen de cada resultado. Podés filtrar por gestor o bóveda. Las carpetas se aplican solo a Bitwarden. Si 1Password no responde, elegí **Continuar solo con Bitwarden** y reintentá con **⌘R**. Para excluirlo de la búsqueda, desmarcá **Incluir 1Password**.

### Índice de búsqueda

Cerrojo busca `op` en `/opt/homebrew/bin/op` y `/usr/local/bin/op`. Lista los elementos de la cuenta seleccionada y los consulta por identificador al abrirlos. En el modo predeterminado, la app de 1Password gestiona la autorización y Cerrojo no recibe la sesión. Al ocultar o bloquear el panel se descartan los datos descifrados. Se conserva en memoria una copia cifrada del índice de búsqueda de 1Password, vinculada a la cuenta y sesión de Bitwarden. Incluye títulos, tipos, bóvedas, identificadores, favoritos y, para los accesos, usuarios y dominios. No contiene contraseñas, números de tarjeta ni el contenido de las notas. Esos metadatos pueden seguir apareciendo en Cerrojo aunque bloquees 1Password. Para borrar la copia, desmarcá **Incluir 1Password** o salí de Cerrojo. Bloquear o cerrar sesión en Cerrojo no cierra la sesión de 1Password.

## Elegir cómo acceder a 1Password

Con **Incluir 1Password** activado, entrá en **Configuración → 1Password → Acceso a 1Password**. Si Cerrojo está bloqueado, te pedirá que lo desbloquees para aplicar el cambio.

- **Consulta directa** es el modo inicial. Cerrojo pide a 1Password los datos al abrir o copiar un elemento.
- **Caché cifrada · Todos los elementos** guarda automáticamente los elementos activos de todas las bóvedas accesibles de la cuenta seleccionada, incluso si estás buscando o filtrando una sola bóveda. Requiere **Usar Touch ID en esta Mac**.

### Caché cifrada

Al activar la caché, autorizá la carga en 1Password. Cerrojo descarga los campos por lotes y guarda los datos necesarios para buscarlos. También incorpora los elementos que crees en 1Password desde Cerrojo al confirmar el guardado. Después podés abrir y copiar los datos locales con la huella de Cerrojo, incluso tras reiniciar la app o vencer la sesión de 1Password. Los archivos adjuntos y las semillas de códigos temporales quedan fuera. Para generar códigos TOTP, crear elementos y sincronizar se sigue consultando a 1Password.

**Las copias pueden quedar desactualizadas.** Siguen disponibles si se bloquea 1Password o cambian tus permisos. Podés ver la fecha de la copia en el detalle. Usá **Actualizar 1Password** o **⌘R** para incorporar altas y cambios externos y quitar elementos que ya no figuran en las bóvedas. Si ya usabas la caché por elemento, actualizá una vez para completarla. Abrir el panel por sí solo no inicia otra descarga. Si se cancela o falla la descarga, la caché anterior se conserva. Si la CLI devuelve solo parte de los elementos solicitados, Cerrojo muestra cuántos pudo guardar.

**Vaciar caché** borra las copias de esta Mac hasta la próxima carga. Volver a consulta directa, cambiar entre la app y el inicio manual, desmarcar **Incluir 1Password**, reemplazar o desactivar la sesión persistente de Touch ID y cerrar sesión en Cerrojo también eliminan las copias anteriores. Los originales siguen en 1Password.

Cerrojo cifra el índice local y los campos por separado con AES-GCM en `cerrojo-1password.sealed`, dentro de su perfil privado de Bitwarden. La clave de caché se obtiene con [HPKE de CryptoKit](https://developer.apple.com/documentation/cryptokit/hpke/recipient/exportsecret%28context%3Aoutputbytecount%3A%29) al recuperar la sesión mediante Touch ID. Se descarta al bloquear Cerrojo y nunca se pasa a las CLI. Si elegís mantenerlo desbloqueado, la clave queda en memoria aunque ocultes el panel.

## Inicio manual de 1Password

Si tu cuenta tiene contraseña y Secret Key, podés usar el [inicio manual de 1Password](https://www.1password.dev/cli/sign-in-manually). Instalá la CLI oficial y, con Cerrojo desbloqueado, elegí **Configuración → 1Password → Inicio de sesión → Inicio manual sin huella**. No hace falta cambiar la configuración de la app de 1Password.

1. Confirmá en Terminal y seguí las indicaciones de la CLI. La primera vez te pedirá la dirección de inicio de sesión, el correo, la Secret Key y la contraseña de 1Password.
2. Volvé a abrir Cerrojo antes de cinco minutos y pulsá **Cargar 1Password**. El panel respeta el plazo de bloqueo que elegiste. Podés copiar, ver y crear elementos sin una segunda huella mientras dure la sesión.
3. Tras 30 minutos sin usar la CLI, al salir de Cerrojo o al cambiar la sesión de Bitwarden, usá **Conectar 1Password** para volver a iniciar sesión. Para cambiar de método, elegí **Configuración → 1Password → Inicio de sesión → App de 1Password**.

**Seguridad.** La sesión manual es independiente del bloqueo de la app de 1Password. 1Password recomienda la integración de escritorio porque otros procesos de tu usuario podrían acceder a la sesión manual. La CLI conserva un perfil con datos de la cuenta y la Secret Key en `~/Library/Application Support/Cerrojo/1Password` y gestiona la sesión cifrada en disco. Cerrojo recibe el token por una tubería, lo transfiere cifrado al panel y lo mantiene cifrado en memoria, vinculado a tu cuenta y sesión de Bitwarden. Solo se lo pasa a la CLI al usar 1Password. Desactivar la búsqueda o volver a la app descarta el token en Cerrojo y conserva el perfil de la CLI. Si también querés olvidar la cuenta de ese perfil, usá `OP_BIOMETRIC_UNLOCK_ENABLED=false OP_CONFIG_DIR="$HOME/Library/Application Support/Cerrojo/1Password" op account forget --all`.

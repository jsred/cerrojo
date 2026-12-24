<p align="right"><a href="README.md">English</a> · <strong>Español</strong></p>

<p align="center"><img src="assets/icon.svg" width="88" height="88" alt="Cerrojo"></p>
<h1 align="center">Cerrojo</h1>
<p align="center">Buscá accesos de Bitwarden y 1Password desde la barra de menús de tu Mac.</p>
<p align="center">
  <a href="https://github.com/jsred/cerrojo/releases/latest"><strong>Descargar para macOS</strong></a>
  · Apple Silicon · macOS 14 o posterior · <a href="LICENSE">MIT</a>
</p>

<p align="center"><img src="assets/panel.png" width="490" alt="Accesos ficticios de Bitwarden y 1Password en una sola lista, con el gestor indicado junto a cada resultado."></p>

Presioná **Control + Opción + B**, escribí parte del nombre, usuario o dominio y pulsá **Retorno** para copiar la contraseña. Los favoritos aparecen primero.

**Necesitás Bitwarden.** Si también usás 1Password, [sumalo a la misma búsqueda](#buscar-también-en-1password) después de conectar Bitwarden.

Cerrojo es un cliente independiente de solo lectura, hecho con Swift y AppKit.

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

### Desbloquear con Touch ID

**Si ya estás conectado**, marcá **Usar Touch ID en esta Mac** antes de desbloquear con tu contraseña maestra una vez. La próxima vez que abras el panel, Cerrojo te pedirá la huella. También funciona después de reiniciar la app. Si cancelás, la bóveda sigue bloqueada.

Para eliminar la sesión guardada y revocar la clave de la CLI, elegí **⋯ → Desactivar Touch ID y bloquear**. También podés cerrar sesión. Si cambiás las huellas registradas, Bitwarden invalida la sesión o cambiás de cuenta, vas a necesitar la contraseña de nuevo.

La integración usa un perfil de la CLI separado de la app, la extensión y la configuración predeterminada de la terminal. No hace falta cerrar la aplicación oficial. El desbloqueo biométrico de la extensión y el agente SSH de la app oficial siguen dependiendo de ella.

## Buscar también en 1Password

1. Conectá Bitwarden como se indica arriba. Instalá 1Password para Mac. Para instalar su CLI oficial, ejecutá `brew install --cask 1password-cli`.
2. Abrí y desbloqueá 1Password. En **Ajustes → Desarrollador**, [activá la integración con la CLI](https://developer.1password.com/docs/cli/app-integration/). Si tenés varias cuentas, elegí una con `op signin` en Terminal.
3. En Cerrojo, activá **⋯ → Incluir 1Password**. Al desbloquear Bitwarden, autorizá la consulta en 1Password cuando te lo pida. Cerrojo recuerda la opción.

**Todas las bóvedas** reúne los accesos de ambos gestores e indica el origen de cada resultado. Podés filtrar por gestor o bóveda. Las carpetas se aplican solo a Bitwarden. Si 1Password no responde, elegí **Continuar solo con Bitwarden** y reintentá con **⌘R**. Para dejar de consultarlo, desmarcá **Incluir 1Password**.

Cerrojo busca `op` en `/opt/homebrew/bin/op` y `/usr/local/bin/op`. Solo lista elementos de tipo *Login* de la cuenta seleccionada y consulta el campo elegido por identificador al copiar. La app de 1Password gestiona la autorización. Cerrojo no guarda su contraseña ni su sesión. Ocultar o bloquear Cerrojo descarta el índice de ambos gestores. Bloquear o cerrar sesión en Cerrojo no cierra la sesión de 1Password.

## Uso

En **Todas las bóvedas**, elegí **Mi bóveda** para ver tus accesos personales o seleccioná una organización. En **Todas las carpetas**, elegí una carpeta personal o compartida. Las subcarpetas aparecen con su ruta completa, por ejemplo, `Equipo/Apps`. Cada carpeta muestra solo los accesos que contiene directamente.

Al cambiar de bóveda se conserva el texto de búsqueda y se vuelve a **Todas las carpetas**. Al sincronizar, se mantiene la selección si sigue disponible. Al ocultar o bloquear el panel, se borra la selección.

| Acción | Atajo |
| --- | --- |
| Mostrar u ocultar el panel | ⌃⌥B |
| Buscar por nombre, usuario o dominio | Escribí en el buscador |
| Cambiar de resultado | ↑ o ↓ |
| Copiar contraseña | ↩ o doble clic |
| Copiar usuario | ⌘↩ |
| Copiar código TOTP si está configurado y tu plan lo admite | ⌥↩ |
| Generar y copiar una contraseña de 24 caracteres | ⌘G o menú de opciones |
| Sincronizar Bitwarden y actualizar los accesos de 1Password si está activo | ⌘R o flechas circulares |
| Ocultar el panel | Esc |
| Bloquear y descartar la sesión en memoria | ⌘L |
| Desconectar la cuenta del perfil de Cerrojo | Menú de opciones → Cerrar sesión de Cerrojo… |

Los atajos locales requieren que el panel esté activo. El generador copia una contraseña y no modifica la bóveda. Guardala donde corresponda antes de que se borre. Los accesos que requieren volver a ingresar la contraseña maestra quedan fuera del buscador. Usá el cliente oficial para esos accesos y para crear o editar elementos, usar passkeys o completar formularios.

## Seguridad y límites

- La CLI se ejecuta bajo demanda desde `/opt/homebrew/bin/bw`. No se inicia un servicio HTTP. El perfil de Bitwarden reside en `~/Library/Application Support/Cerrojo/Bitwarden` y permanece conectado entre usos hasta cerrar sesión.
- La contraseña de desbloqueo viaja a la CLI por una tubería anónima. Cerrojo no guarda la contraseña maestra en disco. La clave de sesión se pasa a la CLI mediante `BW_SESSION` solo en los procesos que la necesitan. Un proceso con privilegios suficientes para inspeccionar memoria o el entorno de otro proceso podría leer esos secretos.
- La CLI de Bitwarden entrega registros descifrados al listar accesos. Un proceso corto filtra esa salida antes de devolver identificadores, nombres, usuarios, dominios, estado de favorito y referencias a organizaciones y carpetas al panel. Cerrojo consulta los nombres de las organizaciones y carpetas por separado. La contraseña y el TOTP se consultan por identificador para copiar. No hay garantía de borrado físico de todas las copias transitorias en memoria.
- **Con Touch ID persistente** se guarda la clave de sesión de la CLI cifrada con HPKE en `cerrojo-session.sealed`, dentro del perfil privado de Cerrojo. La clave de descifrado está protegida por el Secure Enclave de esta Mac y las [huellas registradas al activarla](https://developer.apple.com/documentation/security/secaccesscontrolcreateflags/biometrycurrentset). Cualquier huella de ese conjunto puede autorizar el acceso. Aprobá solo solicitudes que hayas iniciado.
- Al ocultar el panel se descarta el índice. Con la opción activada también se descarta la clave en memoria. Tras cinco minutos, al bloquear la pantalla, suspender la Mac o pulsar ⌘L, Cerrojo se bloquea y conserva la sesión cifrada. La sesión de la CLI sigue vigente y una copia expuesta de su clave seguiría funcionando hasta que se revoque.
- **Sin guardar la sesión**, Touch ID solo permite volver durante los cinco minutos posteriores al desbloqueo. Sin biometría, ocultar el panel bloquea la sesión. La suspensión y el bloqueo de pantalla o manual revocan la sesión temporal.
- Las copias se marcan como confidenciales, transitorias y locales. Se limpian a los 30 segundos si el contenido no cambió. Otros programas con acceso al portapapeles podrían conservarlas. Evitá usar un gestor de historial que ignore esas marcas.
- Hacé clic derecho en el ícono de la barra de menús y elegí **Abrir al iniciar sesión** para que Cerrojo se inicie en la barra de menús cuando ingreses a tu Mac. Si macOS requiere aprobación, volvé a elegir la opción para abrir Ajustes del Sistema.
- **Ver última versión en GitHub…** bloquea la bóveda y abre la página de descargas en el navegador. Las actualizaciones se instalan manualmente.

## Verificar la descarga

Guardá el ZIP y los archivos correspondientes `.zip.sig` y `.zip.sha256` en Descargas. Desde una copia de confianza de este repositorio, ejecutá estos comandos con el nombre del ZIP que descargaste. Se comprueba la firma Ed25519 con la clave pública de `Info.plist`. El segundo comando comprueba la suma SHA-256.

```sh
archive="$HOME/Downloads/Cerrojo-1.3.0-arm64.zip"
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

Las pruebas de búsqueda y copia simulan las CLI de Bitwarden y 1Password y usan un portapapeles aislado. La prueba de la CLI oficial de Bitwarden usa un perfil temporal vacío. El comando de compilación genera `build/Cerrojo.app`. [GitHub Actions](https://github.com/jsred/cerrojo/actions/workflows/ci.yml) compila la app y mide la cobertura de las pruebas en macOS. Para preparar un ZIP local, ejecutá `./release.sh prepare`. Las herramientas de Sparkle se usan únicamente para firmar las publicaciones.

[Licencia MIT](LICENSE) · Otros proyectos del autor [Compás](https://github.com/jsred/compas) y [Minuto](https://github.com/jsred/minuto).

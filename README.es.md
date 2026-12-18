<p align="right"><a href="README.md">English</a> · <strong>Español</strong></p>

<p align="center"><img src="assets/icon.svg" width="88" height="88" alt="Cerrojo"></p>
<h1 align="center">Cerrojo</h1>
<p align="center">Buscá un acceso de Bitwarden y copiá la contraseña desde la barra de menús de tu Mac.</p>
<p align="center">
  <a href="https://github.com/jsred/cerrojo/releases/latest"><strong>Descargar para macOS</strong></a>
  · Apple Silicon · macOS 14 o posterior · <a href="LICENSE">MIT</a>
</p>

<p align="center"><img src="assets/panel.png" width="490" alt="Buscador con dos accesos ficticios y botones para copiar usuario, contraseña o TOTP."></p>

Presioná **Control + Opción + B**, escribí parte del nombre, usuario o dominio y pulsá **Retorno** para copiar la contraseña. Los favoritos aparecen primero.

Cerrojo es un cliente independiente de solo lectura, hecho con Swift y AppKit.

> [!IMPORTANT]
> Es un proyecto experimental sin auditoría de seguridad independiente. La app tiene firma ad hoc y Apple no la ha notarizado. Revisá el código y los [límites de seguridad](#seguridad-y-límites). Probala primero con una cuenta de prueba.

## Instalación

1. Instalá la CLI oficial con `brew install bitwarden-cli`. Cerrojo la busca en `/opt/homebrew/bin/bw`.
2. [Descargá el ZIP](https://github.com/jsred/cerrojo/releases/latest) que termina en `-arm64.zip` y el archivo `.zip.sig` correspondiente. [Verificá la descarga](#verificar-la-descarga), descomprimí el ZIP y mové **Cerrojo.app** a Aplicaciones. Si macOS la bloquea, consultá la [guía de Apple](https://support.apple.com/es-es/102445).

## Primera conexión

1. Abrí **Cerrojo** desde Aplicaciones o con **Control + Opción + B** si ya está en ejecución. También podés usar el escudo con candado en la barra de menús.
2. Elegí **Conectar en Terminal…** y seleccioná la región de tu cuenta. Las cuentas de bitwarden.com y bitwarden.eu son independientes.
3. Iniciá sesión localmente mediante la [CLI oficial](https://bitwarden.com/help/cli/). Usá el correo, la contraseña maestra y el segundo factor que solicite Bitwarden. También podés elegir una [clave API personal](https://bitwarden.com/help/personal-api-key/). No compartas contraseñas ni claves en chats ni en reportes de errores.
4. Cuando Terminal confirme la conexión, volvé a abrir el panel. Si hace falta, pulsá **Comprobar conexión**. Ingresá la contraseña maestra en el campo protegido para desbloquear la bóveda. La clave API por sí sola no la descifra.

La integración usa un perfil de la CLI separado de la app, la extensión y la configuración predeterminada de la terminal. No hace falta cerrar la aplicación oficial. El desbloqueo biométrico de la extensión y el agente SSH de la app oficial siguen dependiendo de ella.

## Uso

| Acción | Atajo |
| --- | --- |
| Mostrar u ocultar el panel | ⌃⌥B |
| Buscar por nombre, usuario o dominio | Escribí en el buscador |
| Cambiar de resultado | ↑ o ↓ |
| Copiar contraseña | ↩ o doble clic |
| Copiar usuario | ⌘↩ |
| Copiar código TOTP si está configurado y tu plan lo admite | ⌥↩ |
| Generar y copiar una contraseña de 24 caracteres | ⌘G o menú de opciones |
| Sincronizar la copia local con Bitwarden | ⌘R o flechas circulares |
| Ocultar el panel | Esc |
| Bloquear y descartar la sesión en memoria | ⌘L |
| Desconectar la cuenta del perfil de Cerrojo | Menú de opciones → Cerrar sesión de Cerrojo… |

Los atajos locales requieren que el panel esté activo. El generador copia una contraseña y no modifica la bóveda. Guardala donde corresponda antes de que se borre. Los accesos que requieren volver a ingresar la contraseña maestra quedan fuera del buscador. Usá el cliente oficial para esos accesos y para crear o editar elementos, usar passkeys o completar formularios.

## Seguridad y límites

- La CLI se ejecuta bajo demanda desde `/opt/homebrew/bin/bw`. No se inicia un servicio HTTP. El perfil de Bitwarden reside en `~/Library/Application Support/Cerrojo/Bitwarden` y permanece conectado entre usos hasta cerrar sesión.
- La contraseña de desbloqueo viaja a la CLI por una tubería anónima. Cerrojo no guarda la contraseña maestra en disco. La sesión temporal queda en memoria y se pasa a la CLI mediante `BW_SESSION` solo en los procesos que la necesitan. Un proceso con privilegios suficientes para inspeccionar memoria o el entorno de otro proceso podría leer esos secretos.
- La CLI entrega registros descifrados al listar accesos. Un proceso corto filtra esa salida antes de devolver identificadores, nombres, usuarios, dominios y estado de favorito al panel. La contraseña y el TOTP se consultan por identificador para copiar. No hay garantía de borrado físico de todas las copias transitorias en memoria.
- Al ocultar el panel se descarta el índice. Touch ID permite volver a la sesión en memoria dentro de los cinco minutos posteriores al desbloqueo inicial. Sin Touch ID disponible, ocultar el panel descarta la sesión. La suspensión, el bloqueo de pantalla y el bloqueo manual también la descartan. El botón de bloqueo es la forma inmediata de terminar el acceso.
- Las copias se marcan como confidenciales, transitorias y locales. Se limpian a los 30 segundos si el contenido no cambió. Otros programas con acceso al portapapeles podrían conservarlas. Evitá usar un gestor de historial que ignore esas marcas.
- **Ver última versión en GitHub…** bloquea la bóveda y abre la página de descargas en el navegador. Las actualizaciones se instalan manualmente.

## Verificar la descarga

Guardá el ZIP y su archivo de firma en Descargas. Desde una copia de confianza de este repositorio, ejecutá estos comandos con el nombre del ZIP que descargaste. Se comprueba la firma Ed25519 con la clave pública de `Info.plist`. También se publica la suma SHA-256.

```sh
archive="$HOME/Downloads/Cerrojo-1.0.0-arm64.zip"
swift Tools/verify.swift "$archive" "$archive.sig"
```

## Desarrollar

Con las herramientas de línea de comandos de Xcode y Homebrew instalados, ejecutá desde esta carpeta

```sh
brew install bitwarden-cli
./test.sh
./build.sh
open build/Cerrojo.app --args --welcome
```

Las pruebas usan una CLI simulada para el flujo de búsqueda y copia, una instancia separada del portapapeles y un perfil temporal vacío para verificar la CLI oficial. El comando de compilación genera `build/Cerrojo.app`. [GitHub Actions](https://github.com/jsred/cerrojo/actions/workflows/ci.yml) compila la app y mide la cobertura de las pruebas en macOS. Para preparar un ZIP local, ejecutá `./release.sh prepare`. Las herramientas de Sparkle se usan únicamente para firmar las publicaciones.

[Licencia MIT](LICENSE) · Otros proyectos del autor [Compás](https://github.com/jsred/compas) y [Minuto](https://github.com/jsred/minuto).

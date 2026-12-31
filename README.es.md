<p align="right"><a href="README.md">English</a> · <strong>Español</strong></p>

<p align="center"><img src="assets/icon.svg" width="88" height="88" alt="Cerrojo"></p>
<h1 align="center">Cerrojo</h1>
<p align="center">Buscá accesos, notas y tarjetas de Bitwarden y 1Password desde la barra de menús de tu Mac.</p>
<p align="center">
  <a href="https://github.com/jsred/cerrojo/releases/latest"><strong>Descargar para macOS</strong></a>
  · Apple Silicon · macOS 14 o posterior · <a href="LICENSE">MIT</a>
</p>

<p align="center"><img src="assets/panel.png" width="490" alt="Accesos ficticios de Bitwarden y 1Password en una sola lista, con el gestor indicado junto a cada resultado."></p>

Pulsá **Control + Opción + B** desde cualquier app y buscá por título, tipo, usuario o dominio. **Retorno** copia la contraseña de un acceso. Usá **⌘I** para ver los detalles y **⌘N** para crear un elemento.

Seleccioná un acceso o una tarjeta y pulsá **Fijar** o **⌘P** para mantener la mini ventana visible mientras cambiás de app. Usá **⌘K** en la lista o el detalle para copiar un enlace privado para quien ya tenga acceso.

**Necesitás Bitwarden.** 1Password es opcional.

> [!IMPORTANT]
> Cerrojo es experimental y no cuenta con una auditoría de seguridad independiente. La app tiene firma ad hoc y Apple no la ha notarizado. Revisá las [notas de seguridad](docs/security.es.md) y empezá con una cuenta de prueba.

## Instalación

1. Instalá la [CLI de Bitwarden](https://bitwarden.com/help/cli/) con `brew install bitwarden-cli`.
2. Descargá los tres archivos de la [última versión](https://github.com/jsred/cerrojo/releases/latest) (`-arm64.zip`, `.zip.sig` y `.zip.sha256`). [Verificá el ZIP](docs/security.es.md#verificar-la-descarga), descomprimilo y mové **Cerrojo.app** a Aplicaciones.
3. Abrí Cerrojo, hacé clic en el escudo de la barra de menús y elegí **Conectar en Terminal…**. Elegí tu región e [iniciá sesión en Bitwarden](docs/usage.es.md#primera-conexión).
4. Pulsá **⌃⌥B** para volver al panel y desbloquear la bóveda. Con **⌘L** la bloqueás.

Si macOS bloquea la app, consultá la [guía de Apple](https://support.apple.com/es-es/102445).

## Guías

- [Buscar, crear elementos y usar los atajos de teclado](docs/usage.es.md#buscar-y-ver-elementos)
- [Touch ID y bloqueo automático](docs/usage.es.md#desbloquear-con-touch-id)
- [1Password y caché cifrada](docs/1password.es.md)
- [Desarrollo y pruebas](docs/development.es.md)

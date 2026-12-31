[← Cerrojo](../README.es.md) · [English](usage.md)

# Guía de uso

[Buscar](#buscar-y-ver-elementos) · [Crear](#crear-elementos) · [Atajos](#atajos-de-teclado) · [Touch ID](#desbloquear-con-touch-id) · [1Password](1password.es.md) · [Actualizaciones](#actualizaciones)

## Primera conexión

1. Abrí **Cerrojo** desde Aplicaciones o con **Control + Opción + B** si ya está en ejecución. También podés usar el escudo con candado en la barra de menús.
2. Elegí **Conectar en Terminal…** y seleccioná la región de tu cuenta. Las cuentas de bitwarden.com y bitwarden.eu son independientes.
3. Iniciá sesión localmente mediante la [CLI oficial](https://bitwarden.com/help/cli/). Usá el correo, la contraseña maestra y el segundo factor que solicite Bitwarden. También podés elegir una [clave API personal](https://bitwarden.com/help/personal-api-key/). No compartas contraseñas ni claves en chats ni en reportes de errores.
4. Cuando Terminal confirme la conexión, volvé a abrir el panel. Si hace falta, pulsá **Comprobar conexión**. Si elegiste **Usar Touch ID en esta Mac** al iniciar sesión con correo y contraseña, confirmá con la huella. Una clave API por sí sola no descifra la bóveda.

La integración usa un perfil de la CLI separado de la app, la extensión y la configuración predeterminada de la terminal. No hace falta cerrar la aplicación oficial. El desbloqueo biométrico de la extensión y el agente SSH de la app oficial siguen dependiendo de ella.

## Configurar Bitwarden

En **Configuración → Bitwarden** podés comprobar si hay una cuenta conectada, iniciar sesión desde Terminal o cerrar la sesión de Cerrojo. Comprobar la conexión consulta el estado del perfil local sin abrir la bóveda.

**Sincronizar ahora** actualiza solo Bitwarden. Si activás **Sincronizar al desbloquear Cerrojo**, la app también busca cambios cada vez que te autenticás. La opción viene desactivada. Volver a abrir el panel durante una sesión desbloqueada no repite la sincronización. Si falla, Cerrojo intenta mostrar los datos locales y te avisa.

## Buscar y ver elementos

El primer desbloqueo con Touch ID crea un índice cifrado de Bitwarden. Las próximas veces, Cerrojo muestra la última lista guardada mientras la actualiza en segundo plano. Si un elemento seleccionado desaparece, la selección se borra para evitar que copies otra contraseña.

Al desbloquear, ya podés buscar, ver y copiar elementos mientras se cargan los nombres de las organizaciones y carpetas de Bitwarden. Durante ese tiempo podés ver nombres provisorios como `Carpeta 44444444`. El botón **+** se habilita cuando termina la consulta de destinos.

Buscá por título o tipo de elemento, por ejemplo, `nota viaje`. Para los inicios de sesión también podés buscar por usuario o dominio. El menú **Todos los tipos** permite filtrar por categoría. El buscador excluye el contenido de las notas, los números de tarjeta, las contraseñas y los campos personalizados.

Pulsá **Ver** o **⌘I** para abrir el detalle. Usá el ojo para mostrar u ocultar un dato y el botón de copia para copiar ese campo. **Esc** vuelve a los resultados y conserva la selección. Los adjuntos se muestran por nombre. Para abrir los archivos, usá la app del proveedor.

Para copiar el usuario y la contraseña por separado, seleccioná un inicio de sesión y pulsá **Fijar** o **⌘P**. La mini ventana queda visible al cambiar de app. Hacé clic en **Usuario**, pegalo en el formulario y repetí con **Contraseña** o **TOTP**. La contraseña y el código nunca se muestran en la ventana.

Para completar un pago, seleccioná una tarjeta en la lista y pulsá **Fijar** o **⌘P**. Usá **Número**, **Vencimiento**, **CVV** y **Titular** para copiar cada dato sin mostrarlo. Si usás una caché de 1Password creada antes de esta función, pulsá **Actualizar 1Password** una vez.

Podés arrastrar la mini ventana y usar la chincheta tachada para volver a los resultados. **×** o **⌃⌥B** la cierran. El candado bloquea Cerrojo. Fijar un elemento conserva el plazo de bloqueo original.

Para compartir un elemento, hacé clic en el ícono de enlace de la lista, el detalle o la mini ventana. En la lista y el detalle también podés usar **⌘K**. Esperá la confirmación antes de pegarlo. El enlace abre el elemento original en [Bitwarden](https://bitwarden.com/help/link-to-an-item/) o [1Password](https://support.1password.com/item-links/). Solo funciona para quien ya tiene acceso a ese elemento. Si está en tu bóveda personal de Bitwarden, solo vos podés abrirlo.

Cerrojo borra su copia del portapapeles a los 30 segundos. Para obtener el enlace de 1Password consulta la CLI incluso si usás la caché local.

En **Todas las bóvedas**, elegí **Mi bóveda** para ver tus elementos personales o seleccioná una organización. En **Todas las carpetas**, elegí una carpeta personal o compartida. Las subcarpetas aparecen con su ruta completa, por ejemplo, `Equipo/Apps`. Cada carpeta muestra solo los elementos que contiene directamente.

Al cambiar de bóveda se conserva el texto de búsqueda y se vuelve a **Todas las carpetas**. Al sincronizar, se mantiene la selección si sigue disponible. Al ocultar o bloquear el panel, se borra la selección.

## Crear elementos

Con el panel desbloqueado, pulsá **+** o **⌘N**. Elegí el proveedor y el tipo de elemento. Revisá **Guardar en** antes de pulsar **Guardar** o **⌘↩**. Podés elegir tu bóveda personal, una carpeta o una colección compartida de Bitwarden, o una bóveda de 1Password. Elegir 1Password en el formulario consulta sus bóvedas aunque lo hayas excluido de la búsqueda.

Ambos proveedores admiten inicios de sesión, notas seguras, tarjetas e identidades. Para las tarjetas podés elegir la marca y guardar crédito, débito o prepaga en un campo personalizado. En 1Password también podés guardar una contraseña suelta. En Bitwarden podés agregar claves SSH y, si tu cuenta y la CLI lo admiten, cuentas bancarias, licencias de conducir y pasaportes.

**Esc** cancela el formulario. Ocultar el panel o bloquearlo descarta el borrador. Si interrumpís un guardado o no recibís confirmación, revisá la bóveda antes de reintentar para evitar duplicados.

## Atajos de teclado

| Acción | Atajo |
| --- | --- |
| Mostrar u ocultar el panel | ⌃⌥B |
| Buscar por nombre, tipo, usuario o dominio | Escribí en el buscador |
| Crear un elemento y guardarlo | ⌘N y luego ⌘↩ |
| Cambiar de resultado | ↑ o ↓ |
| Copiar el enlace privado del elemento | ⌘K |
| Fijar un acceso o una tarjeta en una mini ventana | ⌘P |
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

## Desbloquear con Touch ID

Abrí **Configuración → Seguridad → Activar Touch ID…** e ingresá tu contraseña maestra. **Si ya estás en la pantalla de desbloqueo**, marcá **Usar Touch ID en esta Mac** antes de desbloquear con tu contraseña maestra una vez. Por defecto, Cerrojo te pedirá la huella cada vez que abras el panel. También funciona después de reiniciar la app. Si cancelás, la bóveda sigue bloqueada.

Para eliminar la sesión guardada y revocar la clave de la CLI, elegí **Configuración → Seguridad → Desactivar Touch ID y bloquear…**. También podés cerrar sesión. Si cambiás las huellas registradas, Bitwarden invalida la sesión o cambiás de cuenta, vas a necesitar la contraseña de nuevo.

## Elegir cuándo se bloquea Cerrojo

Abrí **⋯ → Configuración…** o pulsá **⌘,** en el panel. También podés hacer clic derecho en el ícono de la barra de menús. En **Seguridad → Mantener desbloqueado**, elegí **Pedir acceso cada vez** (predeterminado), **5, 15 o 30 minutos**, **1 hora** o **Hasta bloquear la Mac**. Cambiar la opción bloquea la sesión actual. Tu elección se guarda en esta Mac y se aplica desde el próximo desbloqueo.

El plazo cuenta desde que desbloqueás Cerrojo. Ocultar y volver a abrir el panel no lo reinicia. Mientras dure, cualquiera que use tu Mac puede consultar Bitwarden y las copias locales de 1Password sin otra huella. La consulta directa a 1Password conserva sus propios controles. Para bloquear antes, pulsá **⌘L** en Cerrojo o elegí **Bloquear ahora** en el menú del ícono. Bloquear la pantalla, cambiar de usuario, suspender la Mac o salir de Cerrojo siempre bloquea la sesión.

## Abrir al iniciar sesión

Elegí **Configuración → General → Abrir al iniciar sesión** para que Cerrojo se inicie en la barra de menús cuando ingreses a tu Mac. Si macOS requiere aprobación, Cerrojo abre Ajustes del Sistema. Autorizalo ahí y volvé a Cerrojo para ver el estado actualizado.

## Actualizaciones

Cerrojo consulta la última versión estable en GitHub al iniciar si pasaron 24 horas desde la última comprobación y luego una vez al día. Descarga el ZIP y verifica la firma Ed25519 con la clave pública incluida en la app antes de extraerlo. Comprueba la identidad, la versión, la compilación y la firma de código de la app. Si la carpeta de instalación permite escribir, Cerrojo reemplaza la app y se reinicia cuando está bloqueado, con las ventanas cerradas y sin copias pendientes en el portapapeles.

En **Configuración → General** podés desactivar **Instalar actualizaciones automáticamente** o pulsar **Buscar actualizaciones**. Si hay una versión lista, podés elegir **Instalar y reiniciar**. El ícono de GitHub abre el repositorio del proyecto. Al abrirlo se bloquea Cerrojo.

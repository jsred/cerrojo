[← Cerrojo](../README.md) · [Español](usage.es.md)

# User guide

[Search](#search-and-view-items) · [Create](#create-items) · [Shortcuts](#keyboard-shortcuts) · [Touch ID](#unlock-with-touch-id) · [1Password](1password.md) · [Updates](#updates)

## Connect Bitwarden

1. Open Cerrojo and click the shield in the menu bar. Choose **Conectar en Terminal…** and select your account region, **bitwarden.com** or **bitwarden.eu**.
2. Follow the CLI prompts in Terminal. Sign in with your email, master password and second factor, or use a [personal API key](https://bitwarden.com/help/personal-api-key/). Keep credentials out of chat and issue reports.
3. Reopen the panel, choose **Comprobar conexión** if needed, and confirm with your fingerprint if you enabled Touch ID during email sign-in. An API key alone cannot unlock the vault.

Cerrojo is an independent client written in Swift and AppKit. It runs the [official Bitwarden CLI](https://bitwarden.com/help/cli/) from `/opt/homebrew/bin/bw` on demand. You can quit the Bitwarden desktop app if you don’t need features such as browser biometric unlock or the SSH agent.

## Configure Bitwarden

In **Configuración → Bitwarden**, you can check the local profile’s sign-in status, connect in Terminal or sign out of Cerrojo. Checking the status does not unlock the vault.

**Sincronizar ahora** refreshes only Bitwarden. Enable **Sincronizar al desbloquear Cerrojo** to also sync after each authentication. This setting is off by default. Reopening an already unlocked panel skips the automatic sync. If syncing fails, Cerrojo tries to display the local data and warns you.

## Search and view items

The first Touch ID unlock creates an encrypted Bitwarden index. On subsequent opens, Cerrojo shows the last saved list while refreshing it in the background. If the selected item disappears, Cerrojo clears the selection to avoid copying a different password.

After unlocking, you can search, view and copy items while Bitwarden organization and folder names load. You may briefly see labels such as `Carpeta 44444444`. The **+** button becomes available when the destination lookup finishes.

Search by title or item type, for example `nota viaje`. For logins, you can also search by username or domain. Use **Todos los tipos** to filter by category. Search excludes note contents, card numbers, passwords and custom fields.

Click **Ver** or press **⌘I** to see details. Use the eye to show or hide a value and the copy button to copy a single field. **Esc** returns to the same selection. Attachments are listed by name. Open the provider’s app to access the files.

To copy a username and password separately, select a login and click **Fijar** or press **⌘P**. The floating window stays visible when you switch apps. Click **Usuario**, paste it into the form, then repeat with **Contraseña** or **TOTP**. The password and code stay hidden.

To fill out a payment form, select a card in the list and click **Fijar** or press **⌘P**. Use **Número**, **Vencimiento**, **CVV** and **Titular** to copy the card number, expiration date, security code and cardholder name without displaying them. If your 1Password cache predates this feature, click **Actualizar 1Password** once.

Drag the window to move it. Click the crossed-out pin to return to the results, **×** or **⌃⌥B** to close the window, or the lock to lock Cerrojo. Pinning an item keeps the original lock deadline.

To share an item, click the link icon in the results, details or floating window. In results and details, you can also press **⌘K**. Wait for confirmation before pasting. The link opens the original item in [Bitwarden](https://bitwarden.com/help/link-to-an-item/) or [1Password](https://support.1password.com/item-links/). Only people who already have access to that item can open it. Only you can open links to items in your personal Bitwarden vault.

Cerrojo clears its clipboard copy after 30 seconds. It asks the 1Password CLI for the link even when the local cache is enabled.

Use **Todas las bóvedas** to switch to **Mi bóveda** (personal items) or an organization. Choose a personal or shared folder under **Todas las carpetas**. Nested folders show their full path, such as `Equipo/Apps`. Each folder shows only its direct items.

Switching vaults keeps your search and resets the folder. Sync keeps your selection if it still exists. Hiding or locking the panel clears the selection.

## Create items

Unlock the panel and click **+** or press **⌘N**. Choose a provider and item type. Check **Guardar en** before clicking **Guardar** or pressing **⌘↩**. Choose your personal Bitwarden vault, a folder, a shared collection or a 1Password vault. Choosing 1Password in the form requests its vaults even when you exclude it from search.

Both providers support logins, secure notes, cards and identities. For cards, select a brand and optionally save credit, debit or prepaid as a custom field. 1Password also supports standalone passwords. Bitwarden supports SSH keys and, where enabled for your account and CLI, bank accounts, driver’s licenses and passports.

**Esc** cancels the form. Hiding or locking the panel discards the draft. If a save is interrupted or unconfirmed, check the vault before retrying to avoid duplicates.

## Keyboard shortcuts

| Action | Shortcut |
| --- | --- |
| Show or hide Cerrojo from any app | ⌃⌥B |
| Create and save an item | ⌘N then ⌘↩ |
| Select a result | ↑ or ↓ |
| Copy the private item link | ⌘K |
| Pin a login or card in a floating window | ⌘P |
| View details for any item | ⌘I |
| Copy a login password or open another item type | ↩ or double-click |
| Copy username | ⌘↩ |
| Copy a one-time code, if configured and available on your plan | ⌥↩ |
| Generate and copy a 24-character password | ⌘G |
| Sync Bitwarden and refresh 1Password if enabled | ⌘R |
| Open Settings | ⌘, |
| Hide the panel | Esc |
| Lock immediately | ⌘L |

Only ⌃⌥B is global. The generator does not save passwords. Keep the official client for editing, autofill, passkeys and items that require a master password reprompt. Use **Configuración → Bitwarden → Cerrar sesión de Cerrojo…** to sign out of this profile.

## Unlock with Touch ID

Open **Configuración → Seguridad → Activar Touch ID…** and enter your master password. If already at the unlock screen, select **Usar Touch ID en esta Mac** and unlock once with your master password. By default, each open prompts for a fingerprint, including after restarting the app. Canceling keeps the vault locked.

To delete the saved session and revoke its CLI key, choose **Configuración → Seguridad → Desactivar Touch ID y bloquear…** or sign out. Changing enrolled fingerprints, switching accounts or invalidating the session requires the master password again.

## Choose when Cerrojo locks

Open **⋯ → Configuración…** or press **⌘,** in the panel. You can also right-click the menu bar icon. Under **Seguridad → Mantener desbloqueado**, choose **Pedir acceso cada vez** (default), **5, 15 or 30 minutes**, **1 hour** or **Hasta bloquear la Mac**. Changing the setting locks the current session. Your choice is saved on this Mac and applies at the next unlock.

The timer starts when you unlock Cerrojo. Reopening the panel does not reset it. While unlocked, anyone using your Mac can access Bitwarden and cached 1Password items without another fingerprint. Direct requests to 1Password still follow its own authorization rules. Press **⌘L** in Cerrojo or choose **Bloquear ahora** from the menu bar icon to lock early. Screen lock, user switching, sleep and quitting Cerrojo always lock the session.

## Open at login

Select **Configuración → General → Abrir al iniciar sesión** to start Cerrojo in the menu bar when you log in. If macOS needs approval, Cerrojo opens System Settings. Allow Cerrojo there and return to check the updated status.

## Updates

Cerrojo checks GitHub for the latest stable release at launch if the last check was at least 24 hours ago, then daily. It verifies the ZIP’s Ed25519 signature with the embedded public key before extraction and checks the bundle identity, version, build and code signature. If the installation folder is writable, Cerrojo replaces the app and restarts once locked, with all windows closed and no pending clipboard copies.

In **Configuración → General**, turn off **Instalar actualizaciones automáticamente** to opt out or click **Buscar actualizaciones** to check now. When an update is ready, choose **Instalar y reiniciar** to apply it immediately. The GitHub icon opens the project repository. Opening it locks Cerrojo.

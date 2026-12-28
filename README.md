<p align="right"><strong>English</strong> · <a href="README.es.md">Español</a></p>

<p align="center"><img src="assets/icon.svg" width="88" height="88" alt="Cerrojo"></p>
<h1 align="center">Cerrojo</h1>
<p align="center">Search Bitwarden and 1Password logins, notes and cards from your Mac’s menu bar.</p>
<p align="center">
  <a href="https://github.com/jsred/cerrojo/releases/latest"><strong>Download for macOS</strong></a>
  · Apple Silicon · macOS 14 or later · <a href="LICENSE">MIT</a>
</p>

<p align="center"><img src="assets/panel.png" width="490" alt="Cerrojo showing fictional Bitwarden and 1Password logins together, with provider names beside each result."></p>

Press **Control + Option + B**, search for an item and press **⌘I** to view it. For logins, **Return** copies the password. Favorites appear first. The interface is in Spanish.

**Bitwarden is required.** If you also use 1Password, [include it in the same search](#include-1password-in-search) after connecting Bitwarden.

Cerrojo is an independent client written in Swift and AppKit. It runs the [official Bitwarden CLI](https://bitwarden.com/help/cli/) on demand. You can quit the Bitwarden desktop app if you don’t need features such as browser biometric unlock or the SSH agent.

> [!IMPORTANT]
> This is an experimental project with no independent security audit. The app is ad hoc signed and has not been notarized by Apple. Review the source and [security notes](#security-and-limits) before using it. Start with a test account.

## Get started

1. Install the Bitwarden CLI with `brew install bitwarden-cli`. Cerrojo expects `/opt/homebrew/bin/bw`.
2. [Download the latest ZIP](https://github.com/jsred/cerrojo/releases/latest) ending in `-arm64.zip`, [verify it](#verify-a-download), unzip it and move **Cerrojo.app** to Applications. If macOS blocks it, review [Apple’s guidance](https://support.apple.com/en-us/102445).
3. Open Cerrojo and click the shield in the menu bar. Choose **Conectar en Terminal…** and select your account region, **bitwarden.com** or **bitwarden.eu**.
4. Follow the CLI prompts in Terminal. Sign in with your email, master password and second factor, or use a [personal API key](https://bitwarden.com/help/personal-api-key/). Keep credentials out of chat and issue reports.
5. Reopen the panel, choose **Comprobar conexión** if needed, and confirm with your fingerprint if you enabled Touch ID during email sign-in. An API key alone cannot unlock the vault.

### Configure Bitwarden

In **Configuración → Bitwarden**, you can check the local profile’s sign-in status, connect in Terminal or sign out of Cerrojo. Checking the status does not unlock the vault.

**Sincronizar ahora** refreshes only Bitwarden. Enable **Sincronizar al desbloquear Cerrojo** to also sync after each authentication. This setting is off by default. Reopening an already unlocked panel skips the automatic sync. If syncing fails, Cerrojo tries to display the local data and warns you.

### Unlock with Touch ID

Open **Configuración → Seguridad → Activar Touch ID…** and enter your master password. If already at the unlock screen, select **Usar Touch ID en esta Mac** and unlock once with your master password. By default, each open prompts for a fingerprint, including after restarting the app. Canceling keeps the vault locked.

To delete the saved session and revoke its CLI key, choose **Configuración → Seguridad → Desactivar Touch ID y bloquear…** or sign out. Changing enrolled fingerprints, switching accounts or invalidating the session requires the master password again.

### Choose when Cerrojo locks

Open **⋯ → Configuración…** or press **⌘,** in the panel. You can also right-click the menu bar icon. Under **Seguridad → Mantener desbloqueado**, choose **Pedir acceso cada vez** (default), **5, 15 or 30 minutes**, **1 hour** or **Hasta bloquear la Mac**. Changing the setting locks the current session. Your choice is saved on this Mac and applies at the next unlock.

The timer starts when you unlock Cerrojo. Reopening the panel does not reset it. While unlocked, anyone using your Mac can access Bitwarden and cached 1Password items without another fingerprint. Direct requests to 1Password still follow its own authorization rules. Press **⌘L** in Cerrojo or choose **Bloquear ahora** from the menu bar icon to lock early. Screen lock, user switching, sleep and quitting Cerrojo always lock the session.

## Include 1Password in search

1. Connect Bitwarden as described above. Install 1Password for Mac and run `brew install --cask 1password-cli` to install its official CLI.
2. Unlock 1Password and [enable **Settings → Developer → Integrate with 1Password CLI**](https://developer.1password.com/docs/cli/app-integration/). If you have multiple accounts, select one with `op signin` in Terminal.
3. In **Configuración → 1Password**, select **Incluir 1Password**. Click **Cargar 1Password** there or in the panel and approve the initial load.

**Opening Cerrojo and searching never calls 1Password.** Once loaded, search results are available after subsequent Touch ID unlocks in the same session. In direct mode, the date beside **Actualizar 1Password** shows when the list was last loaded. Click that button if you switch accounts or change items on another device. In that mode, after restarting Cerrojo or changing sessions, click **Cargar 1Password** again for the complete list.

With desktop integration, loading or refreshing the list, viewing, copying or creating an item can require [separate authorization](https://www.1password.dev/cli/app-integration-security) from 1Password.

**Todas las bóvedas** searches both providers and labels each result with its source. You can filter by provider or vault. Folders apply only to Bitwarden. If 1Password is unavailable, choose **Continuar solo con Bitwarden** and retry with **⌘R**. Uncheck **Incluir 1Password** to exclude it from search.

Cerrojo looks for `op` at `/opt/homebrew/bin/op` and `/usr/local/bin/op`. It lists items from the selected account and requests each item by ID when you open it. By default the 1Password app handles authorization and Cerrojo never receives the session. Hiding or locking Cerrojo clears decrypted data. An encrypted copy of the 1Password search index stays in memory, bound to the Bitwarden account and session. It contains titles, types, vaults, IDs, favorite flags and, for logins, usernames and domains. It excludes passwords, card numbers and note contents. That metadata may remain searchable in Cerrojo even after locking 1Password. Uncheck **Incluir 1Password** or quit Cerrojo to discard the copy. Locking or signing out of Cerrojo leaves the 1Password session alone.

### Choose how to access 1Password

With **Incluir 1Password** enabled, open **Configuración → 1Password → Acceso a 1Password**. If Cerrojo is locked, it will ask you to unlock before applying the change.

- **Consulta directa** is the default. Cerrojo requests data from 1Password when you open or copy an item.
- **Caché cifrada · Todos los elementos** automatically saves active items from every accessible vault in the selected account, regardless of the current search or vault filter. Enable **Usar Touch ID en esta Mac** first.

When you enable the cache, authorize the initial load in 1Password. Cerrojo fetches fields in batches and stores them with their search metadata. It also adds items created in 1Password through Cerrojo as soon as creation is confirmed. You can open and copy local data with Cerrojo’s Touch ID prompt, even after restarting the app or after your 1Password session expires. Attachment contents and OTP seeds are excluded. Generating TOTP codes, creating items and syncing still require 1Password.

**Local copies can become stale.** They remain available if 1Password locks or permissions change. Check the timestamp in the detail view. Use **Actualizar 1Password** or **⌘R** to fetch external additions and changes and remove items that disappeared. If you used the previous per-item cache, refresh once to populate the full cache. Simply opening the panel does not trigger a download. Cancelled or failed downloads leave the previous cache intact. If the CLI returns only some requested items, Cerrojo reports how many it saved.

**Vaciar caché** removes copies from this Mac until the next load. Switching to direct mode, switching between desktop and manual authentication, disabling **Incluir 1Password**, replacing or disabling persistent Touch ID and signing out of Cerrojo also remove previous copies. Originals remain in 1Password.

Cerrojo encrypts the directory and item fields separately with AES-GCM in `cerrojo-1password.sealed` inside its private Bitwarden profile. It derives the cache key with [CryptoKit HPKE](https://developer.apple.com/documentation/cryptokit/hpke/recipient/exportsecret%28context%3Aoutputbytecount%3A%29) during Touch ID recovery. Locking Cerrojo discards the key. If you choose to stay unlocked, the key remains in memory while the panel is hidden. Neither CLI receives it.

### Manual 1Password sign-in

If your account has a password and Secret Key, you can [sign in manually with 1Password CLI](https://www.1password.dev/cli/sign-in-manually). Install the official CLI and choose **Configuración → 1Password → Inicio de sesión → Inicio manual sin huella** in the unlocked panel. This leaves your desktop app settings unchanged.

1. Confirm in Terminal and follow the CLI prompts. The first time, enter your sign-in address, email, Secret Key and 1Password account password.
2. Reopen Cerrojo within five minutes and click **Cargar 1Password**. The panel follows your chosen lock setting. You can copy, view and create items without another fingerprint during the session.
3. After 30 minutes of CLI inactivity, quitting Cerrojo or changing Bitwarden sessions, use **Conectar 1Password** to sign in again. Choose **Configuración → 1Password → Inicio de sesión → App de 1Password** to switch back.

**Security.** Locking the 1Password app leaves the manual session active. 1Password recommends desktop integration because other processes running as your user may be able to access the manual session. The CLI keeps account details and the Secret Key in a separate profile at `~/Library/Application Support/Cerrojo/1Password` and manages an encrypted session on disk. Cerrojo receives the token through a pipe, encrypts it for transfer to the panel and keeps it encrypted in memory, tied to your Bitwarden account and session. Only 1Password CLI receives the token during use. Disabling search or switching back to the desktop app drops the token in Cerrojo and retains the CLI profile. To also forget that profile’s account, run `OP_BIOMETRIC_UNLOCK_ENABLED=false OP_CONFIG_DIR="$HOME/Library/Application Support/Cerrojo/1Password" op account forget --all`.

## Create items

Unlock the panel and click **+** or press **⌘N**. Choose a provider and item type. Check **Guardar en** before clicking **Guardar** or pressing **⌘↩**. Choose your personal Bitwarden vault, a folder, a shared collection or a 1Password vault. Choosing 1Password in the form requests its vaults even when you exclude it from search.

Both providers support logins, secure notes, cards and identities. For cards, select a brand and optionally save credit, debit or prepaid as a custom field. 1Password also supports standalone passwords. Bitwarden supports SSH keys and, where enabled for your account and CLI, bank accounts, driver’s licenses and passports.

**Esc** cancels the form. Hiding or locking the panel discards the draft. If a save is interrupted or unconfirmed, check the vault before retrying to avoid duplicates.

## Search and view items

Search by title or item type, for example `nota viaje`. For logins, you can also search by username or domain. Use **Todos los tipos** to filter by category. Search excludes note contents, card numbers, passwords and custom fields.

Click **Ver** or press **⌘I** to see details. Use the eye to show or hide a value and the copy button to copy a single field. **Esc** returns to the same selection. Attachments are listed by name. Open the provider’s app to access the files.

Use **Todas las bóvedas** to switch to **Mi bóveda** (personal items) or an organization. Choose a personal or shared folder under **Todas las carpetas**. Nested folders show their full path, such as `Equipo/Apps`. Each folder shows only its direct items.

Switching vaults keeps your search and resets the folder. Sync keeps your selection if it still exists. Hiding or locking the panel clears the selection.

## Keyboard shortcuts

| Action | Shortcut |
| --- | --- |
| Show or hide Cerrojo from any app | ⌃⌥B |
| Create and save an item | ⌘N then ⌘↩ |
| Select a result | ↑ or ↓ |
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

## Security and limits

- The CLI profile lives in `~/Library/Application Support/Cerrojo/Bitwarden`, separate from your default CLI profile. It stays signed in until you sign out. Cerrojo starts no HTTP service.
- When creating an item, Cerrojo sends the form contents to the selected CLI through an anonymous pipe. The CLI may return the decrypted item when confirming the save.
- Unlock sends the master password through a pipe. Cerrojo does not write it to disk. The session key is passed as `BW_SESSION` to CLI commands that need it. A sufficiently privileged process could read memory or environment variables.
- Listing Bitwarden items produces decrypted records. A short-lived process filters them to IDs, types, names, usernames, domains, favorite flags and references to organizations and folders. Cerrojo loads organization and folder names separately. Opening details requests one item by ID. Cerrojo discards the fields when you go back, hide or lock the panel. Login copy shortcuts request individual fields separately. Memory erasure of every temporary copy cannot be guaranteed.
- **Persistent Touch ID is optional.** Cerrojo stores the HPKE-encrypted CLI session key in `cerrojo-session.sealed` inside its private CLI profile. This Mac’s Secure Enclave protects the decryption key with the [fingerprints enrolled at setup](https://developer.apple.com/documentation/security/secaccesscontrolcreateflags/biometrycurrentset). Any of those fingerprints can authorize access. Approve only prompts you initiated.
- Hiding the panel clears the decrypted index. With persistent Touch ID and the default lock setting, Cerrojo drops the session key when hidden or five minutes after unlocking. With other durations, the key remains in memory until Cerrojo locks. The encrypted session stays on disk. The underlying CLI session remains valid, so an exposed copy of the key would still work until revoked.
- **Without persistence**, under the default lock setting, Touch ID can resume the in-memory session for up to five minutes. Without biometrics, hiding the panel locks it. Sleep, screen lock and manual lock revoke the temporary session.
- Clipboard entries are marked concealed, transient and local. Cerrojo clears them after 30 seconds if the clipboard has not changed. Clipboard managers may retain copies.
- Select **Configuración → General → Abrir al iniciar sesión** to start Cerrojo in the menu bar when you log in. If macOS needs approval, select the option again to open System Settings.

## Updates

Cerrojo checks GitHub for the latest stable release at launch if the last check was at least 24 hours ago, then daily. It verifies the ZIP’s Ed25519 signature with the embedded public key before extraction and checks the bundle identity, version, build and code signature. If the installation folder is writable, Cerrojo replaces the app and restarts once locked, with all windows closed and no pending clipboard copies.

In **Configuración → General**, turn off **Instalar actualizaciones automáticamente** to opt out or click **Buscar actualizaciones** to check now. When an update is ready, choose **Instalar y reiniciar** to apply it immediately. **Ver repositorio en GitHub** is an optional shortcut to the source code. Opening it locks Cerrojo.

## Verify a download

Save the ZIP and its matching `.zip.sig` and `.zip.sha256` files in Downloads. From a trusted checkout of this repository, run the following with the downloaded filename. This checks the Ed25519 signature using the public key in `Info.plist`. The second command checks the SHA-256 checksum.

```sh
archive="$HOME/Downloads/Cerrojo-1.5.0-arm64.zip"
swift Tools/verify.swift "$archive" "$archive.sig"
(cd "$HOME/Downloads" && shasum -a 256 -c "$archive.sha256")
```

## Build and test

Install Xcode Command Line Tools and the Bitwarden CLI, then run from the repository root.

```sh
./test.sh
./build.sh
open build/Cerrojo.app --args --welcome
```

Tests use simulated Bitwarden and 1Password items, an isolated clipboard and a temporary signed-out Bitwarden CLI profile. [CI](https://github.com/jsred/cerrojo/actions/workflows/ci.yml) builds on macOS and reports Swift coverage. Run `./release.sh prepare` to package a local ZIP. Maintainers use Sparkle’s signing tools at release time only. The app ships without Sparkle.

[MIT License](LICENSE) · Also by the author [Compás](https://github.com/jsred/compas) and [Minuto](https://github.com/jsred/minuto).

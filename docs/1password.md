[← Cerrojo](../README.md) · [Español](1password.es.md)

# 1Password

[Setup](#connect-the-1password-app) · [Direct access and caching](#choose-how-to-access-1password) · [Manual sign-in](#manual-1password-sign-in)

## Connect the 1Password app

1. [Connect Bitwarden](../README.md#get-started). Install 1Password for Mac and run `brew install --cask 1password-cli` to install its official CLI.
2. Unlock 1Password and [enable **Settings → Developer → Integrate with 1Password CLI**](https://developer.1password.com/docs/cli/app-integration/). If you have multiple accounts, select one with `op signin` in Terminal.
3. In **Configuración → 1Password**, select **Incluir 1Password**. Click **Cargar 1Password** there or in the panel and approve the initial load.

**Opening Cerrojo and searching never calls 1Password.** Once loaded, search results are available after subsequent Touch ID unlocks in the same session. In direct mode, the date beside **Actualizar 1Password** shows when the list was last loaded. Click that button if you switch accounts or change items on another device. In that mode, after restarting Cerrojo or changing sessions, click **Cargar 1Password** again for the complete list.

With desktop integration, loading or refreshing the list, viewing, copying or creating an item can require [separate authorization](https://www.1password.dev/cli/app-integration-security) from 1Password.

## Search both providers

**Todas las bóvedas** searches both providers and labels each result with its source. You can filter by provider or vault. Folders apply only to Bitwarden. If 1Password is unavailable, choose **Continuar solo con Bitwarden** and retry with **⌘R**. Uncheck **Incluir 1Password** to exclude it from search.

### Search index

Cerrojo looks for `op` at `/opt/homebrew/bin/op` and `/usr/local/bin/op`. It lists items from the selected account and requests each item by ID when you open it. By default the 1Password app handles authorization and Cerrojo never receives the session. Hiding or locking Cerrojo clears decrypted data. An encrypted copy of the 1Password search index stays in memory, bound to the Bitwarden account and session. It contains titles, types, vaults, IDs, favorite flags and, for logins, usernames and domains. It excludes passwords, card numbers and note contents. That metadata may remain searchable in Cerrojo even after locking 1Password. Uncheck **Incluir 1Password** or quit Cerrojo to discard the copy. Locking or signing out of Cerrojo leaves the 1Password session alone.

## Choose how to access 1Password

With **Incluir 1Password** enabled, open **Configuración → 1Password → Acceso a 1Password**. If Cerrojo is locked, it will ask you to unlock before applying the change.

- **Consulta directa** is the default. Cerrojo requests data from 1Password when you open or copy an item.
- **Caché cifrada · Todos los elementos** automatically saves active items from every accessible vault in the selected account, regardless of the current search or vault filter. Enable **Usar Touch ID en esta Mac** first.

### Encrypted cache

When you enable the cache, authorize the initial load in 1Password. Cerrojo fetches fields in batches and stores them with their search metadata. It also adds items created in 1Password through Cerrojo as soon as creation is confirmed. You can open and copy local data with Cerrojo’s Touch ID prompt, even after restarting the app or after your 1Password session expires. Attachment contents and OTP seeds are excluded. Generating TOTP codes, creating items and syncing still require 1Password.

**Local copies can become stale.** They remain available if 1Password locks or permissions change. Check the timestamp in the detail view. Use **Actualizar 1Password** or **⌘R** to fetch external additions and changes and remove items that disappeared. If you used the previous per-item cache, refresh once to populate the full cache. Simply opening the panel does not trigger a download. Cancelled or failed downloads leave the previous cache intact. If the CLI returns only some requested items, Cerrojo reports how many it saved.

**Vaciar caché** removes copies from this Mac until the next load. Switching to direct mode, switching between desktop and manual authentication, disabling **Incluir 1Password**, replacing or disabling persistent Touch ID and signing out of Cerrojo also remove previous copies. Originals remain in 1Password.

Cerrojo encrypts the directory and item fields separately with AES-GCM in `cerrojo-1password.sealed` inside its private Bitwarden profile. It derives the cache key with [CryptoKit HPKE](https://developer.apple.com/documentation/cryptokit/hpke/recipient/exportsecret%28context%3Aoutputbytecount%3A%29) during Touch ID recovery. Locking Cerrojo discards the key. If you choose to stay unlocked, the key remains in memory while the panel is hidden. Neither CLI receives it.

## Manual 1Password sign-in

If your account has a password and Secret Key, you can [sign in manually with 1Password CLI](https://www.1password.dev/cli/sign-in-manually). Install the official CLI and choose **Configuración → 1Password → Inicio de sesión → Inicio manual sin huella** in the unlocked panel. This leaves your desktop app settings unchanged.

1. Confirm in Terminal and follow the CLI prompts. The first time, enter your sign-in address, email, Secret Key and 1Password account password.
2. Reopen Cerrojo within five minutes and click **Cargar 1Password**. The panel follows your chosen lock setting. You can copy, view and create items without another fingerprint during the session.
3. After 30 minutes of CLI inactivity, quitting Cerrojo or changing Bitwarden sessions, use **Conectar 1Password** to sign in again. Choose **Configuración → 1Password → Inicio de sesión → App de 1Password** to switch back.

**Security.** Locking the 1Password app leaves the manual session active. 1Password recommends desktop integration because other processes running as your user may be able to access the manual session. The CLI keeps account details and the Secret Key in a separate profile at `~/Library/Application Support/Cerrojo/1Password` and manages an encrypted session on disk. Cerrojo receives the token through a pipe, encrypts it for transfer to the panel and keeps it encrypted in memory, tied to your Bitwarden account and session. Only 1Password CLI receives the token during use. Disabling search or switching back to the desktop app drops the token in Cerrojo and retains the CLI profile. To also forget that profile’s account, run `OP_BIOMETRIC_UNLOCK_ENABLED=false OP_CONFIG_DIR="$HOME/Library/Application Support/Cerrojo/1Password" op account forget --all`.

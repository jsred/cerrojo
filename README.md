<p align="right"><strong>English</strong> · <a href="README.es.md">Español</a></p>

<p align="center"><img src="assets/icon.svg" width="88" height="88" alt="Cerrojo"></p>
<h1 align="center">Cerrojo</h1>
<p align="center">Search Bitwarden and 1Password logins from your Mac’s menu bar.</p>
<p align="center">
  <a href="https://github.com/jsred/cerrojo/releases/latest"><strong>Download for macOS</strong></a>
  · Apple Silicon · macOS 14 or later · <a href="LICENSE">MIT</a>
</p>

<p align="center"><img src="assets/panel.png" width="490" alt="Cerrojo showing fictional Bitwarden and 1Password logins together, with provider names beside each result."></p>

Press **Control + Option + B**, type part of a name, username or domain, and press **Return** to copy the password. Favorites appear first. The interface is in Spanish.

**Bitwarden is required.** If you also use 1Password, [include it in the same search](#include-1password-in-search) after connecting Bitwarden.

Cerrojo is an independent, read-only client written in Swift and AppKit. It runs the [official Bitwarden CLI](https://bitwarden.com/help/cli/) on demand. You can quit the Bitwarden desktop app if you don’t need features such as browser biometric unlock or the SSH agent.

> [!IMPORTANT]
> This is an experimental project with no independent security audit. The app is ad hoc signed and has not been notarized by Apple. Review the source and [security notes](#security-and-limits) before using it. Start with a test account.

## Get started

1. Install the Bitwarden CLI with `brew install bitwarden-cli`. Cerrojo expects `/opt/homebrew/bin/bw`.
2. [Download the latest ZIP](https://github.com/jsred/cerrojo/releases/latest) ending in `-arm64.zip`, [verify it](#verify-a-download), unzip it and move **Cerrojo.app** to Applications. If macOS blocks it, review [Apple’s guidance](https://support.apple.com/en-us/102445).
3. Open Cerrojo and click the shield in the menu bar. Choose **Conectar en Terminal…** and select your account region, **bitwarden.com** or **bitwarden.eu**.
4. Follow the CLI prompts in Terminal. Sign in with your email, master password and second factor, or use a [personal API key](https://bitwarden.com/help/personal-api-key/). Keep credentials out of chat and issue reports.
5. Reopen the panel, choose **Comprobar conexión** if needed, and confirm with your fingerprint if you enabled Touch ID during email sign-in. An API key alone cannot unlock the vault.

### Unlock with Touch ID

**Already signed in?** Select **Usar Touch ID en esta Mac** and unlock once with your master password. Future opens, including after restarting the app, prompt for a fingerprint. Canceling keeps the vault locked.

To delete the saved session and revoke its CLI key, choose **⋯ → Desactivar Touch ID y bloquear** or sign out. Changing enrolled fingerprints, switching accounts or invalidating the session requires the master password again.

## Include 1Password in search

1. Connect Bitwarden as described above. Install 1Password for Mac and run `brew install --cask 1password-cli` to install its official CLI.
2. Unlock 1Password and [enable **Settings → Developer → Integrate with 1Password CLI**](https://developer.1password.com/docs/cli/app-integration/). If you have multiple accounts, select one with `op signin` in Terminal.
3. In Cerrojo, select **⋯ → Incluir 1Password**. After unlocking Bitwarden, approve the request in 1Password if prompted. Cerrojo remembers this preference.

**Todas las bóvedas** searches both providers and labels each result with its source. You can filter by provider or vault. Folders apply only to Bitwarden. If 1Password is unavailable, choose **Continuar solo con Bitwarden** and retry with **⌘R**. Uncheck **Incluir 1Password** to stop querying it.

Cerrojo looks for `op` at `/opt/homebrew/bin/op` and `/usr/local/bin/op`. It lists only Login items from the selected account and requests the chosen field by ID when you copy it. The 1Password app handles authorization. Cerrojo does not store your 1Password credentials or session. Hiding or locking Cerrojo discards both indexes. Locking or signing out of Cerrojo leaves the 1Password session alone.

## Browse vaults and folders

Use **Todas las bóvedas** to switch to **Mi bóveda** (personal logins) or an organization. Choose a personal or shared folder under **Todas las carpetas**. Nested folders show their full path, such as `Equipo/Apps`. Each folder shows only its direct logins.

Switching vaults keeps your search and resets the folder. Sync keeps your selection if it still exists. Hiding or locking the panel clears the selection.

## Keyboard shortcuts

| Action | Shortcut |
| --- | --- |
| Show or hide Cerrojo from any app | ⌃⌥B |
| Select a result | ↑ or ↓ |
| Copy password | ↩ or double-click |
| Copy username | ⌘↩ |
| Copy a one-time code, if configured and available on your plan | ⌥↩ |
| Generate and copy a 24-character password | ⌘G |
| Sync Bitwarden and refresh 1Password if enabled | ⌘R |
| Hide the panel | Esc |
| Lock immediately | ⌘L |

Only ⌃⌥B is global. The generator does not save passwords. Keep the official client for editing, autofill, passkeys and logins that require a master password reprompt. Use **Cerrar sesión de Cerrojo…** to sign out of this profile.

## Security and limits

- The CLI profile lives in `~/Library/Application Support/Cerrojo/Bitwarden`, separate from your default CLI profile. It stays signed in until you sign out. Cerrojo starts no HTTP service.
- Unlock sends the master password through a pipe. Cerrojo does not write it to disk. The session key is passed as `BW_SESSION` to CLI commands that need it. A sufficiently privileged process could read memory or environment variables.
- Listing Bitwarden logins produces decrypted records. A short-lived process filters them to IDs, names, usernames, domains, favorite flags and references to organizations and folders. Cerrojo loads organization and folder names separately. Passwords and codes are requested by ID when copied. Memory erasure of every temporary copy cannot be guaranteed.
- **Persistent Touch ID is optional.** Cerrojo stores the HPKE-encrypted CLI session key in `cerrojo-session.sealed` inside its private CLI profile. This Mac’s Secure Enclave protects the decryption key with the [fingerprints enrolled at setup](https://developer.apple.com/documentation/security/secaccesscontrolcreateflags/biometrycurrentset). Any of those fingerprints can authorize access. Approve only prompts you initiated.
- Hiding the panel clears the index. With persistent Touch ID enabled, it also drops the in-memory session key. After five minutes, sleep, screen lock or ⌘L, Cerrojo locks and retains the encrypted session. The underlying CLI session remains valid, so an exposed copy of the key would still work until revoked.
- **Without persistence**, Touch ID can resume the in-memory session for up to five minutes. Without biometrics, hiding the panel locks it. Sleep, screen lock and manual lock revoke the temporary session.
- Clipboard entries are marked concealed, transient and local. Cerrojo clears them after 30 seconds if the clipboard has not changed. Clipboard managers may retain copies.
- Right-click the menu bar icon and select **Abrir al iniciar sesión** to start Cerrojo in the menu bar when you log in. If macOS needs approval, select the option again to open System Settings.
- **Ver última versión en GitHub…** locks the vault and opens the releases page in your browser. You install updates manually.

## Verify a download

Save the ZIP and its matching `.zip.sig` and `.zip.sha256` files in Downloads. From a trusted checkout of this repository, run the following with the downloaded filename. This checks the Ed25519 signature using the public key in `Info.plist`. The second command checks the SHA-256 checksum.

```sh
archive="$HOME/Downloads/Cerrojo-1.3.0-arm64.zip"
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

Tests use simulated Bitwarden and 1Password logins, an isolated clipboard and a temporary signed-out Bitwarden CLI profile. [CI](https://github.com/jsred/cerrojo/actions/workflows/ci.yml) builds on macOS and reports Swift coverage. Run `./release.sh prepare` to package a local ZIP. Maintainers use Sparkle’s signing tools at release time only. The app ships without Sparkle.

[MIT License](LICENSE) · Also by the author [Compás](https://github.com/jsred/compas) and [Minuto](https://github.com/jsred/minuto).

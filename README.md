<p align="right"><strong>English</strong> · <a href="README.es.md">Español</a></p>

<p align="center"><img src="assets/icon.svg" width="88" height="88" alt="Cerrojo"></p>
<h1 align="center">Cerrojo</h1>
<p align="center">Search Bitwarden and 1Password logins, notes and cards from your Mac’s menu bar.</p>
<p align="center">
  <a href="https://github.com/jsred/cerrojo/releases/latest"><strong>Download for macOS</strong></a>
  · Apple Silicon · macOS 14 or later · <a href="LICENSE">MIT</a>
</p>

<p align="center"><img src="assets/panel.png" width="490" alt="Cerrojo showing fictional Bitwarden and 1Password logins together, with provider names beside each result."></p>

Press **Control + Option + B** from any app and search by title, type, username or domain. Press **Return** to copy a login password, **⌘I** to view details or **⌘N** to create an item.

Select a login or card and click **Fijar** or press **⌘P** to keep the floating window visible while you switch apps. Use **⌘K** in results or details to copy a private link for someone who already has access.

**Bitwarden is required.** 1Password is optional. The interface is in Spanish.

> [!IMPORTANT]
> Cerrojo is experimental and has not been independently audited. The app is ad hoc signed and has not been notarized by Apple. Review the [security notes](docs/security.md) and try a test account first.

## Get started

1. Install the [Bitwarden CLI](https://bitwarden.com/help/cli/) with `brew install bitwarden-cli`.
2. Download the [latest release](https://github.com/jsred/cerrojo/releases/latest) (`-arm64.zip`, `.zip.sig` and `.zip.sha256`). [Verify the ZIP](docs/security.md#verify-a-download), unzip it and move **Cerrojo.app** to Applications.
3. Open Cerrojo, click the shield in the menu bar and choose **Conectar en Terminal…**. Choose your region and [sign in to Bitwarden](docs/usage.md#connect-bitwarden).
4. Press **⌃⌥B** to reopen the panel and unlock your vault. Press **⌘L** to lock it.

If macOS blocks the app, see [Apple’s instructions](https://support.apple.com/en-us/102445).

## Guides

- [Search, create items and use keyboard shortcuts](docs/usage.md#search-and-view-items)
- [Touch ID and automatic locking](docs/usage.md#unlock-with-touch-id)
- [1Password and the encrypted cache](docs/1password.md)
- [Build and test](docs/development.md)

[← Cerrojo](../README.md) · [Español](security.es.md)

# Security and limits

Cerrojo is experimental, ad hoc signed and has not been notarized by Apple or independently audited. Start with a test account.

## Verify a download

Save the ZIP and its matching `.zip.sig` and `.zip.sha256` files in Downloads. From a trusted checkout of this repository, run the following with the downloaded filename. This checks the Ed25519 signature using the public key in `Info.plist`. The last command checks the SHA-256 checksum.

```sh
archive="$HOME/Downloads/Cerrojo-1.7.0-arm64.zip"
swift Tools/verify.swift "$archive" "$archive.sig"
(cd "$HOME/Downloads" && shasum -a 256 -c "$archive.sha256")
```

## Bitwarden

- The CLI profile lives in `~/Library/Application Support/Cerrojo/Bitwarden`, separate from your default CLI profile. It stays signed in until you sign out. Cerrojo starts no HTTP service.
- When creating an item, Cerrojo sends the form contents to the selected CLI through an anonymous pipe. The CLI may return the decrypted item when confirming the save.
- Unlock sends the master password through a pipe. Cerrojo does not write it to disk. The session key is passed as `BW_SESSION` to CLI commands that need it. A sufficiently privileged process could read memory or environment variables.
- Listing Bitwarden items produces decrypted records. A short-lived process filters them to IDs, types, names, usernames, domains, favorite flags and references to organizations and folders. Cerrojo loads organization and folder names separately. Opening details requests one item by ID. Cerrojo discards the fields when you go back, hide or lock the panel. During an index refresh, login copy shortcuts fetch the current item and check its restrictions. Once the list is current, shortcuts request individual fields separately. Memory erasure of every temporary copy cannot be guaranteed.
- With persistent Touch ID, Cerrojo saves Bitwarden search metadata in `cerrojo-bitwarden-index.sealed` in the private profile. The index uses AES-GCM with a separate key bound to the account and Touch ID enrollment. It excludes passwords, notes, TOTP seeds and card details. Disabling or setting up Touch ID again or signing out removes the index.

## Touch ID

- **Persistent Touch ID is optional.** Cerrojo stores the HPKE-encrypted CLI session key in `cerrojo-session.sealed` inside its private CLI profile. This Mac’s Secure Enclave protects the decryption key with the [fingerprints enrolled at setup](https://developer.apple.com/documentation/security/secaccesscontrolcreateflags/biometrycurrentset). Any of those fingerprints can authorize access. Approve only prompts you initiated.
- Hiding the panel clears the decrypted index. With persistent Touch ID and the default lock setting, Cerrojo drops the session key when hidden or five minutes after unlocking. With other durations, the key remains in memory until Cerrojo locks. The encrypted session stays on disk. The underlying CLI session remains valid, so an exposed copy of the key would still work until revoked.
- **Without persistence**, under the default lock setting, Touch ID can resume the in-memory session for up to five minutes. Without biometrics, hiding the panel locks it. Sleep, screen lock and manual lock revoke the temporary session.

## Pinned items and private links

Pinning a login or card keeps Cerrojo open when you switch apps. The title stays visible, along with the username for logins. Each card button reads the item when you click it. Anyone using your Mac can copy the data until you close the window or Cerrojo locks. Pinning keeps the original lock deadline. Click the lock to end the session immediately.

Private links contain item identifiers and may include vault and account identifiers. Only people with access to the original item can open it. The 30-second timer clears the clipboard copy. Links you paste elsewhere remain usable while the recipient has access.

## Clipboard

Clipboard entries are marked concealed, transient and local. Cerrojo clears them after 30 seconds if the clipboard has not changed. Clipboard managers may retain copies.

## 1Password

The [encrypted cache](1password.md#encrypted-cache) and [manual session](1password.md#manual-1password-sign-in) can still provide access to data after you lock the 1Password app.

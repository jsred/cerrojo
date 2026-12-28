[← Cerrojo](../README.md) · [Español](development.es.md)

# Build and test

Install Xcode Command Line Tools and the Bitwarden CLI, then run from the repository root.

```sh
./test.sh
./build.sh
open build/Cerrojo.app --args --welcome
```

Tests use simulated Bitwarden and 1Password items, an isolated clipboard and a temporary signed-out Bitwarden CLI profile. [CI](https://github.com/jsred/cerrojo/actions/workflows/ci.yml) builds on macOS and reports Swift coverage. Run `./release.sh prepare` to package a local ZIP. Maintainers use Sparkle’s signing tools at release time only. The app ships without Sparkle.

[MIT License](../LICENSE) · Also by the author [Compás](https://github.com/jsred/compas) and [Minuto](https://github.com/jsred/minuto).

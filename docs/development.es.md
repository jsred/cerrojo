[← Cerrojo](../README.es.md) · [English](development.md)

# Desarrollo y pruebas

Con las herramientas de línea de comandos de Xcode y Homebrew instalados, ejecutá estos comandos desde la raíz del repositorio.

```sh
brew install bitwarden-cli
./test.sh
./build.sh
open build/Cerrojo.app --args --welcome
```

Las pruebas de creación, búsqueda y copia simulan las CLI de Bitwarden y 1Password y usan un portapapeles aislado. La prueba de la CLI oficial de Bitwarden usa un perfil temporal vacío. El comando de compilación genera `build/Cerrojo.app`. [GitHub Actions](https://github.com/jsred/cerrojo/actions/workflows/ci.yml) compila la app y mide la cobertura de las pruebas en macOS. Para preparar un ZIP local, ejecutá `./release.sh prepare`. Las herramientas de Sparkle se usan únicamente para firmar las publicaciones.

[Licencia MIT](../LICENSE) · Otros proyectos del autor [Compás](https://github.com/jsred/compas) y [Minuto](https://github.com/jsred/minuto).

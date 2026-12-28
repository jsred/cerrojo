#!/bin/zsh -f
set -euo pipefail
umask 077
helper="${0:A:h:h}/MacOS/Cerrojo"
dir="$HOME/Library/Application Support/Cerrojo/1Password"
if [[ ! -f "$dir/login.request" || ! -x "$helper" ]]; then
  echo 'Iniciá la conexión desde el menú de Cerrojo.'
  exit 1
fi
binary=/opt/homebrew/bin/op
if [[ ! -x "$binary" ]]; then binary=/usr/local/bin/op; fi
if [[ ! -x "$binary" ]]; then
  echo 'Instalá la CLI oficial de 1Password.'
  exit 1
fi
one_password() {
  /usr/bin/env -i HOME="$HOME" PATH=/usr/bin:/bin:/opt/homebrew/bin LANG=en_US.UTF-8 TERM="${TERM:-xterm-256color}" OP_CONFIG_DIR="$dir" OP_BIOMETRIC_UNLOCK_ENABLED=false OP_CACHE=false "$binary" "$@"
}
echo 'Cerrojo · Inicio manual con la CLI oficial de 1Password'
echo 'La sesión es independiente de la app de 1Password y vence tras 30 minutos de inactividad.'
echo 'La CLI guarda un perfil local con la Secret Key. Otros procesos de tu usuario podrían acceder a la sesión.'
read -r 'confirm?¿Continuar? [s/N] › '
[[ "$confirm" == [sS] ]] || exit 1
accounts=$(one_password account list --format json)
if [[ "${accounts//[[:space:]]/}" == '[]' ]]; then
  login=(account add --signin --raw)
else
  login=(signin --raw)
fi
if one_password "${login[@]}" | "$helper" --receive-1password; then
  echo 'Listo. Volvé a abrir Cerrojo y elegí Cargar 1Password.'
else
  echo 'No se pudo conectar. Volvé a iniciar sesión desde Cerrojo.'
  exit 1
fi

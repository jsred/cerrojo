#!/bin/zsh -f
set -euo pipefail
helper="${0:A:h:h}/MacOS/Cerrojo"
umask 077
dir="$HOME/Library/Application Support/Cerrojo/Bitwarden"
mkdir -p -m 700 "$dir"
cd "$dir"
vault() {
  /usr/bin/env -i HOME="$HOME" PATH=/usr/bin:/bin:/opt/homebrew/bin LANG=en_US.UTF-8 TERM="${TERM:-xterm-256color}" BITWARDENCLI_APPDATA_DIR="$dir" /opt/homebrew/bin/bw "$@"
}
echo 'Cerrojo · Conexión con la CLI oficial de Bitwarden'
if vault login --check >/dev/null 2>&1; then
  echo 'Ya estás conectado. Volvé a Cerrojo y elegí Comprobar conexión.'
  exit 0
fi
echo 'Elegí la región de tu cuenta. No ingreses contraseñas en este paso.'
echo '1   bitwarden.com'
echo '2   bitwarden.eu'
read -r 'region?Región [1/2] › '
case "$region" in
  1) domain=bitwarden.com ;;
  2) domain=bitwarden.eu ;;
  *) echo 'Cancelado.'; exit 1 ;;
esac
vault config server "$domain" >/dev/null
echo "Cuenta en $domain"
echo '1   Correo y contraseña maestra'
echo '2   Clave API personal de Bitwarden'
read -r 'mode?Método [1/2] › '
# Pipe the CLI session directly to the app only after explicit opt-in.
if [[ "$mode" == 1 && -x "$helper" ]]; then
  echo 'Touch ID permite guardar la sesión cifrada en esta Mac sin guardar la contraseña maestra.'
  read -r 'remember?¿Usar Touch ID en esta Mac? [s/N] › '
  if [[ "$remember" == [sS] ]]; then
    if vault login --raw | "$helper" --remember-login; then
      echo 'Touch ID listo. Volvé a abrir Cerrojo.'
      exit 0
    fi
    if vault login --check >/dev/null 2>&1; then
      vault lock >/dev/null
      echo 'La cuenta quedó conectada. Para activar Touch ID, desbloqueá una vez en Cerrojo.'
      exit 0
    fi
    echo 'No se pudo iniciar sesión. Verificá la región y el método de acceso.'
    exit 1
  fi
fi
# Discard stdout so a successful login cannot print a session token.
sign_in() {
  case "$mode" in
    1) vault login --raw ;;
    2)
      /usr/bin/env -i HOME="$HOME" PATH=/usr/bin:/bin:/opt/homebrew/bin LANG=en_US.UTF-8 BITWARDENCLI_APPDATA_DIR="$dir" /bin/zsh -f -c '
        set -eu
        read -r "BW_CLIENTID?client_id › " </dev/tty
        read -rs "BW_CLIENTSECRET?client_secret (oculto) › " </dev/tty
        echo >&2
        [[ -n "$BW_CLIENTID" && -n "$BW_CLIENTSECRET" ]] || exit 1
        export BW_CLIENTID BW_CLIENTSECRET
        exec /opt/homebrew/bin/bw login --apikey --raw --nointeraction
      ' ;;
    *) return 1 ;;
  esac
}
if sign_in >/dev/null; then
  vault lock >/dev/null
  echo 'Conexión lista. Volvé a Cerrojo y elegí Comprobar conexión.'
else
  echo 'No se pudo iniciar sesión. Verificá la región y el método de acceso.'
  exit 1
fi

"""Run the Terminal workflow against isolated CLI and receiver fixtures."""
from pathlib import Path
import os
import subprocess
import tempfile

with tempfile.TemporaryDirectory(prefix="Cerrojo test ") as root:
    home = Path(root)
    profile = home / "Library/Application Support/Cerrojo/1Password"
    profile.mkdir(parents=True)
    (profile / "login.request").touch()
    script = home / "Resources/Conectar-1Password.command"
    helper = home / "MacOS/Cerrojo"
    cli = home / "op"
    script.parent.mkdir()
    helper.parent.mkdir()
    src = Path(script.name).read_text()
    script.write_text(src.replace("binary=/opt/homebrew/bin/op", 'binary="$HOME/op"'))
    cli.write_text("""#!/bin/zsh -f
set -eu
[[ "$OP_CONFIG_DIR" == "$HOME/Library/Application Support/Cerrojo/1Password" ]]
[[ "$OP_BIOMETRIC_UNLOCK_ENABLED" == false && "$OP_CACHE" == false ]]
[[ -z "${OP_SESSION-}" && -z "${BW_SESSION-}" && -z "${OP_SERVICE_ACCOUNT_TOKEN-}" ]]
if [[ "$*" == 'account list --format json' ]]; then
  if [[ -f "$HOME/added" ]]; then echo '[{"test":true}]'; else echo '[]'; fi
elif [[ -f "$HOME/added" ]]; then
  [[ "$*" == 'signin --raw' ]]
  echo 'fixture-renewal'
else
  [[ "$*" == 'account add --signin --raw' ]]
  touch "$HOME/added"
  echo 'fixture-initial'
fi
""")
    helper.write_text("""#!/bin/zsh -f
set -eu
[[ "$*" == '--receive-1password' ]]
read -r token
if [[ -f "$HOME/received" ]]; then
  [[ "$token" == fixture-renewal ]]
else
  [[ "$token" == fixture-initial ]]
  touch "$HOME/received"
fi
""")
    for binary in (cli, helper, script):
        binary.chmod(0o700)
    for _ in range(2):
        result = subprocess.run([script], input=b"s\n", capture_output=True, timeout=10,
                                env=dict(HOME=root, PATH="/usr/bin:/bin", BW_SESSION="unrelated",
                                         OP_SERVICE_ACCOUNT_TOKEN="unrelated", OP_SESSION="unrelated"))
        if result.returncode or b"fixture-" in result.stdout + result.stderr:
            raise SystemExit("Manual login failed or printed a session")
    assert (home / "received").exists()
print("Passed isolated Terminal enrollment and renewal without printing session tokens.")

"""Exercise the shipped executable without opening a vault or launching a window."""
import json
import os
from pathlib import Path
import subprocess
import sys

binary = Path(sys.argv[1]) / "Contents/MacOS/Cerrojo"
for asset in ("mark-github-16.svg", "Octicons-LICENSE"):
    if (binary.parent.parent / "Resources" / asset).read_bytes() != (Path("assets") / asset).read_bytes():
        sys.exit(f"Incorrect bundled asset: {asset}")
if not os.access(binary.parent.parent / "Resources/Conectar-1Password.command", os.X_OK):
    sys.exit("Missing executable 1Password sign-in script")
identifier = "11111111-1111-4111-8111-111111111111"
item = dict(id=identifier, name="Demo", type=1, reprompt=0, notes="private",
            login=dict(username="test", password="secret", totp="seed",
                       uris=[dict(uri="https://demo.invalid/hidden?value=private")]))
locations = dict(organizationId=identifier, folderId=identifier, collectionIds=[identifier])
note = dict(item, type=2, name="Note", notes="secret body")
card = dict(item, type=3, name="Visa", card=dict(number="secret", code="123"))
records = [item, note, card, dict(note, reprompt=1), dict(card, archivedDate="today"), dict(item, name="Work", **locations), dict(item, reprompt=1), dict(item, deletedDate="today")]
result = subprocess.run([binary, "--filter-items"], input=json.dumps(records).encode(),
                        capture_output=True, check=True, timeout=10)
expected = dict(id=identifier, category="LOGIN", title="Demo", username="test", domains=["demo.invalid"], favorite=False, collectionIds=[])
safe_note = dict(expected, title="Note", category="SECURE_NOTE", username="", domains=[])
safe_card = dict(safe_note, title="Visa", category="CREDIT_CARD")
if json.loads(result.stdout) != [expected, safe_note, safe_card, dict(expected, title="Work", **locations)] or result.stderr:
    sys.exit("Unexpected fields or diagnostic output from the search filter")
bad = subprocess.run([binary, "--filter-items"], input=b"invalid", capture_output=True, timeout=10)
if bad.returncode != 1 or bad.stdout or bad.stderr:
    sys.exit("Invalid input must fail without exposing data")
print("Verified the app launches and filters synthetic vault records.")

bad_login = subprocess.run([binary, "--remember-login"], input=b"invalid", capture_output=True, timeout=10)
if bad_login.returncode != 1 or bad_login.stdout or bad_login.stderr:
    sys.exit("Login helper must reject malformed sessions silently")

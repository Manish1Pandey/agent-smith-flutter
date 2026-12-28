"""Makes a settings file with new random secrets, and shows none of them.

python make_env.py               makes .env, for this computer
python make_env.py .env.hosted   makes another one, for the server. Never use the same secrets in both.
"""
import os
import secrets
import sys
from pathlib import Path

here = Path(__file__).parent
file = here / (sys.argv[1] if len(sys.argv) > 1 else ".env")
if not file.name.startswith(".env") or file.name == ".env.example" or file.parent != here:
    raise SystemExit("The name must start with .env, because only those files are kept out of git and out of the image.")
text = (here / ".env.example").read_text(encoding="utf-8")
users = ",".join(f"{name}:{secrets.token_urlsafe(32)}" for name in ("asha", "ravi"))
text = text.replace("\nUSER_TOKENS=\n", f"\nUSER_TOKENS={users}\n").replace("\nDB_PASSWORD=\n", f"\nDB_PASSWORD={secrets.token_urlsafe(32)}\n")
try:
    # O_EXCL refuses to replace a file that exists. 0o600 means that only you can read it.
    with os.fdopen(os.open(file, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w", encoding="utf-8") as out:
        out.write(text)
except FileExistsError:
    raise SystemExit(f"{file.name} exists already, and nothing was changed.")
print(f"{file.name} is ready, with new secrets for asha and ravi. Open it in an editor when you need one. Do not send it to anyone.")

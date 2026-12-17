"""Check that our Google Play service account can reach each client's app.

Run by .github/workflows/play-check.yml. Reads the service-account JSON from
the PLAY_SERVICE_ACCOUNT_JSON environment variable (a GitHub secret, never a
file in the repo) and the client ids from CLIENTS (comma separated, empty =
all). For each client it opens and then deletes a Play "edit" for the app's
package: the same first call fastlane makes before an upload, and it changes
nothing in Play Console.

Prints JSON: {"serviceAccountEmail", "checkedAt", "clients": {id: {...}}}
with a status per client:
  connected       our account can release this app
  app_missing     Play doesn't know this package (create the app in Play Console
                  and upload the first AAB by hand), or we aren't invited to it
  no_access       the app exists but our account has no permission on it
  api_disabled    Google Play Android Developer API is off in our Cloud project
  bad_key         the secret is not a valid service-account key
  not_configured  the PLAY_SERVICE_ACCOUNT_JSON secret is missing
  error           anything else (message says what)
"""

import json
import os
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
API = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications"
SCOPE = "https://www.googleapis.com/auth/androidpublisher"


def now() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def client_ids() -> list[str]:
    wanted = [c.strip() for c in os.environ.get("CLIENTS", "").split(",") if c.strip()]
    if wanted:
        return wanted
    return sorted(d.name for d in (ROOT / "clients").iterdir()
                  if d.is_dir() and not d.name.startswith("_") and (d / "config.json").exists())


def package_of(cid: str) -> str | None:
    f = ROOT / "clients" / cid / "config.json"
    if not f.exists():
        return None
    return json.loads(f.read_text(encoding="utf-8")).get("android", {}).get("applicationId")


def classify(code: int, body: str, email: str) -> tuple[str, str]:
    low = body.lower()
    if "has not been used" in low or "is disabled" in low or "service_disabled" in low:
        return "api_disabled", "Turn on 'Google Play Android Developer API' in our Google Cloud project."
    if code == 404 or "package not found" in low:
        return "app_missing", ("Play can't find this package. Create the app in Play Console and upload the "
                               f"first AAB by hand, and make sure {email} is invited to it.")
    if code in (401, 403):
        return "no_access", (f"Our account has no permission on this app. In Play Console → Users and permissions, "
                             f"invite {email} and give it release + store listing permissions for this app.")
    return "error", f"Play API answered HTTP {code}: {body[:200]}"


def main() -> None:
    out = {"serviceAccountEmail": "", "checkedAt": now(), "clients": {}}
    ids = client_ids()
    raw = os.environ.get("PLAY_SERVICE_ACCOUNT_JSON", "").strip()

    def all_as(status: str, message: str) -> None:
        for cid in ids:
            out["clients"][cid] = {"status": status, "message": message,
                                   "package": package_of(cid), "checkedAt": out["checkedAt"]}

    if not raw:
        all_as("not_configured", "The repository secret PLAY_SERVICE_ACCOUNT_JSON is not set yet.")
        print(json.dumps(out, indent=2))
        return
    try:
        info = json.loads(raw)
        out["serviceAccountEmail"] = info.get("client_email", "")
        from google.oauth2 import service_account
        from google.auth.transport.requests import AuthorizedSession
        creds = service_account.Credentials.from_service_account_info(info, scopes=[SCOPE])
        session = AuthorizedSession(creds)
    except Exception as e:  # noqa: BLE001 - any failure here means the key itself is unusable
        all_as("bad_key", f"The secret is not a usable service-account JSON key ({type(e).__name__}).")
        print(json.dumps(out, indent=2))
        return

    email = out["serviceAccountEmail"]
    for cid in ids:
        pkg = package_of(cid)
        row = {"package": pkg, "checkedAt": now()}
        if not pkg:
            row.update(status="error", message=f"clients/{cid}/config.json has no android.applicationId")
        else:
            try:
                r = session.post(f"{API}/{pkg}/edits", json={}, timeout=30)
                if r.status_code == 200:
                    edit = r.json().get("id")
                    if edit:
                        session.delete(f"{API}/{pkg}/edits/{edit}", timeout=30)
                    row.update(status="connected", message="Our account can upload releases and the store listing.")
                else:
                    status, message = classify(r.status_code, r.text, email)
                    row.update(status=status, message=message)
            except Exception as e:  # noqa: BLE001
                msg = str(e)
                if "invalid_grant" in msg or "Invalid JWT" in msg:
                    row.update(status="bad_key", message="Google rejected the key (deleted or wrong). Create a new JSON key.")
                else:
                    row.update(status="error", message=f"{type(e).__name__}: {msg[:200]}")
        out["clients"][cid] = row
        print(f"{cid:16} {pkg or '-':32} {row['status']}", file=sys.stderr)

    print(json.dumps(out, indent=2))


if __name__ == "__main__":
    main()

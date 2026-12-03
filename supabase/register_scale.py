"""Register a Miqdar scale in Supabase: its own login and its row in public.scales.

Run on the Mac, where the Supabase CLI is logged in:
    python3 supabase/register_scale.py mac-sim --name "Simulated scale" --env .env
    python3 supabase/register_scale.py miqdar-1 --name "Miqdar scale" --env supabase/scale_miqdar-1.env

It writes SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, MIQDAR_SCALE_ID, MIQDAR_SCALE_EMAIL and
MIQDAR_SCALE_PASSWORD into the given env file (replacing earlier values). put_scale_online.sh copies
the real scale's file to the Pi as ~/Miqdar/scale_cloud.env. Never commit them. Running it again for the same id gives the
scale a new password.
"""
from __future__ import annotations

import argparse
import secrets
from pathlib import Path

import supa


def set_env_values(path: Path, values: dict[str, str]) -> None:
    lines = path.read_text().splitlines() if path.exists() else []
    kept = [ln for ln in lines if ln.split("=", 1)[0].strip() not in values]
    if kept and kept[-1].strip():
        kept.append("")
    kept.append("# Miqdar scale in Supabase (supabase/register_scale.py)")
    kept += [f'{k}="{v}"' for k, v in values.items()]
    path.write_text("\n".join(kept) + "\n")
    path.chmod(0o600)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("scale_id", help="lowercase letters, digits and dashes, e.g. miqdar-1")
    parser.add_argument("--name", default="Miqdar scale", help="shown to the phone after linking")
    parser.add_argument("--env", required=True, type=Path, help="env file to write the scale's login into")
    args = parser.parse_args()

    admin = supa.admin_key()
    email = f"scale-{args.scale_id}@devices.miqdar.invalid"
    password = secrets.token_urlsafe(32)

    users = supa.request("GET", "/auth/v1/admin/users?per_page=1000", apikey=admin)
    existing = next((u for u in users["users"] if u.get("email") == email), None)  # type: ignore[index]
    if existing:
        user_id = existing["id"]
        supa.request("PUT", f"/auth/v1/admin/users/{user_id}", apikey=admin, body={"password": password})
        print(f"Scale {args.scale_id} already had a login; it has a new password now.")
    else:
        created = supa.request("POST", "/auth/v1/admin/users", apikey=admin, body={
            "email": email, "password": password, "email_confirm": True,
            "app_metadata": {"miqdar_role": "scale", "scale_id": args.scale_id},
        })
        user_id = created["id"]  # type: ignore[index]
        print(f"Created the login for scale {args.scale_id}.")

    supa.request(
        "POST", "/rest/v1/scales?on_conflict=id", apikey=admin,
        body={"id": args.scale_id, "device_user": user_id, "name": args.name},
        headers={"Prefer": "resolution=merge-duplicates"},
    )
    set_env_values(args.env, {
        "SUPABASE_URL": supa.project_url(),
        "SUPABASE_PUBLISHABLE_KEY": supa.publishable_key(),
        "MIQDAR_SCALE_ID": args.scale_id,
        "MIQDAR_SCALE_EMAIL": email,
        "MIQDAR_SCALE_PASSWORD": password,
    })
    print(f"Wrote the scale's login to {args.env}.")


if __name__ == "__main__":
    main()

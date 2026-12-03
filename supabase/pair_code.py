"""Prints a fresh pairing code for the scale in .env (MIQDAR_SCALE_ID), made with the scale's own login.

For tests only, standing in for the QR code on the scale's touchscreen (ticket #49):
    code=$(.venv/bin/python supabase/pair_code.py)
The code works once, for 10 minutes.
"""
from __future__ import annotations

import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_access  # noqa: E402
import supa  # noqa: E402

check_access.load_env()
key = os.environ["SUPABASE_PUBLISHABLE_KEY"]
token = supa.sign_in_with_password(key, os.environ["MIQDAR_SCALE_EMAIL"], os.environ["MIQDAR_SCALE_PASSWORD"])["access_token"]
print(supa.rpc(key, token, "scale_new_pair_code", {"p_scale_id": os.environ["MIQDAR_SCALE_ID"]})[0]["code"])  # type: ignore[index]

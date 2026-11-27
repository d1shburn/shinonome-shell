"""Encode one Wayland text selection as a single record."""
import json
import os
import sys

if os.environ.get("CLIPBOARD_STATE") not in {"sensitive", "clear", "nil"}:
    value = sys.stdin.buffer.read(262145)
    if value and len(value) <= 262144 and b"\0" not in value:
        try:
            text = value.decode("utf-8")
        except UnicodeDecodeError:
            pass
        else:
            print(json.dumps(text), flush=True)

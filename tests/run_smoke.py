"""Rauchtest: lädt alle Addon-Module gegen eine nachgebaute WoW-API (tests/smoke.lua)."""
import pathlib
import sys

from lupa import lua51

root = pathlib.Path(__file__).resolve().parent.parent
addon = str(root / "GoldScout")
src = (root / "tests" / "smoke.lua").read_text(encoding="utf-8")

lua = lua51.LuaRuntime()
runner = lua.execute('return function(src, d) return assert(loadstring(src, "smoke"))(d) end')
try:
    runner(src, addon)
except Exception as exc:  # noqa: BLE001
    print("SMOKE FAILED:", exc)
    sys.exit(1)

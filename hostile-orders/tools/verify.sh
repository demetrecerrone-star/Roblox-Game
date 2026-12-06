#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
output="${1:-HostileOrders.rbxlx}"

mapfile -d '' -t sources < <(find src tests -type f \( -name '*.lua' -o -name '*.luau' \) -print0 | sort -z)
luau-compile --null "${sources[@]}"
for test_file in tests/*.luau; do
  luau "$test_file"
done
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p 'test_*.py'
rojo build default.project.json -o "$output"
python3 - "$output" <<'PY'
import sys
import xml.etree.ElementTree as tree

root = tree.parse(sys.argv[1]).getroot()
assert root.tag == "roblox"
items = {(item.get("class"), item.findtext('./Properties/string[@name="Name"]')) for item in root.iter("Item")}
assert ("Script", "Foundation") in items
assert {("LocalScript", name) for name in ("Camera", "MatchHud")} <= items
assert {
    ("ModuleScript", name)
    for name in ("Config", "Match", "MatchRules", "Arsenal", "ProfileService", "Progression", "MapService",
                 "CombatService", "MovementService", "RangeService")
} <= items
print("Place XML contains the expected scripts and modules.")
PY

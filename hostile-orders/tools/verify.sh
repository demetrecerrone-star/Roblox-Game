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
for suite in audio_client campaign_cast campaign_dialogue campaign_geometry campaign_runtime character_motion client_ui combat controller_feedback equipment infected_motion infected_wardrobe map_geometry map_spawn_safety operators range_runtime weapon_actions weapon_presentations weapon_sights zombies_cross zombies_geometry zombies_reconnect zombies_runtime; do
  lune run "tests/roblox_offline/$suite.luau"
done
rojo build default.project.json -o "$output"
python3 - "$output" <<'PY'
import sys
import xml.etree.ElementTree as tree

root = tree.parse(sys.argv[1]).getroot()
assert root.tag == "roblox"
items = {(item.get("class"), item.findtext('./Properties/string[@name="Name"]')) for item in root.iter("Item")}
assert ("Script", "Foundation") in items
assert {
    ("LocalScript", name)
    for name in ("ArenaReady", "Camera", "CampaignDialogue", "CharacterMotion", "ControllerFeedback", "GameAudio", "MatchHud",
                 "WeaponView", "ZombiesMotion")
} <= items
assert {
    ("ModuleScript", name)
    for name in ("Config", "Match", "MatchRules", "Arsenal", "ProfileService", "Progression", "MapService",
                 "CombatService", "MovementService", "RangeService", "CampaignService", "ZombiesService",
                 "PartyService", "QueueRules", "OperatorService", "SideModes", "MapPreview", "TeamMinimap", "TeammateMarkers", "CampaignLayouts",
                 "CampaignWorld", "CampaignActors", "CampaignCast", "CampaignCinematics", "CampaignGuidance", "SettingsRules", "CamouflageCatalog",
                 "TitleMenu", "LobbyMenu", "MenuBackdrop", "SettingsPanel", "SettingsController", "TouchLayout", "OperatorAppearance", "ChallengeRules", "AudioCatalog", "GameplayLook",
                 "WeaponActions", "WeaponSights", "RangePanel", "ResponsiveLayout", "TouchHudEditor", "DeploymentClasses", "MatchResults", "Scoreboard", "ZombiesCrossRules", "ZombiesCrossService",
                 "ZombiesReconnect", "ZombiesReconnectRules", "ZombiesReconnectService", "ZombiesLore", "ZombiesLoreCatalog", "ZombiesRecords", "ZombiesCombatHud", "InfectedAppearance", "InfectedVisualAssets", "RobloxModelAssets")
} <= items

def model_child(parent, name):
    return next(item for item in parent.findall("Item") if item.findtext('./Properties/string[@name="Name"]') == name)

server_templates = model_child(model_child(root, "ServerStorage"), "HostileOrdersModelTemplates")
shared = model_child(model_child(root, "ReplicatedStorage"), "HostileOrders")
weapon_templates = model_child(shared, "RobloxWeaponTemplates")
visual_classes = {"Model", "Folder", "MeshPart", "SurfaceAppearance", "Decal"}
for parent, models in (
    (server_templates, {"Soldier": 17, "SoldierAlt": 17, "Zombie": 15, "CityAirConditioner": 1, "CityGarbageBin": 1, "CityStreetLamp": 2}),
    (weapon_templates, {"weapon.pistol.01": 3, "weapon.shotgun.01": 2}),
    (shared, {"RobloxOperatorPreview": 17}),
):
    for name, count in models.items():
        template = model_child(parent, name)
        descendants = list(template.iter("Item"))
        assert template.attrib["class"] == "Model", name
        assert all(item.attrib["class"] in visual_classes for item in descendants), name
        assert sum(item.attrib["class"] == "MeshPart" for item in descendants) == count, name
        for item in descendants:
            if item.attrib["class"] == "MeshPart":
                assert item.findtext('./Properties/bool[@name="CanQuery"]') == "false", name
print("Place XML contains the expected scripts, modules, and Roblox visual models.")
PY

# Hostile Orders

Original Roblox FPS for private testing in Experience 4. The game sources and workflows live on the `hostile-orders` branch. The design is indexed in the [master manifest](https://docs.google.com/document/d/1bydwJZG_Zu4fDPiid7KXFbnQVFeQj8u7FzgkWWpTA3s/edit).

## Current build

- Standard and Hardcore 5v5 Team Deathmatch, local parties and queues, streamed arena readiness, map voting, five multiplayer grayboxes and a solo firing range.
- 45 fictional weapons, attachment eligibility and loadout editing, ten operators, equipment and perks, rank and Prestige, Blackout mastery and leased save data.
- Solo Zombies preview with three grayboxes, wave progression, quests and extraction. Four-player logic is covered in simulation. Co-op gameplay still needs integration.
- Twelve solo campaign graybox chapters with objectives, evidence, checkpoints, difficulty and subtitle sequences. Final environments, animations, audio and device playtests are pending.

## Build and verify

Install Rojo 7.7.1, Luau 0.749, Lune 0.11.2 and Python 3. Run `tools/verify.sh` from this project directory. It compiles all Luau, runs rule tests and offline runtime fixtures, and produces `HostileOrders.rbxlx`. GitHub Actions attaches the verified file as `HostileOrders-build-only`.

The offline fixtures check Match orchestration, profile storage behavior, controls, combat and generated geometry. Roblox Studio multiplayer sessions, live DataStore validation and Android/Xbox playtests are release gates.

## Private playtest

The only release destination is universe `10777926426`, start place `140058432352225`. Set `HOSTILE_ORDERS_ROBLOX_API_KEY` to an Open Cloud key with `universe-places:write` restricted to Hostile Orders. The connection job verifies the destination, private audience and exact key scope. The release workflow checks that audience immediately before uploading the verified artifact to the scoped Place Publishing API.

The `hostile-orders-save-*` tag or exact branch commit message `Save a private Hostile Orders revision` requests an unpublished revision. The `hostile-orders-playtest-*` tag or exact branch commit message `Publish the private Hostile Orders playtest` requests a playable private revision. Check the place’s Version History in Creator Dashboard to confirm the new version and restore a prior version if needed. Version 8 was the last recorded revision before the Hostile Orders playtest. Roblox retains prior revisions without expanding the release key’s scope.

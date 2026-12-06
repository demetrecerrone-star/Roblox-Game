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

The only release destination is universe `10777926426`, start place `140058432352225`. The repository secret `HOSTILE_ORDERS_ROBLOX_API_KEY` holds an Open Cloud key scoped to Hostile Orders with Assets Read and Write. The connection job verifies authenticated access. The release workflow checks the private audience, records the prior published version and validates the exact artifact before an upload.

The `hostile-orders-save-*` tag or exact branch commit message `Save a private Hostile Orders revision` requests an unpublished revision. The `hostile-orders-playtest-*` tag or exact branch commit message `Publish the private Hostile Orders playtest` requests a playable private revision. Roblox version history records both the saved build and the rollback point.

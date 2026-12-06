# Hostile Orders

Original Roblox FPS for private testing in Experience 4. The game sources and workflows live on the `hostile-orders` branch. The design is indexed in the [master manifest](https://docs.google.com/document/d/1bydwJZG_Zu4fDPiid7KXFbnQVFeQj8u7FzgkWWpTA3s/edit).

## Current build

- Standard and Hardcore 5v5 Team Deathmatch, local parties and queues, streamed arena readiness, map voting, and five multiplayer maps with distinct landmarks. The results screen shows the earned XP breakdown, rank and weapon progression, unlocks, challenge progress and reward save status. The solo firing range has adjustable stationary or moving targets, Standard and Hardcore target health, unlimited reserve ammo, and live damage, accuracy and time-to-down readouts. Test eligible loadout drafts from Gunsmith without saving the class.
- 45 fictional weapons, attachment eligibility and loadout editing, ten operators, equipment and perks, rank and Prestige, and equippable Blackout and other earned weapon finishes. Gunsmith and operator selection have generated 3D previews. First-person presentation includes weapon inspection, holster and draw transitions, and distinct empty reloads. Three daily and five weekly challenges rotate on UTC boundaries.
- In multiplayer, **Change Class** opens a quick picker from the match menu or redeployment screen. It shows your equipped class and your selection for the next spawn. On Xbox use D-pad Left during redeployment. On keyboard use **K**.
- In Standard Team Deathmatch, the minimap shows arena landmarks, your direction and teammate elevations. The HUD names your current area and shows whether your lethal and tactical equipment are available. Xbox shows the corresponding bumper for each item.
- The multiplayer scoreboard ranks each faction by personal score. Eliminations are worth 100 points and assists are worth 50. The board keeps departed players' stats through results and updates their status if they reconnect.
- Three Zombies maps for solo or two to four players. Invite a private party or opt into the same-server co-op queue. Live Hostile Orders servers also offer an experimental cross-server queue for compatible players. Squads share waves and extraction, while players have individual credits, loadouts and rewards. Field Records presents evidence collected during a run. Completing a site's quest unlocks its records in the player's Lore Archive. Existing sessions support teammate revival, next-wave redeployment, and same-server reconnect. A reconnect offer can return players from another server to a reserved squad server while their original session and seat are still active. Squads can invite lobby players into open seats before round five. All eight infected have distinct movement and attack poses.
- Twelve solo campaign chapters with authored environments, objectives, evidence, checkpoints, and four difficulty settings. Opening and closing scenes have named operator and civilian outfits, dialogue gestures, captions, skip controls, and static framing with reduced motion enabled. Gameplay escorts and guards have distinct costumes. Under Audio settings, **Read campaign dialogue** enables optional synthetic speech for authored lines. Speech uses a bounded request rate and leaves scene timing and subtitles independent of audio availability.
- Procedural character poses cover R6 and R15 traversal, with reduced-motion and first-person transition options. Subtitle, flash, controller aim and vibration, touch layout, and independent audio volumes save to the profile. **Settings → Look** lets players tune horizontal and vertical sensitivity separately for camera look, iron and reflex ADS, and magnified scopes. Existing sensitivity values carry forward on both axes.
- Iron sights use slim front posts, reflex optics have clear windows with centered dots, and magnified scopes show a round sight picture with a fine reticle and optic-specific zoom.

Original listing artwork lives in `assets/hostile-orders-thumbnail.jpg` and `assets/hostile-orders-icon.jpg`. The title screen displays the primary Black Harbor thumbnail and falls back to a text title while Roblox loads it.

Original audio source clips live in `assets/audio/`. Run `python3 tools/synthesize_audio.py` with ffmpeg installed to regenerate them. The client loads only assets granted to Experience 4 in `src/shared/AudioCatalog.lua`.

Inspect your equipped weapon with D-pad Down on Xbox, the configurable **INSPECT** button on Android, or **I** on keyboard. Inspection is a local animation and cancels when you aim, fire, reload, swap, sprint, or use equipment.

On Android, hold **FIRE** to keep shooting. Drag the firing thumb to aim, or aim with a second finger. Open **Settings → Touch Controls → Drag to Edit HUD** to move the action buttons at gameplay size and apply the layout to your profile.

## Build and verify

Install Rojo 7.7.1, Luau 0.749, Lune 0.11.2 and Python 3. Run `tools/verify.sh` from this project directory. It compiles all Luau, runs rule tests and offline runtime fixtures, and produces `HostileOrders.rbxlx`. GitHub Actions attaches the verified file as `HostileOrders-build-only`.

The offline fixtures check Match orchestration, profile storage, compact landscape controls and controller focus, combat and the weapon catalog, character motion, audio routing, camouflage, all twelve Campaign mission flows, and solo and co-op Zombies behavior. Live Roblox multiplayer, live DataStore validation, Android and Xbox playtests, and final animation and audio are release gates. The cross-server queue and reconnect flow still need a smoke test with players in live Roblox servers.

## Private playtest

The only release destination is universe `10777926426`, start place `140058432352225`. Set `HOSTILE_ORDERS_ROBLOX_API_KEY` to an Open Cloud key with `universe-places:write` restricted to Hostile Orders. The connection job verifies the destination, private audience and exact key scope. The release workflow checks that audience immediately before uploading the verified artifact to the scoped Place Publishing API.

The `hostile-orders-save-*` tag or exact branch commit message `Save a private Hostile Orders revision` requests an unpublished revision. The `hostile-orders-playtest-*` tag or exact branch commit message `Publish the private Hostile Orders playtest` requests a playable private revision. Check the place’s Version History in Creator Dashboard to confirm the new version and restore a prior version if needed. Version 8 was the last recorded revision before the Hostile Orders playtest. Roblox retains prior revisions without expanding the release key’s scope.

# GZ: Feature Plan

Last updated for build 7 slice A (this file is the build 6 summary at the end; it supersedes older lines above where they disagree). (Living doc: the Claude Docs copy "GZ: Feature Plan" is the master; this file travels with the zip so you can share one thing.)

## Vision
GZ is a top-down, grid-based survival shooter for phones: build a base by day, hold it against a zombie horde at night.
- **Defense is layout.** Zombies take the cheapest path and only break walls when that pays.
- **Infinite ammo, finite magazines.** Reload timing creates the tension.
- **Growth has a cost.** Every stat point you take makes zombies slightly stronger, and the horde grows each night.
- **Thumb-first.** Everything works with two thumbs on a landscape phone.

## Core loop
1. **Day:** spend money on blocks, upgrades, guns. Wall HP resets at dawn.
2. **Skip day:** start the night early at any time.
3. **Night:** horde spawns and attacks; shoot, reload, hold the walls; earn money per kill.
4. **Dawn:** clearing the horde pays **10 + (day x 10)**. Player gets 3 stat points; every 5th night, a roguelike bonus (pick 1 of 2-3).

Fail a night: optional ad to retry it, otherwise the run resets (roguelike; endless; nothing carries over for now).

## Player
- Left stick moves; right stick aims and fires (night only); Reload button + auto reload when empty.
- **Aim guide (build 4):** a faded laser from the gun, drawn over walls (bullets fly over player walls; walls only stop zombies). Loose guns (Rapid, Scatter) show a cone as wide as their spread. Length = **Laser sight** upgrade: 20% of the gun's range per level, level 1 to 5 (100%), starting at level 1. The upgrade is not buyable yet (needs the upgrade screen); `laser_level` is in `weapons.json`.
- Hotbar: 5 weapon slots at night.
- The 3 nightly stat points go to **Health, Vision, Trigger speed** (attack speed, capped by the gun's firing speed). Damage and accuracy are weapon stats. Movement speed comes only from roguelike bonuses.

## Difficulty scaling (tunable: `data/scaling.json`)
- Each player stat point gives every zombie one point, rolled at random across its five stats.
- A zombie point is worth `player_point_value x zombie_point_ratio` of the base stat (10% x 10% = 1%).
- **Horde size (build 3):** `start_count + per_night x (night-1)^growth_exponent`, capped by `max_count`. Defaults 5 + 2 per night (was 6 + 3, which felt too fast). Night 4 = 11, night 10 = 23.
- `zombie.free_points_per_night` can add zombie stat growth independent of the player.
- Known gap: until the stat screen and weapon upgrades exist the player gets no power spike while the horde keeps growing, so the early game will feel unfair past night 3-4. The stat screen + upgrades are the next slice.

## Zombies
Melee, short-sighted, break walls when they cannot see a way in. Stats: attack speed, damage, health, running speed, vision (5 cells to start).
They plan a route inside the cells they can see; walking into a block costs the time to break it; they commit to a route until it ends, they get stuck, or the player moves far away. Light separation steering stops stacking. Variants (breaker, runner, tank, spitter) are ideas, not commitments.

## Building
- Blocks are bought per placement and placed anywhere on screen.
- Day hotbar: search box + a row you **drag to scroll** (fixed in build 3). Tap to select, tap again to deselect, tap grid to place, drag paints.
- Sell tool: 70% refund.
- Block HP resets and destroyed blocks return at dawn; the player is moved to the nearest free cell if one returns on top of them.

| Block | Cost | HP |
|---|---|---|
| Wood | $10 | 60 |
| Stone | $25 | 160 |
| Metal | $60 | 400 |

**Gates** (passable versions, ~40% dearer): the player and bullets pass, zombies must break them.

## Weapons
Start with a pistol; carry up to 5. Per-gun upgrades (firing speed, damage, distance, projectile speed, projectile count, reload speed, magazine size, accuracy). Buy another pistol, then upgrade a pistol into a type:
- **Sniper:** long and lean sprite; high damage and range, slow fire. **Pierces 5 tiles (build 3):** after hitting the first zombie the bullet keeps going for 5 tiles and hits every zombie in that stretch, however many there are. Walls still stop it.
- **Rapid** (was Assault Rifle): medium rifle sprite; base spread raised to 8 degrees in build 3.
- **Scatter** (was Shotgun): bulky sprite; 7 pellets, short range.
- Pistol: small handgun sprite. Sprites change with the weapon and swing up when you switch.

| Gun | Damage | Shots/s | Range | Projectiles | Mag | Reload | Spread |
|---|---|---|---|---|---|---|---|
| Pistol | 12 | 3.0 | 420 | 1 | 12 | 1.3 | 3 |
| Rapid | 9 | 8.0 | 520 | 1 | 30 | 1.8 | 8 |
| Scatter | 8 each | 1.1 | 260 | 7 | 6 | 2.2 | 12 |
| Sniper | 60 | 0.8 | 900 | 1 (pierce 5 tiles) | 5 | 2.4 | 0.5 |

**Bullet hitboxes (build 4, `bullet_radius`):** Rapid 2 px (smallest), Scatter 3 (small), Pistol 4 (normal), Sniper 10 (large, to reward using it).

## Economy
In: kills ($1 + $1 per 30 zombie points), nightly reward. Out: blocks (per placement), upgrades, guns. Selling returns 70%. If income stalls mid-game, add more things to spend on (stronger walls, gates, traps, turrets) rather than a bigger reward.

## Roguelike bonuses
Every 5 nights, pick 1 of 2-3 random: poison damage over time, movement speed, money boost, more TBD.

## Data and modding
JSON in `data/`: `config.json` (rules, zombie base stats), `scaling.json` (difficulty), `blocks.json`, `weapons.json` (stats, sprite name, `pierce_tiles`). A same-named file in `user://data/` overrides.

## Mod mode (built in build 5)
- Main menu: Play, Mod mode, Quit.
- Mod mode is a sandbox ($5000, 10 stat points to start): free money, spawn zombies, god mode, all guns, hitbox toggles (player, zombies, bullets, blocks, zombie vision and route).
- In-game stat editor (form per JSON file, optional raw JSON), saved to a mod folder `user://mods/<name>/`.
- Mod data merges **per field** over the base JSON: a mod entry with the same id (e.g. `sniper`) overrides only the fields it lists; new ids are added. Mod sprites win over built-in ones. Several mods, last wins.
- Sprites are single images (no sheets), animated by code. Zombies and the player are small rigs (body, head, arms) so custom art can be one image per part, facing right. Image upload depends on a file picker working on phones (to verify).

## Ideas (to judge later, not committed)
Reasons to stay active during the day instead of skipping it:
1. **Protect a core.** A base core with HP that zombies also target, so kiting forever fails and walls matter.
2. **Scavenge runs.** Loot and resources outside the base hidden by fog; farther = more reward, but daytime stragglers and a day timer.
3. **Income buildings.** Generators or farms that pay at dawn if they survive; zombies attack them.
4. **Merchant and bench.** Daytime-only shop with rotating stock for guns, upgrades and one-offs.
5. **Defensive spending.** Traps, turrets, stronger wall tiers.
Plus: zombie variants (breaker, runner, tank, spitter) and a night timer or reinforcements to stop endless kiting.

## Fog of war and visuals
- **Ground (build 4):** endless dirt with randomised brown and green patches, no textures, generated per chunk so it is stable.
- **Zombies (build 4):** body, head, eyes and two arms; they turn smoothly toward where they walk, arms swing while walking and thrust when they hit.
Vision stat = blocks you see past the fog edge; night is a blue tint. Fog itself not built yet.

## Status (build 5)
**Built:** twin sticks, magazines/reload, four guns with distinct sprites and aim line, sniper pierce, grid + blocks + gates, day/night loop, short-sighted zombies, money, dawn restore, death overlay with retry / new run, JSON config incl. scaling.json.
**Added in build 5:** main menu and pause menu; Upgrades screen (stat points: Health, Vision, Trigger speed; per-gun upgrades including Laser sight; buy a pistol; evolve into Rapid, Scatter or Sniper); mod mode sandbox with hitbox toggles, per-field mod merge from `user://mods/`, in-game stat editor (form and raw JSON) and gun sprite replacement. Gun prices and upgrade steps are in `data/progression.json`: pistol $60, evolutions $120 / $120 / $180, upgrades start at $15-80 and grow per level. Trigger speed starts at 60% of a gun's firing speed and each point adds 10% up to 100%. Every stat point you take gives zombies a point too.
**Added in build 4:** zombie look and smooth turning, aim cone/laser over walls with laser sight level, bullet hitbox sizes, bullets fly over walls, dirt-and-grass ground.
**Fixed in build 3:** hotbar block row now drags to scroll; death screen is a full-screen centred overlay that cannot fall off-screen.
**Not built:** roguelike bonuses every 5 nights, fog of war, real ad, phone performance test.

## Open questions
- Does income keep up once upgrade prices exist, and does player power outgrow the horde?
- Pierce is measured as 5 tiles of flight after the first zombie hit. Say if you meant something else (e.g. also through blocks).
- Hundreds of zombies on a phone may need a shared flow field instead of per-zombie pathing.


## Build 6 (supersedes older lines above)
- **Aim guide:** every gun shows one straight red laser (length = Laser sight level). Only Scatter (several pellets) also shows a cone as wide as its spread. Rapid, Pistol and Sniper spread does not show.
- **Penetration is measured in zombie bodies** (a body = a zombie's width, 20 px) after the first hit, not tiles: Pistol 1.5, Rapid 1, Scatter 2, Sniper 10. New upgrade: Penetration, 5 levels, +80% of base each, so 5x at max. A headshot kill does not use up any penetration.
- **Headshot chance (player stat):** 1% per level, 25 levels (25% cap), 5 stat points per level. A headshot is an instant kill. Headshot levels do not give zombies points.
- **Vision and fog:** at night the player sees 5 tiles (+0.5 per Vision point). Beyond that is fog and zombies there are hidden. Walls do not block sight. Day is fully visible.
- **Hit feedback:** zombies and the player flash red when hit; zombies are shoved back (animation plus real movement). The gun stat Knockback (Pistol 35, Rapid 18, Scatter 20 per pellet, Sniper 90 px) has its own upgrade.
- **Slow on hit:** every zombie hit slows the player 10% for 1.5 s. It does not stack and the strongest slow wins. Slow is a sixth zombie stat that zombie points can raise.
- **Reload:** the reload upgrade cannot go below 0.2 s.
- **Upgrade screen:** pick a gun card (with its sprite), then upgrade it from a two-column grid. Guns also show their sprite on the hotbar.
- **Zombies no longer collide with the player body**; the player still collides with them. Being crowded is handled by slow, knockback and damage.

## Build 7 (also in build 6 zip)
- **Horde nights every 10th night:** 5x zombies, kill money x2, nightly reward x3, 5 stat points instead of 3, rain, darker tint, and player vision halved.
- **200 zombies on screen at most.** The rest of the horde waits as hidden data (already rolled, no sprite) and joins as zombies die. Zombies hidden by fog are not drawn.
- **Soldier sprites:** the player is now a picture (male or female soldier, placeholder art) chosen in the main menu, or a custom image you upload there. Pictures are swapped by file name, so mods can override them.
- Open: how a 200-zombie swarm runs on a real phone; I measured about 6 ms of physics per frame on a PC.


## Build 7, slice A (supersedes older lines)
- **Portrait/colour loading fix:** sprites that Godot has not imported yet (new PNGs never opened in the editor) are now read straight from the file, and a missing colour mask shows the plain picture instead of nothing. If a picture is still missing, the Godot output shows "GZ: sprite not found: <name>". If you still see no portrait after this, open the project once in the Godot editor so it imports the new PNGs.
- **Ground rebuilt as terrain tiles (64x64, 4 variants each, `sprites/tile_<floor>.png`, drawn by `tools/make_tiles.py`):** grass with blades and flowers, forest grass with leaf litter, dirt with pebbles, packed forest path, cave stone, water with ripples, asphalt, lane dashes, pavement slabs, weedy lots and ruined tiled floors. Terrains with `terrain` priority in `maps.json` blend with soft, ragged borders (grass over dirt, land over water), like Gen 3 style terrain. City floors keep crisp edges.
- **Ground performance:** each 8x8-cell chunk is painted once into one picture when it comes within the screen plus 2 tiles, and dropped when it leaves (bake costs about 2 ms). Moving no longer repaints anything. Obstacles are also built a few per frame while you walk.
- **Forest** is much denser (a tree per 4x4 area, never touching), trunks are round.
- **Marines replace the soldiers.** Male and female marines (armoured helmet with visor, shoulder plates, back pack; the female marine has a smaller frame, a ponytail and the same hitbox) drawn at 64x64 top-down and a 128x128 portrait that faces left. The sprites are drawn by `tools/make_marines.py` (needs Pillow) with colour masks, so the uniform can be any colour at runtime. Pick male/female and a uniform colour (8 to start) in the main menu; colours live in `data/marines.json` (add your own). Female starts Navy, male Forest. Custom pictures still work (any size, scaled to `player.sprite_size`), and you can upload your own portrait.
- **Portrait** beside the health bar is now a head-and-shoulders picture facing left, not the body.
- **Trees:** each tree has 1-4 trunk tiles; only the trunk (12 px, or 26 px for thick trunks) blocks you and your shots; each trunk tile carries a faded canopy about four tiles big drawn over the player and zombies (hides nothing). Trees are placed one per region so they never touch, with natural gaps. Thick trees have more health.
- **City Ruins restyle:** modern look: white, grey, dark grey and sometimes black walls with a shadow; asphalt roads with dashed lane lines; light grey pavement with tile joints; ruined-floor tiles inside buildings (checker with scorch marks).
- The menu scrolls on small screens.
- **Laser, no cone:** the shotgun cone is gone. Each Laser sight level adds 5% headshot chance (max 25% at level 5); with the Sniper's +25% that is 50%. The laser also stops at obstacles.
- **Layout:** health bar sits under the player's face at mid-right (each soldier has a `_face.png`; Custom soldier can upload its own face in the menu); Day/Night count top centre; Pause top right; Night/Upgrades buttons under the count.
- **Spawn rush:** zombies that spawn far away run 5x speed for their first 2 s (`zombie.rush_seconds`, `rush_mult` in config.json).
- **Crowd render cap:** at most 10 zombies are drawn per tile (`horde.max_per_tile`); the rest still fight.
- **Seeded infinite maps** (`data/maps.json`, `scripts/world.gd`): pick Wilds, City Ruins, Forest or Caves and a seed in the main menu (empty seed = new world each run; words work as seeds). Same seed = same world in every direction. Obstacles (tree, rock, scrap, ruined wall) stop shots and zombies; zombies can break them and they never come back (not at dawn, not after leaving and returning); the sell tool on one pays its demolish cost instead of selling. City Ruins: streets with pavements and ruined buildings. Forest: dense tree clumps with dirt paths. Caves: lots of rock, tunnels, water that slows you (and zombies) 50%, vision halved. A start area around the origin is always clear. Obstacles load in a ring around the player (about 1250 px). All numbers and floor colours are in `maps.json` and moddable.
- Not built yet: core block and teleport, top-down gun sprites, better sprite art, sounds, flashlight brightness, zombies using armor.
- **Sandbox day is safe:** the Spawn buttons do nothing by day, and when day comes every zombie, slime pool and explosion is removed.
- **Toxic debuff:** touching a toxic pool poisons you for 5 s: the same tick damage and slow as standing in it (2 ticks a second). Touching it again refreshes it; it does not stack.
- **Controls:** the move wheel has four arrows; the aim wheel shows your current gun as a white silhouette; Reload is a round button with a bullet icon above the aim wheel.
- **After a horde night** the next night starts from half of the horde's size (night 10: 115, night 11: 58, night 12: 60), without the money, reward or rain bonuses, then grows by the usual +2 per night.
- **Gun poses have names.** `data/poses.json` defines poses (`handgun`, `shouldered`): where the gun sits on the soldier and where each hand holds it. A gun picks one with `"pose"` in its `weapons.json` entry (Pistol handgun; Rapid, Scatter, Sniper shouldered). Mod makers can add poses in a mod's `poses.json` (also editable in Mod mode) and point any gun at them.
- **Zombies spawn out of sight:** never closer to you than `horde.min_player_distance` (820 px, `config.json`), even when you run far from the base; far records stop at 900 px before becoming zombies.
- **Vision lobe:** at night you see the full vision where the gun points and 25% of it elsewhere (`vision_lobe` in `progression.json`). The fog shows it, and **zombies outside the lobe are not drawn at all**; they appear as they enter it.
- **Reload is hard-set per level:** every gun reaches exactly 1.0 s at level 5 and 0.2 s at level 10. Price depends on the gun: the farther its base reload is from 1.0 s, the more each level costs (`reload` in `data/progression.json`, mode `target`, `per_unit`). Sniper (2.4 s) now pays more than Pistol (1.3 s).
- **Level tables:** an upgrade can list `steps` (what each level gives) and `costs` (what each level costs). Stats can list `values` and `costs`. Vision is now a 32-level table (+0.5 tile early, +0.2 late; 1 point early, 5 late), so it is cheap to start and hard to finish.
- **Horde cap 150 on screen.** The rest are "records" (stats + position) that walk toward you as data and become zombies when within ~760 px and a slot is free. Off-screen zombies are no longer redrawn. Mod tools show fps, physics ms and zombies + far records.
- **Zombie variants from night 10** (`variants` in `data/scaling.json`: chance, weights, multipliers): Tank (4x health), Sprinter (2x speed), Horde leader (1.2x damage, attack and move speed, and +20% health once, to zombies within the leader's vision; strongest aura wins, no stacking), Demolisher (2x damage to blocks), Exploder (dies in an explosion: 2x its damage to zombies and you, 4x to blocks, knockback; a headshot defuses it), Toxic (slime pool for 5 s: 25% of its damage per second and half its slow-on-hit while you stand in it). Mod tools can spawn each kind.
- **Sniper** +25% headshot chance (on top of yours). **Scatter**: range 420 (pistol's), knockback 45, penetration 3.
- **Block cracks:** a damaged block grows cracks from its edges; they meet in the middle as it breaks.
- **Mod editor for phones:** big cards with - / + buttons, modified values are orange and show their default, per-field Reset.
- Not built yet: map generation, core, vision lobe, flashlight, top-down gun art and poses, sounds, zombies breaking natural blocks.

## Build 7, slice B (caves, sound, sprites)
Done: cave night look, no cave rain/vision penalty, more rocks, stalagmites, permanent holes, rush ends before view, splat toxic pools, upgrade values with MAX, obstacle and block sprites, full sound set (see README).

## Ideas: making Sniper and Scatter compete with Rapid
Rapid wins today because it is good at everything. Give the others jobs it cannot do:
- Sniper: pierce through a whole line (not 3 bodies), damage bonus per zombie already pierced, big knockback on the first hit, and a long-range headshot bonus. Slow fire is fine if one shot can delete a lane. Rapid's bullets could lose damage with range.
- Scatter: damage that scales up when close (point blank is a big multiplier), strong knockback that pushes crowds off blocks, and pellets that stagger zombies (brief stun) so it is the panic button. Rapid's spread could widen while held, so it is weak up close and far.
- Rapid: keep it as the generalist but make ammo/reload its tax (small magazine relative to fire rate, reload cost climbs fastest), and cap its headshot chance below the others.
- Armoured zombies (planned armour stat): flat damage reduction makes many weak bullets bad, so Sniper and Scatter shine against armoured variants while Rapid shreds swarms.
- Upgrades that change feel, not just numbers (Sniper: piercing level; Scatter: pellet count; Rapid: heat that slows fire).

## Build 8, slice A (done)
Line-of-sight vision, wall/barricade/gate families, single hotbar with swap and palette, pickaxe demolish, 10-gun inventory with hold-to-upgrade, stats via the portrait.

## Build 8, slice B (done)
Flow-field pathing with break-vs-walk-around costs, natural_damage_mult, lighter water slow for zombies, cave spawning by walking distance, block hit/break sounds.

## Next (agreed order)
1. Core block: first version built (placeable/carried, 3 s respawn, teleport, zombie targeting); flashlight glow built; still to do: core sprite and hp bar.
2. Armour built (flat + floor 1, diminishing every 10, penetration upgrade, player stat); firing ladders for sniper/scatter built; still to do: remaining sniper/scatter number tweaks (distance bonus, close-range scatter) after testing; 64px gun sprites; zombie art.
3. Sync the Claude Doc.


## Economy: open (Dec 12)
- **Problem seen in play:** horde nights (every 10th) paid roughly 4x a normal night (nightly reward x3, kill money x2, on 5x the zombies), so they funded nearly all upgrades long before night 30.
- **Done:** horde-night nightly reward x3 -> x1.5, kill money x2 -> x1.25 (about 2.3x a normal night). Tunable in `data/scaling.json` under `boss`.
- **To decide:** a second resource so walls and upgrades do not all come out of one pile of money. Options to discuss: (a) scrap/materials dropped by zombies or got from breaking natural blocks, spent on blocks; money stays for guns and upgrades; (b) one resource per family (wood, stone, metal) gathered from trees, rocks and scrap; (c) keep one currency but add a per-night spending cap or rising prices. Total income should also be checked against total upgrade cost by night 30.
- **Late variant:** juggernaut (night 20+): tank health, armour 6, siege wall damage, no headshots / knockback / explosion damage, leader aura.

## Dec 13: core, hardcore, ads
2x2 passable core with hp tile and tap-to-teleport; hardcore mode; fog fix; ads module (rewarded video, ids in data/ads.json); main.gd split (icons.gd, progression.gd). Player POV: no tutorial, teach by play; the sniper is intentionally clunky at first. Second resource for walls/upgrades is still undecided.

## Dec 13: scrap built
See README "Build 8 slice N". Open: scrap numbers need playtest tuning; hardcore repair button next, then accuracy rework, HUD and minimap.

## Dec 13: sprite, repair, accuracy, minimap built
See README "Build 8 slice O". Still open: SAS 4 style HUD restyle (thumb zones, slim bars), player skills / meta progression, marine and gun art.

## Dec 13: decisions for the next stage
Skills: passive perks plus one or two active slots, picked in a build screen before a run. Unlocked and levelled with a meta currency earned per run. Runs stay endless (score = night reached). Auto-save at dawn so a closed app resumes at the start of the current day.

## Future: content-aware spawning
The spawner reads what the player has built and tuned, and shifts variant weights gradually (subtle early, obvious later):
- Lots of walls/blocks built -> raise weights of wall breakers (exploder, demolisher/siege).
- Fire rate / reload focus -> raise armored weight. Damage focus -> raise tank weight.
- Player struggling (low core hp, near-deaths, retries) -> lower all variant weights and raise plain zombies; recover the weights as they stabilise.
- Needs: a build profile (block count, fire-rate vs damage upgrade share), a struggle score, a weight blend per night, all tunable in scaling.json.

## Beta feedback round 2 (Dec 19, NOT built yet, noted only)

### Bugs
- Aim and move sticks conflict on some devices: moving drags the aim or resets it (multi-touch ownership per finger; check touch_controls index handling).

### Lighting / vision
- Fix shadows.
- Reduce the vision penalty during special nights.
- Small blocks must not cast shadows.
- Less eye-straining shadow method: not full blindness but dimmer areas that still hide zombies.

### Zombies
- Siege: bigger reward for breaking blocks (they still path away); siege targets the core before the player.
- Raise zombie base block damage.
- Zombie attack gets an area effect in front: 2 tiles long, 1 tile wide at the centre plus 0.5 tile each side, so blocks get destroyed too.
- New type: toxic gas. Standing in the cloud deals % max-hp damage over time, reduced by armour. Less hp than a tank.
- Nerf headshots so explosive zombies still get to explode (a headshot should not always stop them first).
- Blocks take more damage from explosions. Toxic pools corrode blocks and damage them over time at 1/10 of the usual damage.

### Economy / progression
- Roaming incentive for now: money piles in some areas that give currency.
- Reduce the core's health scaling.
- Gun penetration capped at a maximum of 3 per upgrade.

### Systems
- Smart horde engine: actively adjusts zombie weights to what the run needs (see "content-aware spawning": build profile + struggle score).

### Earlier ideas still open
- Almanac of encountered zombie types, stat-point prompt (pulse on portrait), cheap weak money-only block (open question: sight-blocking or see-through, hotbar default or palette only).
- Skills / meta currency / auto-save at dawn (decided, not built).

## Built Dec 19 (build 9)
Timed day (60 s from day 2), money piles, tutorial hints with menu switch, zombie almanac, portrait glow, Junk Fence block. Open: auto-save at dawn, skills + meta currency, smart horde engine, zombie/area/siege/toxic changes from feedback round 2.

## Built Dec 20 (build 10)
Penetration/headshot rework, accuracy text, pathing cost cap, loot crates (no respawn, scrap crate), free natural demolish, area attack, gas zombie, corrosion, siege goes for core, smart horde engine. See README "Build 10".

## Next guns (planned, not built)
- **Explosive gun**: AoE damage; penetration cap 10 and the explosion eats penetration; the bullet explodes on the first thing it hits; slow fire rate like the sniper; range like rapid. No projectile-count upgrade. Player explosions pass `hurt_zombies = true` to `Blast.explode` (zombie blasts no longer hurt or shove zombies).
- **Chain-lightning gun (name needed)**: the bullet hits 1 zombie, then electric damage jumps to nearby zombies, at most its own penetration stat (like rapid, max 4); fire rate like scatter; auto-targeting means the penetration is always used. No projectile-count upgrade.

## Built Dec 20 (build 12)
Tesla and Explosive guns (see "Next guns" above, now built), medkit crates and the medkit button.

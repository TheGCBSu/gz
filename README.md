# GZ (prototype, build 7)

The full design lives in `docs/feature_plan.md`.

Top-down survival shooter for mobile. Build walls by day, hold them against zombies at night.
Built for Godot 4.x, GDScript, Compatibility renderer. Tested on Godot 4.7.2.

## What is new in build 7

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

## What was new in build 6

- **Fog and vision:** at night you see 5 tiles; zombies farther out are hidden. Vision points extend it. Day is fully visible.
- **Horde night every 10th night:** 5x zombies, double kill money, 3x reward, 5 stat points, rain, half vision. At most 150 zombies exist at once, the rest wait as hidden data (`data/scaling.json`, `boss` and `horde.max_alive`).
- **Penetration in zombie bodies** (Pistol 1.5, Rapid 1, Scatter 2, Sniper 10) with a 5-level Penetration upgrade; **knockback** gun stat and upgrade; **headshot chance** stat (25 levels, 5 points each, instant kill, no penetration used).
- Zombies slow the player 10% on hit (non-stacking), hits flash red and shove, reload cannot go under 0.2 s.
- One laser for every gun, plus a cone for the Scatter. Soldier sprites (male, female, custom) chosen in the menu. Upgrade screen picks a gun first.

## What was new in build 5

- **Main menu:** Play, Mod mode, Quit. The pause button (II, top centre) has Resume and Quit to menu.
- **Upgrades (day):** the Upgrades button opens Stats (spend the 3 points each night on Health, Vision, Trigger speed) and Guns (buy another pistol, evolve a pistol into Rapid / Scatter / Sniper, and upgrade each gun: damage, firing speed, distance, projectile speed, projectile count, reload speed, magazine size, accuracy, laser sight). All numbers and prices are in `data/progression.json`.
- **Mod mode:** a sandbox with free money, spawn zombies, god mode, all guns, hitbox toggles and a stat editor. Edits are saved as a mod in `user://mods/editor/` that merges over the original JSON field by field (a mod that sets only the sniper's damage keeps every other sniper stat; new ids are added). Gun pictures can be replaced from the Sprites tab. The editor's file picker is untested on phones; the "type a file path" box works everywhere.
- Mods: every folder in `user://mods/<name>/` can hold `weapons.json`, `blocks.json`, `config.json`, `scaling.json`, `progression.json` and a `sprites/` folder; the editor mod is applied last.

## Open it

1. Unzip anywhere.
2. Godot Project Manager -> Import -> pick `project.godot` -> Import & Edit.
3. Press F5. (The first open imports the gun sprites, which takes a few seconds.)

## Controls

| | Touch | Desktop test |
|---|---|---|
| Move | left stick | WASD / arrows |
| Aim + fire (night) | right stick | hold the mouse on the right stick |
| Reload (night) | Reload button | R |
| Switch weapon (night) | hotbar slot | 1-5 |
| Select block (day) | tap it in the hotbar, tap again to deselect | click |
| Place block (day) | tap the world, or drag to paint | click / drag |
| Sell block (day, 70% back) | select "Sell", tap a block | click |
| Skip to night | "Skip to Night" button | click |

Mouse clicks are turned into touches by a project setting, so one mouse can drive either
stick while WASD moves.

Debug keys (turn off with `"debug_keys": false` in `data/config.json`):
`K` kills the whole horde, `Y` pretends 3 more stat points were spent (zombies get stronger
and pay more).

## How a run goes

- **Day:** build with money, walk around. Skip to night whenever you like.
- **Night:** a horde of 5 + 2 per extra night (tune in `data/scaling.json`) spawns on a ring around your base over 10 seconds.
  Zombies break walls that are in their way. The night ends when every zombie is dead.
- **Dawn:** the night pays 10 + (day x 10). Destroyed blocks come back, hp resets, and if a block
  came back on top of you, you are moved to the nearest free cell.
- **Death:** a panel offers "Retry night (watch ad)" or "New run". Retry takes you back to the
  day before that night with the base and money as they were when the night began. The ad is a
  stub: `_on_retry_pressed()` in `main.gd` is where an ad SDK plugs in.

## Zombies in one paragraph

Each zombie only sees `vision` cells around itself (5 to start). Inside that window it finds the
cheapest way to get closer to you, where walking into a block costs the time it would take to break
it. So it takes a gap it can see when that is cheaper, breaks the weakest wall in front of it when
it cannot, and walks right past a gap that is beyond its vision. It then sticks to that route
until it finishes it, gets stuck, or you move far away. All of this is in `scripts/pathing.gd`
and `scripts/zombie.gd`.

## Numbers live in JSON

| File | What is in it |
|---|---|
| `data/config.json` | start money, sell refund, reward formula, spawn timing, zombie base stats, debug keys |
| `data/scaling.json` | difficulty: horde size curve, zombie point value and ratio, free zombie points per night |
| `data/blocks.json` | block types: name, cost, hp, colour, `"passable": true` for gates |
| `data/progression.json` | stat points per night, point value, trigger speed base, gun prices, every upgrade (step, max level, cost) |
| `data/weapons.json` | gun types: stats, `pierce_tiles`, and the sprite file name (pictures go in `sprites/`) |

Add a gun or block by adding an entry, no code needed. Modding: a file with the same name in
`user://data/` replaces the one in `res://data/` (Godot's Project > Open User Data Folder).

Gates (passable blocks): the player walks through, zombies must break them, bullets pass them.
Gun sprites should face right. The sniper's `pierce_tiles: 5` makes its bullet keep flying 5 tiles after the first zombie hit.
The night shows a faded aim guide (cone for loose guns). `bullet_radius` sets each bullet's hitbox and `laser_level` the guide length (20% of range per level). Bullets fly over walls.

## Files

| File | Job |
|---|---|
| `scripts/main.gd` | Builds the world and UI in code, runs day / night / death, money, building |
| `scripts/player.gd` | Movement, aiming, shooting, magazine and reload, gun sprite |
| `scripts/bullet.gd` | One projectile |
| `scripts/grid.gd` | Block storage, hp, collision, snapshot / restore, passable blocks |
| `scripts/horde.gd` | Spawns a night's zombies, separation steering, "cleared" signal |
| `scripts/zombie.gd` | One zombie: route following, attacking blocks and the player |
| `scripts/pathing.gd` | The short-sighted route planner |
| `scripts/zombie_stats.gd` | Rolls a zombie's stats from base values and points |
| `scripts/config.gd` | Loads the JSON files, merges mods, loads sprites |
| `scripts/upgrades.gd` | Per-gun upgrade maths |
| `scripts/shop_panel.gd` | The Upgrades screen |
| `scripts/menu.gd` | Main menu |
| `scripts/mod_tools.gd`, `mod_editor.gd`, `debug_overlay.gd` | Mod mode: tools panel, stat/sprite editor, hitbox display |
| `scripts/touch_controls.gd` | Twin sticks and routing of every other touch |
| `scripts/hotbar.gd` | Weapon bar (night) / block bar with search (day) |
| `scripts/weapon_data.gd` | Gun stats as a Resource |

## Not built yet

Stat points screen (health, vision, trigger speed), weapon upgrades and gun types for sale,
buying guns, roguelike bonuses (every 5 nights), fog of war, ads. `zombie_points` in `main.gd`
is what the stat screen will feed; for now only the `Y` debug key changes it.

### Build 7, slice B
- Caves: always dark (night tint in the day), no rain and no extra vision penalty on horde nights, many more rocks, stalagmites, and natural holes (pits). Holes block walking, cannot be damaged, built on, sold or demolished; shots fly over them. Tune in data/maps.json (`loose_rock_chance`, `stalagmite_share`, `pit_threshold`).
- Spawn burst ends one tile before a zombie would come into view.
- Toxic pools are ragged splats with droplets (the hit area follows the shape).
- Upgrade menu shows the real current value; maxed upgrades show `value ★ MAX`.
- New sprites (tools/make_blocks.py): rocks, stalagmites, holes, scrap, ruined walls, and wood/stone/metal blocks and gates. Replace any `sprites/nat_*` or `sprites/block_*` PNG.
- Sound (tools/make_sounds.py makes placeholders in sounds/*.wav; replace freely, mods can ship their own in `<mod>/sounds/`): one sample per gun with random pitch (sniper heaviest, pistol lightest; `sound` / `sound_db` in weapons.json), zombie attack/hurt/headshot with cooldowns, shuffles, a crowd loop at 5+ zombies in view, directional far groans (only ~35% of zombies are vocal, one per direction every 1.5-2 s), footsteps, player hurt, ambient loop per map kind. Pause menu has a Sound on/off button.

### Build 7, slice C
- Menu: one **Player Sprite** button opens a customization screen: base (male / female / my own), uniform colour, portrait (marine / my own), upload body or portrait, or **draw** a 32x32 sprite with touch or mouse (pencil, eraser, fill, undo, "start from the marine"). Drawn and uploaded pictures are saved in your mod (`player_custom.png`, `player_custom_portrait.png`).
- Fixed: portraits and marine pictures failing to load when the editor had not imported the PNGs yet.
- Ambient loops are now 16 s, seamless (whole cycles, equal-power crossfade, no hard-gated crickets) and fade in.

### Build 8, slice A (vision, blocks, hotbar)
- **Line-of-sight vision (night):** rocks, stalagmites, tree trunks, ruin walls and your own walls cut your sight like a flashlight; zombies behind them are hidden. Caves vision is back up to 85% (the rocks do the limiting now). The spawn burst keeps going around corners and ends only when you actually see the zombie.
- **Three block families per material** (data/blocks.json): **Wall** (half the old price; blocks sight and your shots), **Barricade** (the old block: see and shoot through, zombies still blocked), **Gate** (you walk through). Sprites: `sprites/block_<material>_wall.png`, `block_<material>.png` (barricade), `block_<material>_gate.png`.
- **One hotbar:** `[pickaxe] [4 slots] [...] [Swap]`. Swap flips the slots between blocks and guns (it shows the other mode's icon); at night it is guns only, but `...` still works so you can change guns mid-fight. `...` opens the palette: all nine blocks (pick the slot to fill first), or your gun inventory (max 10, buy another pistol there). Hold a gun slot by day to open its upgrades. Block slots are remembered between runs.
- **Demolish (pickaxe) replaces Sell:** your blocks refund 70% ("+$7" floats up); rocks and ruins cost money ("-$25" floats up), no confirmation; dragging only demolishes your own blocks, never rocks; holes cannot be cleared.
- **Player stats on the portrait:** a gold "+3" badge shows unspent points; tap the portrait for the stats. The floating Upgrades button is gone.

### Build 8, slice B (pathing, cave spawns, block sounds)
- **Flow-field pathing** (scripts/flowfield.gd): one shared route map around the player, rebuilt a little each frame (about 0.7 ms) whenever you change cell or a block changes. Every zombie steps to its cheapest neighbour, so it **walks around a maze when that is quicker and chews through when that is quicker** (cost = walking steps, or break time converted to steps by that zombie's damage and speed). Holes are never entered. If a zombie is outside the map it falls back to its old short-sighted planning.
- **Natural blocks break faster:** zombies deal `zombie.natural_damage_mult` (2.5) damage to rocks, trees and ruins, and the route costs use it too, so they tunnel through caves. Water slows zombies by only `zombie.water_slow_share` (half) of what it slows you. Both in data/scaling.json.
- **Cave spawning by walking distance:** zombies appear on an open cell you cannot see, 16-70 steps of walking away (nearest first), so they arrive soon and always from a real route.
- **Spawn burst everywhere:** every spawn starts with the burst; it ends the moment the zombie could be seen.
- **Block sounds:** hit and break sounds for wood, stone and metal (trees count as wood, scrap as metal), heard from the block's direction even in the dark, with per-direction cooldowns.
- The "Skip to Night" button is a moon icon with its label, centred (a sun when it says "Back to day").

### Build 8, slice C (zombie routing fix, separate menus)
- **Fixed: zombies turning away and chewing a rock while you stood in the open.** Cause: a zombie could follow a route map built for where you used to be (after you ran or jumped), then stay locked into chewing. Now a map that is more than 6 cells off your position is not used, the route map rebuilds up to every 0.15 s, and a zombie chewing a block re-checks twice a second and drops it if a better way exists.
- **Two separate menus.** Tap the portrait: **Your stats** (health, vision, trigger, headshot as coloured cards with level bars and a +1 button). Hold a gun on the hotbar: **that gun's upgrades only** (current value, level bar, price; evolve buttons on the pistol). No tabs and no link between them; buying guns lives in the hotbar's `...`.

### Build 8 slice D — zombie pathing fix
- Bug: the route lookup picked the next step by the neighbour's cost-to-go and ignored the cost of stepping INTO that neighbour, so a tree/block next to a zombie looked free and it chewed it even when an open route was cheaper (30% of zombies 14 tiles out chewed for 6 s in the forest test). Now `FlowField.path` adds the enter cost of each neighbour; same test: 0 zombies chew.
- New `zombie.break_cost_mult` (2.0): zombies feel chewing as this many times longer than it is (impatience), so they prefer open gaps unless the detour is clearly longer. Applied to the route map and the fallback planner.
- Zombie has a `fallback_plans` debug counter.

### Build 8 slice E — no spawning inside rock
- Sandbox "spawn N" tried random spots 260–420 px from the player without checking for blocks; in caves some landed in rock. It now picks open cells with a walkable route (20 tries).
- `Horde.spawn_stats` always passes the position through `free_spot()` (nearest open cell), and the last-resort branch of the natural spawn picker does too, so nothing can appear inside a block.

### Build 8 slice F — the core (first version)
- New block `core` (data/blocks.json: hp 400, not solid for sight/shots, family "core" so it is not in the palette). One per map; placed beside the start at game start.
- **Button** (left, middle): "To core" teleports you to it (free by day, 20 s cooldown at night, `core.teleport_cooldown`); when the core is not placed it reads "Place core" and drops it in front of you. **Pickaxe on the core** picks it up (carried), no refund.
- **Death at night**: core placed -> you respawn on it after 3 s (`core.respawn_seconds`) with full health and 2 s protection. Core not placed -> run over, as before. **Core destroyed** -> run over ("The core fell on night N").
- **Zombie targeting**: player first. A zombie heads for the core when the core is nearer to it than you are AND you are more than 640 px away (`zombie.core_player_far`), or you are down. Second route map (`horde.core_field`) centred on the core, updated only while a core is placed. Goal is re-picked on each replan.
- Retry/dawn restore puts the core back where it stood at nightfall (`Grid.restore`).
- Player: `revive(pos)`, `_prot`. Grid: `core_cell()`, `_draw_core()` (vector crystal until `block_core.png` exists).
- Tests (tests/ in /tmp/gzwork): tcore.gd covers placement, pickup, respawn, teleport cooldown, zombie goal, game over. Older tests that fired along +x now remove the core first.
- Not yet: flashlight brightness in the vision lobe; core sprite; core hp bar; core upgrade/repair.

### Build 8 slice G — core controls
- Teleport is now a portal icon (mid-left, no text; cooldown number on top at night). It shows only while the core is placed.
- "Place core" is a separate button above the hotbar; it shows only while you carry the core.
- Core smashed by zombies at night = game over. Picking it up with the pickaxe (day) means you carry it; dying at night while carrying it ends the run. At dawn the core stays wherever it is (or in your hands); retry restores the night-start position.

### Build 8 slice H — flashlight glow
- Night fog now has a warm additive light pass (second shader in fog.gd, same lobe/ray uniforms): bright near you, strongest inside the cone, fading with distance, cut off by walls. `flashlight.brightness` in data/scaling.json (0.28; 0 turns it off).

### Build 8 slice I — sniper fan
- New weapon field `fan_degrees` (weapons.json; sniper 5.0). With more than one projectile the first flies down the middle (only the gun's own tiny spread), the rest alternate right/left, evenly spaced out to `fan_degrees`. Guns without it (scatter, rapid) keep random spread. Test: /tmp/gzwork/tfan.gd (count 1..5).

### Build 8 slice J — armour
- `scripts/armor.gd`: flat armour with diminishing returns. Armour points 1-10 count fully, 11-20 half, 21-30 a quarter...; damage after armour is never below 1 (`Armor.reduce(damage, armor, ignore)`).
- **Zombies**: `stats.armor`. New variant `armored` (armor 6, health x1.3, steel colour, plate marks), tanks get 3, and from night 10 every zombie gains +1 armour per 8 nights (`zombie.armor_start_night`, `armor_every_nights`). Headshots ignore armour. Armour is paid once per zombie per trigger pull (`shot_id`), so scatter pellets after the first hit in full.
- **Gun upgrade** "Armor penetration" (`armor_pen`, 10 levels, +3% each = ignore up to 30% of armour; `armor_pierce` on WeaponData, shown as %).
- **Player stat** "Armor" (30 levels: costs 1/2/3 points per 10 levels, value = level) on the portrait stat screen; reduces zombie hits and explosions, not toxic puddles.
- Test: /tmp/gzwork/tarm.gd (15 checks).

### Build 8 slice K — firing ladders, prices, zombie scaling
- **Per-gun upgrade overrides** (`upgrade_overrides` in weapons.json, merged over data/progression.json by `Upgrades.defs_for(w)`). Sniper and Scatter get a 10-level Firing speed ladder: 5 cheap levels ($15, 20, 25, 35, 45) reach 2.0 shots/s (rapid's starting kill rate), 5 pricier levels ($100, 130, 170, 220, 290) reach 3.0 (rapid maxed). Rapid and Pistol keep 5 levels. `Upgrades.max_level` now takes the weapon.
- **Prices are multiples of 5**: gun upgrade costs round to the nearest 5 (`Upgrades.round5`); stone wall 10, wood gate 15, metal gate 85; refunds are 70% rounded down to a multiple of 5 (wood wall refunds 0). Armor penetration costs 25 ... 190.
- **Zombie scaling from guns**: every gun upgrade level bought adds 0.1 zombie point (`zombie.points_per_gun_upgrade`; `Main.total_zombie_points()`), on top of the 1 point per stat point you spend.
- Test: /tmp/gzwork/tup.gd.

### Build 8 slice L — juggernaut, horde-night rewards
- **Juggernaut** (new variant, from night 20; weight 1): tank health (x4), armour 6, siege wall damage x2, headshot-immune (bullets skip the headshot roll), knockback-immune, explosion-immune, and a leader-style aura (x1.2 stats on zombies within its sight). `start_night` is now a per-kind setting in scaling.json (kinds without it use the global start night). Steel look with double ring. Test: /tmp/gzwork/tjug.gd.
- **Economy note**: horde nights paid about 4x a normal night (reward x3 plus kill money x2 on 5x the zombies), which funded almost every upgrade by night ~15. Reduced `boss.reward_multiplier` 3 -> 1.5 and `boss.money_multiplier` 2 -> 1.25 (about 2.3x a normal night). Still open: a second resource so walls and upgrades cannot all be bought from one pile of money (see docs/feature_plan.md, "Economy: open").

## Build 8 slice M: core entity, hardcore, ads, refactor
- **Core** is now a 2x2 entity (scripts/core.gd, logic in scripts/core_system.gd), not a block. Bullets and the player pass through it; zombies still smash it, and when it falls the run is over. Pick it up with the pickaxe, put it back with the Place core button.
- **Core tile** under the portrait shows its health. Tap it to teleport to the core (night only, 20 s cooldown). The old teleport button is gone. Works in every mode.
- **Hardcore** (menu checkbox): blocks neither regenerate at dawn nor heal. Only the core heals.
- **Fog**: walls no longer draw a darker band than the fog of war.
- **Refactor**: main.gd lost its icon drawing (scripts/icons.gd) and the stat/reward/refund maths (scripts/progression.gd).
- **Ads**: scripts/ads.gd + data/ads.json. Put your AdMob app id and rewarded unit id in data/ads.json (Google test ids are there now). The "Retry night" button plays a rewarded video first. On desktop a 1.5 s fake ad runs; on a phone it needs an AdMob plugin singleton (see the header of ads.gd). The Google SDK itself is NOT bundled.
- Fixed: horde-night kill money multiplier (1.25) was truncated to 1 by an int; it is a float now.

## Build 8 slice N: scrap and block rebalance
- **Scrap** is a second material. Blocks and gun upgrades cost money and scrap. Start with 20 scrap (`start_scrap`).
- **Sources:** zombies drop a flat random 0 to 3 (`zombie_scrap_min/max`, no scaling); horde nights keep each scrap with 50% (`boss.scrap_multiplier`) so the big hordes do not flood it. Breaking a natural block still costs money but now gives scrap (`scrap` per type in maps.json: tree 5, rock 15, scrap pile 10, ruined wall 25, stalagmite 10; demolish prices now tree 10, rock 25, scrap pile 10, ruin 40, stalagmite 20).
- **Upgrades:** scrap price is 20% of the money price, rounded down to a multiple of 5 (`upgrade_scrap_share`).
- **Refunds:** pulling down your own block gives 70% of the money (multiple of 5) and 70% of the scrap (whole numbers).
- **Blocks** (money / scrap / hp): wood wall 5/0/60, stone wall 10/5/200, metal wall 35/20/700; wood barricade 10/0/60, stone 25/10/200, metal 70/35/700; wood gate 15/0/60, stone gate 35/15/200, metal gate 100/50/700. Wood is the cheap redirect (no scrap, low hp), stone is the best hp per money, metal packs the most hp into a cell.
- Hotbar shows `$10 +5s` (money plus scrap). Sandbox starts with 500 scrap and a Scrap +100 button.

## Build 8 slice O: sprite, hardcore repair, accuracy, minimap
- **Zombie sprite:** sprites/zombie.png (64x64, faces right, near-white skin; the game multiplies it by the zombie's stat/variant colour). Drawn by tools/make_zombie.py; replace the file (or ship one in a mod) to change the look. No file = the old code-drawn zombie. World size is `zombie.sprite_scale` (3.6) x radius. Guns still draw at their file's native pixel size, so gun art keeps its current dimensions (pistol 22x12, rapid 44x14, scatter 42x16, sniper 64x12), not 64x64.
- **Hardcore repair:** a Repair tool next to the pickaxe, shown only in hardcore. Tap a damaged block: cost is half its build price scaled by the missing hp, rounded up to a multiple of 5 (minimum $5), money only (`repair_cost_share`).
- **Accuracy rework:** `spread_degrees` is gone. Each gun has `veer_chance` (the accuracy upgrade lowers it, never to zero) and a fixed `veer_degrees`. A bullet that veers turns steadily, so it is off its line by that angle only at the end of its range: near the muzzle it is on target. Multi-shot guns keep their even fan; scatter is now a 12 degree fan. Sniper bullet radius 10 -> 5, veer 15% / 2.5 degrees. Pistol 50% / 5, rapid 60% / 12, scatter 30% / 6.
- **Minimap:** round, top-left, fills in from what your vision has seen (same lobe as the fog), no zombies, not tappable. Shows terrain, walls, natural blocks, the core and you. Money and scrap moved below it.

## Build 8 slice P: variant sprites
- One 64x64 picture per special kind: sprites/zombie_<kind>.png (tank, sprinter, leader, demolisher, exploder, toxic, armored, juggernaut), drawn by tools/make_variants.py, facing right. They are painted in their own colours (not tinted). A missing file falls back to the base zombie picture tinted by the variant colour.
- Looks: tank = hulking brute, sprinter = hoodie runner, leader = hooded purple with a crown, demolisher = muscular and orange, exploder = bloated boomer with pustules, toxic = thin and sick with glowing sacs, armored = riot police holding a shield, juggernaut = full steel plate.
- Armored radius_add 1 -> 4 so the shield-carrier has a bigger hitbox. Only moving effects are drawn on top of the pictures (auras, speed lines, exploder glow, toxic cloud).

## Build 8 slice Q: HUD restyle
- Money and scrap are icon chips (coin, cog) under the minimap; the night info (zombies left, ammo, hardcore, zombie points) sits in a translucent pill below them and hides when empty. Pause and the day/night button are round dark buttons. Shared look in scripts/hud_style.gd; icons in scripts/icons.gd.

## Build 8 slice R: juggernaut, re-routing, dawn, guns, layout, prices
- **Juggernaut:** base speed x1.25 (`speed_mult`), and at or under 50% health an adrenaline burst x1.7 (`adrenaline_below`, `adrenaline_speed`, per kind in scaling.json) with a throbbing red glow.
- **Re-routing:** a zombie plans again as soon as its goal changes cell (at most 5 times a second), and when it has a clear straight line to the player within 520 px it walks straight at the player's current position instead of the old route.
- **Hotbar:** remembers which bar (blocks or guns) you last used in the day and opens on it the next morning.
- **Dawn:** the tint takes 5 s to brighten (night fall is still 1 s), the fog opens up over about 4 s instead of snapping off, and `Audio.dawn()` plays `sounds/dawn.wav` (placeholder rooster). Replace it with `dawn.wav`, `dawn.ogg` or `dawn.mp3` in sounds/ (or in a mod's sounds/). All sounds now accept wav, ogg and mp3.
- **Guns:** top-down pictures (tools/make_guns.py), same pixel sizes as before. Bullets and the aim line start at the gun's muzzle (`Player.muzzle_offset`), falling back to the body if a wall is in the way.
- **Layout editor:** Pause > Customize layout. Drag any HUD part (both wheels, reload, hotbar, portrait, core tile, place-core button, minimap, money, scrap, info pill, phase and pause buttons), tap one and use Bigger / Smaller, Reset all, Done. Saved in settings.cfg `[hud]` as a shift and a scale per part.
- **Prices:** blocks cost far more scrap and metal costs less money. Wall (money / scrap): wood 5/5, stone 10/15, metal 15/40. Barricade: wood 10/5, stone 25/25, metal 30/80. Gate: wood 15/10, stone 35/30, metal 45/100. hp unchanged (60 / 200 / 700).

## Build 8 slice S: effects, hardcore vision, hands
- **Death animation:** a dying zombie is shoved along, tips over, shrinks and fades while spraying blood (green for toxic), then leaves a stain that fades over 7 s (at most 60 stains). Headshots add a flash and more blood. Zombies the player cannot see skip it. scripts/fx.gd.
- **Explosion:** white flash, billowing fireball that cools to smoke, shockwave ring, flying sparks and a fading scorch.
- **Toxic splash:** the pool bursts out with a small overshoot, droplets arc through the air, bubbles swell and pop, and the pool keeps shivering. Damage follows the growing edge.
- **Hardcore vision:** zombies are solid bodies for the fog: a ray that reaches one stops just behind it, so a crowd hides whatever is behind it (`fog.zombie_source`, only set in hardcore).
- **Hands:** new poses `rifle`, `shotgun` and `sniper` in poses.json put the trigger hand on the grip area and the support hand on the fore-end; hands are drawn with a dark edge.
- **Skip to Night button:** the moon sits right next to the text with extra room on its left.
- **Sunrise:** the tint takes 9 s with a smooth ease in and out, the fog opens over about 8 s.
- Hands are drawn under the gun and sit on its two sides, so they peek out at the edges (poses.json side offsets).
- Arms now bend at the elbow and the support hand holds closer in, so nothing looks stretched.
- Rifle/shotgun/sniper poses hold the gun back against the shoulder (gun origin -8/-10), so the arms are short; hands stay under the gun.
- Knockback: a shove never carries further than `knockback_max_tiles` (2) tiles, and a shoved zombie is immune to further shoves for `knockback_immunity` (1.2 s), so it cannot be stalled forever. Scatter pellet knockback 45 -> 24.
- Camera zoom 1.5x (`camera_zoom` in data/config.json; 1.0 = old view). Fog radius and the "in view" checks account for the zoom.
- Fix: removed `pointing/emulate_mouse_from_touch=false` (added in the beta setup). With it off, touch no longer reached GUI controls, so the portrait, core tile and layout editor ignored taps on a phone.
- Taps: portrait, core tile, hotbar palette backdrop, layout editor and sprite editor now accept touch as well as mouse (scripts/tap.gd). Camera zoom is now 2.0.
- Layout editor: drag the middle of a part to move it, drag its edge (corner handles shown) to resize; Bigger/Smaller buttons removed; help card moved to mid-screen so it no longer covers the Skip to Night button or gets cut off.
- The run no longer starts with the core placed: you carry it and use 'Place core'. Layout editor help card moves to the spot that covers the fewest parts.
- Finger-drag scrolling for every menu list (shop, mod tools, mod editor, sprite editor, menu, block/gun palette): scripts/touch_scroll.gd. A drag never fires the button under the finger.
- Hotbar palette scrolls, has a fixed header and a Done button, and no longer closes after each pick: it moves on to the next slot so you can fill the whole bar.
- Map picker is now toggle buttons instead of a drop-down (popups are unreliable on phones). Orientation = sensor landscape (project value 4).
- Ads: with no AdMob plugin the game now shows a visible 'Sample ad' countdown screen (3 s, desktop_fake_seconds in data/ads.json) instead of silently waiting. Retry night: one ad retry per night (button hidden after use; a new run resets it).
- Ads: a plugin that cannot show an ad (unknown API, load failure, no answer in 12 s) now falls back to the sample ad screen, with a line on it saying why (also logs a warning). Tries poing-studios classes if present. data/ads.json: fallback_to_sample, real_timeout.
- Ads: the real cause of "the ad ran but the game thought it did not" was that the plugin's reward signal was never listened to. ads.gd now finds the plugin's load/show methods and reward/loaded/failed/closed signals by name, waits up to 12 s for the ad to start and 120 s for it to finish (max_ad_seconds), and falls back to the sample ad only if something really fails.
- Night fog: softer and bluer (scaling.json fog.strength 0.72, was 0.9 black); special (horde) nights keep 70% vision (boss.vision_multiplier 0.7). Scrap piles and stalagmites no longer block sight (natural block key `blocks_sight: false`), so they cast no fog shadow but still stop shots.
- Touch: mouse-as-finger emulation is now desktop only (set at runtime from OS feature "mobile"; project setting off). On a phone a mouse event could create a ghost finger 0 that fought the real stick fingers, which fits the "moving drags the aim" report. A press for an already-held finger index is ignored.
- Fog shadows: the fog shader compared world-pixel ray distances with zoomed screen pixels, so since the camera zoom change shadows started in front of blocks. Added a `zoom` uniform (both fog and flashlight shaders).
- Caves: the flashlight (fog) stays on in the day as well; there is no dawn opening underground.
- Ads: if the ad is shown and then closed (or the game regains focus after it) but no reward event ever arrived, the retry is granted anyway when data/ads.json reward_on_close is true (default for testing; set false for release), and a toast lists the events the ad sent (loaded / shown / reward / closed) so we can see which one the plugin is missing.

## Build 9 (Dec 19)
- Timed day: day 1 untimed, then 60 s (scaling.json day.seconds / day.untimed_days). The clock shows beside "Day N", turns red in the last 10 s and stops while the shop, block/gun palette, layout editor or pause menu is open. At zero the night starts; the core is NOT placed for you (zombies go for the player). Sandbox is untimed.
- Money piles (scripts/money_piles.gd, scaling.json "piles"): day only, one per 12x12-cell region at most, value grows with distance from the start (to the nearest 5), fade in within ~300 px, walk over to take, refill each day, all maps. Sound sounds/coin_pickup.wav.
- Tutorial hints (scripts/hints.gd): short one-time tips (place core, build, points, clock, piles, sticks). Menu switch "Tutorial hints" saved on the device, default on; switching it on again shows them all again. Session.tutorial_on/set_tutorial/hint_seen/mark_hint.
- Zombie almanac (scripts/almanac.gd, data/almanac.json): menu button and pause-menu button. Kinds show as ??? until seen; sightings and kill counts are saved on the device (Session.almanac*). Toast "New in the almanac" on a first sighting.
- Portrait glows while there are unspent points (day).
- New block: Junk Fence ($5, no scrap, 20 hp, see-through barricade, shows as "Junk" in the palette; `short` key in blocks.json sets the palette name). tools/make_junk.py.
- Sprites: sprinter drawn slightly larger; marine body gets chest rig pouches, strap and helmet camo bands (tools/make_variants.py, tools/make_marines.py).
- Money piles are drawn as a wooden crate with a gold coin on the lid (_draw_crate in money_piles.gd takes a crate colour and icon, so other loot kinds can reuse it).

### Build 10 (Dec 20)
- Penetration = zombies a bullet can hit: pistol 1, rapid 2, scatter 3 and sniper 4 (the last two cannot upgrade it, but still show it). Max 3 for upgradable guns.
- Headshots: double damage, ignore armour, no instakill and no longer defuse exploders. Only the middle pellet has the full chance, the others half.
- Upgrade menu shows accuracy (1 - stray chance), not the stray chance.
- Pathing: a block never costs a zombie more than 20 steps (`zombie.break_cost_cap`), so they chew through barricades instead of long detours.
- Loot crates: never respawn, stay visible but locked at night, new scrap crate. Demolishing natural blocks is free and gives no scrap.
- Zombies: block damage x1.6, swing hits a strip 2 tiles long in front (half damage to the other blocks), siege zombies go for the core first, core takes 0.6x from zombie hits, exploder block damage x8, new Gas zombie (cloud eats % max health, armour softens it), toxic pools and clouds corrode blocks at 1/10 of zombie damage.
- Smart horde (`smart_horde` in scaling.json): from night 10 spawn weights follow the build (many blocks, firing speed, damage) and drop to plain zombies after a night where health fell under 30%.
- Pistol is a fixed gun (`"fixed": true` in weapons.json): no upgrades, reload 0.5 s, its point is to evolve. Any gun can be marked fixed.
- With the core out, the horde spawns in a ring around the core (`horde.core_spawn_radius`), not around the player.

### Build 11 (Dec 20)
- Day 1 is timed too (`day.first_day_seconds` 120, then 60), so it can't be used to max everything.
- Core damage from zombies back to x1.0.
- Zombie explosions no longer hurt or shove zombies (`Blast.explode(..., hurt_zombies)`; player explosions will pass true).
- Rapid penetration tops out at 3 (one upgrade). Projectile count can no longer be upgraded (the stat is still shown). Rapid strays more (0.75), scatter strays more (0.55).

### Build 12 (Dec 20)
- **Tesla** gun (evolve $220): hits one zombie, then arcs to the nearest zombies within 130 px, up to its penetration (2, max 4) in zombies in all. Fire rate like scatter. `effect: "tesla"` in weapons.json.
- **Explosive** gun (evolve $240): the bullet explodes on the first thing it touches; the blast (70 px) hits the closest zombies up to its penetration (4, max 10): the explosion eats the penetration. Slow fire like the sniper. `effect: "explosive"`. No projectile-count upgrade on either. Both draw their pictures from sprites/explosive.png and sprites/tesla.png.
- **Medkits**: a red crate with a white cross (18% of crates). Carry up to 3 (button above reload, shows the count); 0.4 s cast with no shooting, heals 25% of max health; not used at full health. Medkit crates can be taken at night; with 3 carried they stay dimmed and locked. `medkit` in scaling.json.

### Build 13 (Dec 20)
- Knockback: only pistol (35), scatter (12, reduced) and the explosive gun (40, scales with its Knockback upgrade, still capped at 2 tiles) shove zombies. Rapid, sniper and Tesla have none and no knockback upgrade.
- Tesla: damage 9, penetration 4 (max 10), magazine 12, reload 1.8 s; its arcs ignore half of a zombie's armour; no headshots, no armour-pierce upgrade. Explosive damage 30.
- Shop: the evolve buttons show each gun's picture.
- Swap menu: the four bar slots are shown at the top (what is in them now). Tap a slot then tap an item, or hold an item for a moment and drag it onto a slot. Moving the finger before the hold still scrolls the list.

### Build 14 (Dec 20)
- **Auto-save at dawn** (`scripts/run_save.gd`, file `user://run_save.json`). Saved at the start of every day (and at the start of a new run): day, money, scrap, medkits, stat points and levels, every gun with its upgrades (and which are on the bar), placed blocks (with damage in hardcore), the core, cleared obstacles, taken crates, the map and seed. The menu shows **Continue (Day N)**; resuming starts that day over. **New run** asks for a second tap because it erases the save. Dying deletes the save (a successful ad retry saves again). Sandbox is never saved.
- Tesla: fire rate 3.0, magazine 20.

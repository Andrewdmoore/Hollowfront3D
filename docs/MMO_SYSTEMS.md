# MMO systems

Rested XP, death and resurrection, reputation, achievements and titles, the vault and mounts, plus their QoL. The code
is in `scripts/mmo/` (UI in `scripts/mmo/ui/`) and the data in `data/factions.json` and `data/achievements.json`.
Screenshots of every panel are in `assets/renders/mmo_systems/`.

## How it fits together

- **State.** Everything is saved per character in `QuestLog.mmo`, a dictionary with one section per system: `rested`,
  `death`, `rep`, `ach`, `titles`, `title`, `stats`, `mount`. It is part of the save, which is now **version 9**.
  The vault is the exception: it is shared, so it lives in its own file (see Bank).
- **Migration.** `Mmo.migrate` runs on any save older than version 9 and does four things:
  - starts a clean `mmo` section;
  - rebuilds reputation from the quests the character already turned in (`Reputation.retro`);
  - awards the achievements it already meets, quietly;
  - flags the character as a **Pioneer** (a Feat of Strength, with the title "the Pioneer").
- **Ticking.** `Mmo` is a node under `/root`. It runs the rested, ghost-run, mount and world-placement ticks **once a
  second**.
- **Achievement checks.** When progress changes (`QuestLog.changed`, a discovery, a zone completed), the achievement
  checks are marked dirty. They then run as a sweep of `PER_FRAME` (14) achievements per frame. A full check costs
  about 3 ms, which is too much for a single frame in the city.
- **Counters.** `Mmo.count(key)` keeps the counters that achievements read: `kills`, `kills:<type>`,
  `kills_cat:<category>`, `kills_elite`, `quests`, `deaths`, `corpse_runs`, `res_by_party`, `crafts`, `gathers`,
  `rentals`, `rested_xp`.
- **World placement.** `MmoWorld.populate` places the kiosks and med-stations from code, once per scene. The city's
  ones are placed once per city visit, under `MmoKiosks`. Kiosks have no lights; the lit screen is enough, which keeps
  the city's light budget unchanged.

## Rested XP (`rested.gd`)

- **Where you rest:**
  - Ashfall's Last Light: within 13 m of Hollis the bartender.
  - Tamsin's galley: within 9 m of her. This is the Recall Beacon's Ashfall bind spot.
  - **All of Outpost-42** while you're inside. The whole city is a sanctuary, which covers the Concierge and the
    residential rooms.
  - Never in the Underdeep.
- **How it builds:** logging out while resting banks **5% of a level per 8 real hours**, capped at **1.5 levels** of
  the current level's XP.
  - The time is counted on the next load (`stamp()` on save, `on_load()` on load).
  - Logging out anywhere else banks nothing.
- **Kills:** a kill draws as much again from the pool, so XP is doubled until the pool runs out.
  - The chat shows "(+N XP, M rested)".
  - Quest and other XP don't touch the pool.
- **UI:**
  - a blue section on the XP bar, running from the current XP to where the pool ends;
  - a **RESTED** tag over the bar (it reads RESTING while the pool is building);
  - a hover line, for example "Rested 420 XP (200% kill XP)";
  - a "Rested" line in the character sheet's Feats summary.

## Death and resurrection (`ghost_run.gd`, `death_panel.gd`, `ghost_screen.gd`, `corpse_marker.gd`, `med_station.gd`)

- **Dying.** You lie where you fell. There is no automatic respawn. The death panel offers **RELEASE SPIRIT**.
- **Releasing.**
  - Your spirit appears at the nearest med-station.
  - If the area has a respawn override (the city's graveyard spot, the Underdeep's entrance), that comes first.
  - The world turns grey: a desaturating screen shader.
  - A pillar of light stands over your body.
  - The panel tells you how far away the body is.
- **As a ghost:**
  - You run 1.5× faster.
  - You count as dead, so enemies ignore you and you can't fight.
  - You can only talk to the med-station's medic (`ghost_ok`); `Interaction` skips everything else.
- **Coming back:**
  - **Run back** to within 5 m of your body and press **RESURRECT**: you return at 50% health with no penalty.
  - **The medic:** you return where you stand, at full health. From level 6 you also get **Resurrection Sickness**
    for 60 + 8 × level seconds (capped at 300 s): −25% max health, Might, Reflex and Synapse. Below level 6 the medic
    is free.
  - **A companion** (`/party`) who is alive and out of combat offers to resurrect you after 3 s. **ACCEPT** brings you
    back where you fell at 60% health. Players will use the same hook later.
- **Med-stations.** There are ten in the Ashen Reaches (`GhostRun.GRAVEYARDS`): Ashfall Gate, Worker Camp, Supply Camp,
  Breaker's Yard, Dry Reservoir, Sensor Array, Foundry, the Underdeep Entrance, Waystation Four and the Quarantine
  Clinic. Outpost-42 has an indoor one by its graveyard spawn.
- **Saves.** A save made mid-run brings you back as a ghost at the med-station. The old `player.respawn()` path
  (used by tools) clears the ghost state.

## Reputation (`reputation.gd`, `data/factions.json`)

- **Ranks** (standing needed): Hated −3000, Hostile −2000, Unfriendly −1000, Neutral 0, Friendly 1000, Honored 3000,
  Revered 6000, Exalted 10000. The maximum is 12000.
- **Factions:**

| Faction | Quartermaster | Raised by |
|---|---|---|
| Ashfall Settlers | Tech-Adept Mira Sennit | Ashfall hub quests, frontier kills, the boss kills |
| Kessler Deepworks | Receptionist Cass Imura | Underdeep quests and kills, the boss kills |
| Outpost-42 Citizenry | Councillor Amara Holt | Outpost-42 quests, city odd-jobs (each point of job reputation × 12) |
| The Free Prospectors | Quartermaster Nell Dorrance | Breaker's Yard and Waystation quests, Cinder Rat kills |
| The Cinder Rats | none | nothing raises them. They start Hostile (−1500), each Rat kill costs 15, and they are capped at −1001, so always Hostile |

- **Gains:**
  - A quest gives 150 + 15 × its level to its faction. The faction comes from the quest's hub, and all Underdeep
    quests go to Kessler.
  - Kill rules are listed in `gains.kills`.
  - Rank changes are announced, along with any new quartermaster rewards.
- **Quartermasters.** Talking to one adds a **REWARDS** button to the dialogue, which opens the quartermaster window.
  - Each faction sells six rank-gated rewards, paid in Credits: gear or a cosmetic at Friendly, a recipe and gear at
    Honored, gear at Revered, and a title at Exalted.
  - The Exalted titles are "Ashfall's Own", "Deepworks Partner", "Citizen of Outpost-42" and "the Prospector".
  - Gear is built by a seeded `LootGenerator` at the reward's level and rarity. Cosmetics have no stats.
- **Greetings.** NPCs in a faction (`npc_factions`: by quartermaster, id prefix or hub) open their conversation with a
  line that depends on your standing:
  - cold below Neutral;
  - nothing at Neutral;
  - warm from Friendly;
  - revered from Revered.
- **Panels.** The reputation panel (**U**) shows one card per faction with its rank, a progress bar, the quartermaster
  and the next reward. The character sheet's Reputation tab shows a compact version.

## Achievements and titles (`achievements.gd`, `data/achievements.json`)

- **Size:** 110 achievements worth 1200 points.

| Category | Achievements |
|---|---|
| Quests | 23 |
| Exploration | 15 |
| Combat | 16 |
| Dungeons | 7 |
| Professions | 13 |
| Collections | 11 |
| City Life | 19 |
| Feats of Strength | 6 (worth 0 points, as in classic MMOs) |

- **Examples:** every Ashen Reaches location, finishing Act 1 (Hero of Ashfall), The Maw (Mawslayer), the Tank Wraith
  (the Angler), maxing a profession at skill 225 (the Artisan), winning chess on Hard (Grandmaster), visiting every
  Outpost-42 shop, hearing every Ash Echo, the hoverbike (the Rider), and the Maw without companions (the Unbowed).
- **Criteria.** Each criterion reads existing game state: quests, flags, discoveries, angling, professions, Secrets,
  the vault, reputation and the `Mmo` counters. Nothing is tracked twice. `verify_achievements` checks that every quest,
  enemy and fish an achievement names exists.
- **Earning.**
  - The chat announces it: "Achievement earned: …".
  - A **toast** appears at the top centre, with a badge, the name and the points.
  - Toasts queue and run in real time.
- **Panel (I):**
  - the categories down the side, with earned/total for each;
  - a Summary page with a bar per category and the most recent achievements;
  - rows with progress bars;
  - a **title picker**.
- **Titles.** The chosen title shows under your name in the player frame, as "<Mawslayer>". Titles come from
  achievements and from quartermasters.

## Vault (`bank.gd`, `ui/bank_window.gd`)

- **File.** One vault per PC, shared by every character: `bank.json`, kept beside the characters folder
  (`user://bank.json`; `Bank.file()` follows `CharacterStore.root`, so test runs stay in their sandbox).
  - The file has its own version (1).
  - Writes go through a `.tmp` file and keep a `.bak`.
  - Each change also saves the character, so a crash can't duplicate or lose an item.
- **Size.** 24 slots to start. Rows of 8 can be bought for 150 / 400 / 900 / 1800 / 3500 Credits, up to 64 slots.
- **Where:**
  - **Outpost-42's vault** is at the city's `Reserved_Bank` spot.
  - **Ashfall's strongbox** is beside Trader Sol and reaches only the first 12 slots.
- **Use.**
  - Opening the vault opens the bags too.
  - Right-click a bag item to deposit it. Stacks merge, and quest items stay with you.
  - Right-click a vault item to take it back.

## Mounts (`mount.gd`, `tools/blender/build_hoverbike.py`)

- **Hoverbike** (`assets/models/mounts/hoverbike.glb`, 520 triangles, low-poly, built headless in Blender):
  - sold at the dealer in Outpost-42's Docks, near the arrival spawn;
  - level 20 and **1500 Credits**;
  - owned for good;
  - 1.8× run speed.
- **Rental speeder** (`speeder.glb`, 576 triangles):
  - from the post by Ashfall's gate;
  - level 10 and 25 Credits for 30 real minutes;
  - 1.4× run speed;
  - when the rental ends, it flies itself home.
- **Riding.** **Z** summons or dismisses. You can ride only in the open Reaches:
  - not indoors (`Atmosphere.is_indoors`);
  - not in Outpost-42's sanctuary streets;
  - not in the Underdeep;
  - not while seated, in combat or casting.
- **Dismounting.** Taking damage, combat starting, dying or riding somewhere you can't puts you back on foot.
- **Rider.** You stand on the deck and your legs don't run; the bike bobs and leans.

## QoL

- **Keys:** **U** reputation, **I** achievements, **Z** mount. No other action uses them. The micro-menu has
  Reputation and Achievements buttons (icons from `tools/build_icons.gd`), and the Help window lists all three keys.
- **Character sheet:** a **Feats** summary showing points, earned/total, the title, rested status and the Feats of
  Strength earned. The Reputation tab is filled in.

## Checks

All of these run headless in the test sandbox. Add `--shots` to a windowed run
(`godot --path . --resolution 1920x1080 -s res://tools/<check>.gd -- --shots`) to write the screenshots.

| Check | Covers |
|---|---|
| `verify_rested` | rest areas, offline accrual, the cap, the kill bonus, the XP bar, save v9, v8 migration |
| `verify_death` | med-stations, the death panel, release, the ghost world, running back, the medic and sickness, a companion's resurrection, reloading mid-run |
| `verify_reputation` | data, quest/kill/odd-job gains, the Rats' cap, panels, the quartermaster, greetings |
| `verify_achievements` | data audit, real unlock paths, the toast, the panel, titles, save |
| `verify_bank` | kiosks, slot rows, deposit/withdraw, the strongbox limit, the window, sharing between characters |
| `verify_mount` | models, the rental, buying, speeds, riding rules, save |
| `verify_mmo_ui` | keys, the micro-menu, toggles and Esc, Help, the Feats summary, the rested XP bar |

`verify_combat` and `verify_arena_doors` were updated: death now means release, then the medic, instead of the old
automatic respawn.

## Tuning levers

- `Rested.RATE` / `HOURS` / `CAP` and the rest spots in `ASHFALL_SPOTS`.
- `GhostRun.RES_RADIUS`, `GHOST_SPEED`, `SICK_FROM_LEVEL` and `sickness_seconds()`; the health fractions in `res_*`.
- `data/factions.json`: `gains` (quest base / per level, kill rules, odd-job multiplier), rewards and prices, greetings.
- `data/achievements.json`: points, criteria, titles. Generated by a scratch script; edit the JSON directly.
- `Bank.BASE` / `ROW` / `ROW_COSTS` / `ASHFALL_SLOTS`.
- `Mount.HOVERBIKE_*` / `SPEEDER_*` / `RENT_*`.

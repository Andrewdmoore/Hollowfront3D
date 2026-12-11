# Hollowfront 3D — Tester Guide (v0.8.0 tester build)

Thanks for testing! This build has the tester commands switched on (you'll see **TESTER BUILD** in the corner and on
the title screen's version text). Press **Enter** to open the chat, type a command, press **Enter** to send.

## How to install

1. Download `Hollowfront3D_v0.8.0_Windows.zip` from the release page.
2. Extract the **whole folder** (right-click → Extract All). Don't run it from inside the zip.
3. Run `Hollowfront3D.exe`.
4. If Windows SmartScreen says "Windows protected your PC": click **More info** → **Run anyway**.

## Commands (`/help` lists them in game)

| Command | What it does | Example |
|---|---|---|
| `/help` | Lists every command | `/help` |
| `/tp <area>` | Teleport to a zone area (`/tp` alone lists them) | `/tp the_breach` |
| `/tp outpost42` | To Outpost-42's Docks (the city loads) | `/tp outpost42` |
| `/tp underdeep` | Into a fresh Underdeep instance (dungeon, levels 12-14) | `/tp underdeep` |
| `/level <n>` | Set your level | `/level 20` |
| `/gear [set]` | Generated gear for your level: `field` (fills empty slots), `dungeon` or `best` (replace what you wear) | `/gear dungeon` |
| `/credits <n>` | Add Credits | `/credits 5000` |
| `/quest complete <quest_id>` | Hand in a quest and everything before it | `/quest complete up_the_well` |
| `/party` | Fill your group with AI companions (`/party dismiss`, `/party focus <enemy>`) | `/party` |
| `/god` | Take no damage (again to turn off) | `/god` |
| `/angling <n>` | Set your Angling (fishing) level | `/angling 10` |
| `/reset` | Wipe this character's progress — asks first, then `/reset confirm` within 30 s | `/reset` |
| `/say`, `/emote`, `/wave`, `/sit`, `/dance`, `/cheer`, `/point`, `/clear` | Chat and emotes | `/dance 2` |

Areas for `/tp`: ashfall_station, gate_wastes, worker_camp, breakers_yard, supply_camp, dry_reservoir, relay_station,
mining_rig, pump_station, hauler_wreck, sensor_array, kassius_rig, waystation, foundry, workers_block, ash_dunes,
quarantine_clinic, perimeter_edge, the_breach — plus outpost42 and underdeep.

## Quick routes

- **Outpost-42 (the city):** `/level 20`, `/tp outpost42`, then buy the hoverbike at the Docks. Explore the shops,
  listen in on chatter, watch for street events.
- **The dungeon:** `/level 13`, `/gear dungeon`, `/party`, `/tp underdeep`.
- **Try out:** each class, professions, fishing (Angling), chess, the arcade cabinets and holo-cards in the Gambit
  Lounge, the drone races over the Concourse, the odd-jobs boards. Die once to try the ghost run.

## Reporting bugs

Post in Discord **#bug-reports** with:

1. A **screenshot** (or a short clip).
2. **Where** you were (zone / district, and what was around you).
3. **What you did** right before it happened, and what you expected instead.

## Known issues

- Party fights near the Ashfall Station gate can dip to about 34 fps (1% lows).

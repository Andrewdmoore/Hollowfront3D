# Credits

Third-party assets used by Hollowfront 3D.

## Animations (assets/animations/humanoid_base_v6.res)

### Universal Animation Library (Standard) -- Quaternius (CC0 1.0)

Source: https://opengameart.org/content/universal-animation-library (uploaded by quaternius; also
https://quaternius.itch.io/universal-animation-library). Licence file in the pack: CC0 1.0 Universal, "Models by
@Quaternius". Raw pack in assets/packs/anims/quaternius_ual/ (not committed); `tools/anim/import_ual_clips.gd`
retargets these clips (humanoid BoneMap) into the v7 clip library under the names on the right:

| Pack clip | Our clip |
|---|---|
| Spell_Simple_Idle | Cast_Channel |
| Spell_Simple_Shoot | Cast_Release |
| Spell_Simple_Enter | Cast_Enter |
| Sword_Attack | Melee_Sword |
| Sword_Idle | Idle_Blade |
| Punch_Jab | Melee_Jab |
| Punch_Cross | Melee_Cross |
| Push | Melee_Push |
| Pistol_Shoot | Shoot_Pistol |
| Hit_Chest | Hit_Chest |
| Hit_Head | Hit_Head |
| Death01 | Death_Fall |
| Roll | Dodge_Roll |
| PickUp_Table | Pick_Up |

The project's earlier clips (assets/packs/Mixamo/, the character packs' own) are as before; the job's brief named
assets/packs/mixamo/combat/, which doesn't exist here (Mixamo needs a login), so none came from there.

<!-- sfx:start -->
## Sound effects (assets/audio/sfx/)

Every file below is public domain (CC0 1.0); credited with thanks. Raw packs live in assets/packs/sfx/ (not committed); `python tools/audio/import_sfx.py` copies the chosen files.

### Sci-fi Sounds -- Kenney (kenney.nl) (CC0 1.0)

Source: https://opengameart.org/content/sci-fi-sounds

- `kenney_scifi__explosionCrunch_000.ogg` (original: `explosionCrunch_000.ogg`)
- `kenney_scifi__explosionCrunch_001.ogg` (original: `explosionCrunch_001.ogg`)
- `kenney_scifi__explosionCrunch_002.ogg` (original: `explosionCrunch_002.ogg`)
- `kenney_scifi__explosionCrunch_003.ogg` (original: `explosionCrunch_003.ogg`)
- `kenney_scifi__explosionCrunch_004.ogg` (original: `explosionCrunch_004.ogg`)
- `kenney_scifi__forceField_000.ogg` (original: `forceField_000.ogg`)
- `kenney_scifi__forceField_001.ogg` (original: `forceField_001.ogg`)
- `kenney_scifi__forceField_002.ogg` (original: `forceField_002.ogg`)
- `kenney_scifi__forceField_003.ogg` (original: `forceField_003.ogg`)
- `kenney_scifi__forceField_004.ogg` (original: `forceField_004.ogg`)
- `kenney_scifi__impactMetal_000.ogg` (original: `impactMetal_000.ogg`)
- `kenney_scifi__impactMetal_001.ogg` (original: `impactMetal_001.ogg`)
- `kenney_scifi__impactMetal_002.ogg` (original: `impactMetal_002.ogg`)
- `kenney_scifi__impactMetal_003.ogg` (original: `impactMetal_003.ogg`)
- `kenney_scifi__impactMetal_004.ogg` (original: `impactMetal_004.ogg`)
- `kenney_scifi__laserLarge_000.ogg` (original: `laserLarge_000.ogg`)
- `kenney_scifi__laserLarge_001.ogg` (original: `laserLarge_001.ogg`)
- `kenney_scifi__laserLarge_002.ogg` (original: `laserLarge_002.ogg`)
- `kenney_scifi__laserLarge_003.ogg` (original: `laserLarge_003.ogg`)
- `kenney_scifi__laserLarge_004.ogg` (original: `laserLarge_004.ogg`)
- `kenney_scifi__laserRetro_000.ogg` (original: `laserRetro_000.ogg`)
- `kenney_scifi__laserRetro_001.ogg` (original: `laserRetro_001.ogg`)
- `kenney_scifi__laserRetro_002.ogg` (original: `laserRetro_002.ogg`)
- `kenney_scifi__laserRetro_003.ogg` (original: `laserRetro_003.ogg`)
- `kenney_scifi__laserRetro_004.ogg` (original: `laserRetro_004.ogg`)
- `kenney_scifi__laserSmall_000.ogg` (original: `laserSmall_000.ogg`)
- `kenney_scifi__laserSmall_001.ogg` (original: `laserSmall_001.ogg`)
- `kenney_scifi__laserSmall_002.ogg` (original: `laserSmall_002.ogg`)
- `kenney_scifi__laserSmall_003.ogg` (original: `laserSmall_003.ogg`)
- `kenney_scifi__laserSmall_004.ogg` (original: `laserSmall_004.ogg`)
- `kenney_scifi__lowFrequency_explosion_000.ogg` (original: `lowFrequency_explosion_000.ogg`)
- `kenney_scifi__lowFrequency_explosion_001.ogg` (original: `lowFrequency_explosion_001.ogg`)

### Interface Sounds -- Kenney (kenney.nl) (CC0 1.0)

Source: https://opengameart.org/content/interface-sounds

- `kenney_interface__click_001.ogg` (original: `click_001.ogg`)
- `kenney_interface__click_002.ogg` (original: `click_002.ogg`)
- `kenney_interface__click_003.ogg` (original: `click_003.ogg`)
- `kenney_interface__close_001.ogg` (original: `close_001.ogg`)
- `kenney_interface__close_002.ogg` (original: `close_002.ogg`)
- `kenney_interface__confirmation_001.ogg` (original: `confirmation_001.ogg`)
- `kenney_interface__confirmation_002.ogg` (original: `confirmation_002.ogg`)
- `kenney_interface__error_004.ogg` (original: `error_004.ogg`)
- `kenney_interface__error_006.ogg` (original: `error_006.ogg`)
- `kenney_interface__maximize_006.ogg` (original: `maximize_006.ogg`)
- `kenney_interface__open_001.ogg` (original: `open_001.ogg`)
- `kenney_interface__open_002.ogg` (original: `open_002.ogg`)

### RPG Audio (50 RPG sound effects) -- Kenney (kenney.nl) (CC0 1.0)

Source: https://opengameart.org/content/50-rpg-sound-effects

- `kenney_rpg__dropLeather.ogg` (original: `dropLeather.ogg`)
- `kenney_rpg__footstep00.ogg` (original: `footstep00.ogg`)
- `kenney_rpg__footstep01.ogg` (original: `footstep01.ogg`)
- `kenney_rpg__footstep02.ogg` (original: `footstep02.ogg`)
- `kenney_rpg__footstep03.ogg` (original: `footstep03.ogg`)
- `kenney_rpg__footstep04.ogg` (original: `footstep04.ogg`)
- `kenney_rpg__footstep05.ogg` (original: `footstep05.ogg`)
- `kenney_rpg__footstep06.ogg` (original: `footstep06.ogg`)
- `kenney_rpg__footstep07.ogg` (original: `footstep07.ogg`)
- `kenney_rpg__footstep08.ogg` (original: `footstep08.ogg`)
- `kenney_rpg__footstep09.ogg` (original: `footstep09.ogg`)
- `kenney_rpg__handleCoins.ogg` (original: `handleCoins.ogg`)
- `kenney_rpg__handleCoins2.ogg` (original: `handleCoins2.ogg`)
- `kenney_rpg__handleSmallLeather.ogg` (original: `handleSmallLeather.ogg`)
- `kenney_rpg__handleSmallLeather2.ogg` (original: `handleSmallLeather2.ogg`)
- `kenney_rpg__knifeSlice.ogg` (original: `knifeSlice.ogg`)
- `kenney_rpg__knifeSlice2.ogg` (original: `knifeSlice2.ogg`)

### 100 CC0 SFX -- rubberduck (CC0 1.0)

Source: https://opengameart.org/content/100-cc0-sfx

- `rubberduck_100__hit_01.ogg` (original: `hit_01.ogg`)
- `rubberduck_100__hit_02.ogg` (original: `hit_02.ogg`)
- `rubberduck_100__hit_03.ogg` (original: `hit_03.ogg`)
- `rubberduck_100__hit_04.ogg` (original: `hit_04.ogg`)
- `rubberduck_100__metal_01.ogg` (original: `metal_01.ogg`)
- `rubberduck_100__metal_02.ogg` (original: `metal_02.ogg`)
- `rubberduck_100__metal_03.ogg` (original: `metal_03.ogg`)
- `rubberduck_100__slam_01.ogg` (original: `slam_01.ogg`)
- `rubberduck_100__slam_02.ogg` (original: `slam_02.ogg`)
- `rubberduck_100__slam_03.ogg` (original: `slam_03.ogg`)
- `rubberduck_100__slam_04.ogg` (original: `slam_04.ogg`)

### 80 CC0 RPG SFX -- rubberduck (CC0 1.0)

Source: https://opengameart.org/content/80-cc0-rpg-sfx

- `rubberduck_80rpg__blade_01.ogg` (original: `blade_01.ogg`)
- `rubberduck_80rpg__blade_02.ogg` (original: `blade_02.ogg`)
- `rubberduck_80rpg__blade_03.ogg` (original: `blade_03.ogg`)
- `rubberduck_80rpg__creature_die_01.ogg` (original: `creature_die_01.ogg`)
- `rubberduck_80rpg__creature_hurt_01.ogg` (original: `creature_hurt_01.ogg`)
- `rubberduck_80rpg__creature_hurt_02.ogg` (original: `creature_hurt_02.ogg`)
- `rubberduck_80rpg__creature_misc_01.ogg` (original: `creature_misc_01.ogg`)
- `rubberduck_80rpg__creature_misc_02.ogg` (original: `creature_misc_02.ogg`)
- `rubberduck_80rpg__creature_misc_03.ogg` (original: `creature_misc_03.ogg`)
- `rubberduck_80rpg__creature_misc_04.ogg` (original: `creature_misc_04.ogg`)
- `rubberduck_80rpg__creature_slime_01.ogg` (original: `creature_slime_01.ogg`)
- `rubberduck_80rpg__creature_slime_02.ogg` (original: `creature_slime_02.ogg`)
- `rubberduck_80rpg__item_coins_01.ogg` (original: `item_coins_01.ogg`)
- `rubberduck_80rpg__item_coins_02.ogg` (original: `item_coins_02.ogg`)
- `rubberduck_80rpg__item_coins_03.ogg` (original: `item_coins_03.ogg`)
- `rubberduck_80rpg__item_coins_04.ogg` (original: `item_coins_04.ogg`)
- `rubberduck_80rpg__item_gem_01.ogg` (original: `item_gem_01.ogg`)
- `rubberduck_80rpg__item_gem_02.ogg` (original: `item_gem_02.ogg`)
- `rubberduck_80rpg__item_gem_03.ogg` (original: `item_gem_03.ogg`)
- `rubberduck_80rpg__item_gem_04.ogg` (original: `item_gem_04.ogg`)
- `rubberduck_80rpg__item_misc_01.ogg` (original: `item_misc_01.ogg`)
- `rubberduck_80rpg__item_misc_02.ogg` (original: `item_misc_02.ogg`)
- `rubberduck_80rpg__spell_01.ogg` (original: `spell_01.ogg`)
- `rubberduck_80rpg__spell_02.ogg` (original: `spell_02.ogg`)
- `rubberduck_80rpg__spell_fire_01.ogg` (original: `spell_fire_01.ogg`)
- `rubberduck_80rpg__spell_fire_02.ogg` (original: `spell_fire_02.ogg`)
- `rubberduck_80rpg__spell_fire_03.ogg` (original: `spell_fire_03.ogg`)
- `rubberduck_80rpg__spell_fire_04.ogg` (original: `spell_fire_04.ogg`)

<!-- sfx:end -->

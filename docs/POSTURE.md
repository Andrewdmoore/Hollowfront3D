# Posture: why the characters slouched, and what holds them upright now

Scope: the standing pose (and the arms in walk / run) of every humanoid -- the player on both body frames and every NPC.
This is about the animation chain. The body's shape (shoulders, trapezius, neck) is a separate job: the v5 base body.

All angles are degrees, lengths cm, measured by `tools/posture_probe.gd` in skeleton space (+Z forward, +X the
character's left, +Y up) as a mean of 8 samples over the clip. "Forward" is positive.

| column | meaning |
|---|---|
| torso | hips -> neck line, lean forward |
| chest / neck / head | pitch from the bone's rest |
| clavF / clavUp | the clavicle forward / raised, from its rest on the chest |
| uaF / uaOut | upper arm forward of vertical (side view) / away from the body (front view) |
| uaTorso | upper arm against the torso's own line |
| elbow | elbow bend |
| faF | forearm forward of vertical |
| handGap | wrist outside the hip joint |
| handX | wrist from the midline |
| thighF / knee / toe | thigh forward of vertical / knee bend / toe-out |
| feet | ankles apart |
| footY / slide | ankles above their rest height / an ankle's travel over the clip |

## The chain

1. **Source clips.** Mixamo FBX (`assets/packs/mixamo`: Idle, Running, Jump, a dance) and the Quaternius pack's clips.
   `assets/packs/` is not in the repository: what is committed is the baked library, `assets/animations/humanoid_base.res`
   (and `social.res`).
2. **Import / retarget.** Every skeleton imports as `%GeneralSkeleton` with SkeletonProfileHumanoid's bone names and
   rest *axes*. A clip's keys are therefore rotations **from the rest pose**, and play on any body as the same turns
   from that body's own rest. The retarget moves rotation deltas, not bone directions. The importer's `fix_silhouette`
   re-aims a bone whose rest is more than 15 deg off the profile's T-pose and moves the difference into the clip.
3. **Bake.** `tools/bake_humanoid_animations.gd` bakes the pack's clips (relative to bind: exact on our bodies);
   `tools/import_mixamo_clips.gd` adds the Mixamo ones.
4. **Our bodies' rest.** Both frames keep the pack rig's rest; `CharacterBuilder._proportions` draws the shoulder joints
   in (`SHOULDER_IN`) and scales the head at build time.
5. **Run-time modifiers** under `%GeneralSkeleton`: `RelaxedHands`, `Posture` (`PostureModifier`: spine pitch
   Spine -1, Chest -1.5, UpperChest -1.5, Neck +0.5, Head -2; each clavicle 5 back), then a held item's `HandGrip`, the
   sitting / emote poses and an NPC's stance (`NpcPoseModifier`: absolute directions, independent of the idle).
6. **Per-NPC choices.** The roster picks an idle clip per NPC: 34 `Idle`, 16 `Idle_Neutral` (Hollis among them), 1
   `Idle_Gun`. No NPC has a pose override beyond the two stances.

## What was measured

Rest silhouettes (the direction of each bone, joint to next joint):

| | spine > chest | clavicle fwd / up | forearm fwd | thigh fwd | shin fwd | hip joints apart | shoulder joints apart |
|---|---|---|---|---|---|---|---|
| profile (T-pose) | 0 | 0 / 0 | 0 | 0 | 0 | | |
| Mixamo Idle rig | -8.5 | -11.9 / -2.8 | 0 | +0.4 | -3.9 | 16.4 | |
| Frame A (pack rig) | -2.5 | -4.1 / +34.3 | +7.2 | +5.6 | -2.8 | 24.2 | 30.6 (27.3 in game) |
| Frame B | -10.2 | -4.1 / +31.4 | +8.0 | +5.0 | -2.7 | 19.4 | 23.4 (21.3 in game) |

The standing pose, step by step (Frame A unless noted):

| | torso | neck | clavF | clavUp | uaF | uaOut | elbow | faF | thighF | knee | feet | toe |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Mixamo Idle on its own rig | -6.0 | 7.5 | 15.1 | -13.4 | 2.3 | 8.4 | 4.1 | 5.3 | 8.1 | 14.8 | 25.6 | 20.4 |
| the same clip on our body (`Idle_Mixamo`) | -1.6 | 7.5 | 18.1 | -13.7 | 1.4 | 9.2 | 12.5 | 10.6 | 13.1 | 18.8 | 36.2 | 20.4 |
| the old player `Idle` (Mixamo + the old `STANCE`) | | 7.5 | 18.1 | -13.7 | -10.9 | 23.0 | 26.3 | 15.0 | 13.2 | 18.8 | 47.5 | 20.6 |
| ... in game, Posture on | -3.6 | 4.0 | 11.7 | | -8.9 | | | 17.8 | | | | |
| Hollis, old `Idle_Neutral` (the pack's, exact) | -0.6 | 1.0 | -3.5 | 0.2 | -13.4 | 19.7 | 30.4 | 11.1 | 10.9 | 18.2 | 24.1 | 0.0 |

Run (neck / head pitch): the raw Running.fbx 19.7 / 9.1; after import 46.2 / 35.9.

The shoulder sockets are where they should be: the shoulder joint sits 1-2 cm ahead of the torso's side midline and the
hip joint on the thigh's. The mesh was not the cause.

## Root cause: which step did what

**A. The importer hung the head in Run and Jump.** Running.fbx and Jump.fbx come on a different Mixamo rig, whose head
joint sits 26.8 deg forward of its neck joint at rest. That is over `fix_silhouette`'s 15 deg threshold, so the importer
"straightened" the neck and put the 26.8 deg into the clips: the run's neck went from 19.7 to 46.2 and its head from 9.1
to 35.9, on every body. (Idle.fbx was untouched by the fixer.)

**B. The retarget added our rest pose on top of every Mixamo clip.** Mixamo keys from a T-pose; our bodies' rest is not
one (forearm 7-8 forward, thigh 5-5.6 forward, shin 2.8 back, hip joints half again as far apart). Being under 15 deg,
none of it was corrected, so each Mixamo clip gained: elbow +8.4, forearm +5.3 forward, thigh +5, knee +4, the feet
10.6 cm further apart and about 1 cm off the ground. **This is the forward arm angle and the "sitting back" on bent
knees.**

**C. The source stand is itself a slouch.** Mixamo's Idle rolls the clavicles 15 forward and drops them 13, carries the
neck 7.5 forward, the thighs 8 forward, the knees bent 15 and the toes 20 out. **This is the hunch.**

**D. The old `STANCE` patch made it worse.** Baked on top of the Idle to push the arms off the body, it took the upper
arm to 23 out and 11 back, the elbow to 26, the forearm to 15 forward (so the hands hung in front of the thighs) and the
feet to 47.5 cm.

**E. `PostureModifier` only hid part of it.** It takes about 4 off the chest, 3.5 off the neck and 7 off the clavicles'
roll, and does nothing for the arms or the legs.

**Why Hollis looked better:** his `Idle_Neutral` is the pack's own clip, baked exactly onto the rig it was made for --
so B and C do not apply: feet at hip width, toes forward, neck 1, clavicles back. He still stood on bent knees (18)
with the upper arms 13 behind the body and a 30 elbow.

A narrower cause of the run's fist crossing the chest on Frame B: our shoulder joints are narrower than the Mixamo
rig's, so a forearm swung in front of the body ends nearer the midline.

## The fix

At the source, in the two tools that make the clips. No new run-time modifier; `PostureModifier` is unchanged.

`tools/import_mixamo_clips.gd` (every Mixamo clip):
- `KEEP_REST`: the spine, neck, head, clavicles and feet are left out of `fix_silhouette` (A).
- `_limbs()`: each arm and leg bone's keys are re-aimed so the bone *points* as it does on the Mixamo rig, measured
  between the two rests, whatever the angle; hands and feet keep their own orientation (B).
- `_clavicles()`: Mixamo's clavicles lie level, ours rise 34 to the shoulder joint, so a clavicle rolling about its own
  length swung our shoulder forward. The roll is handed to the upper arm, which ends up oriented as before.
- `OPEN_ARMS`: the run's upper arms turned outward 16 about their own length, so the leading fist clears the sternum.
- The old `STANCE` and `_stance()` are gone; `ASSIGN` only assigns `Run` (D).

`tools/build_stance.gd` (new; `Idle` and `Idle_Neutral`): a clip authored as somebody else's stand cannot be nudged
into ours (C), so each stance clip keeps only its source's *motion* -- every bone's turn about its own mean: the
breathing, the sway, the weight shifts -- and stands it on one designed pose:

    key(t) = stance * inverse(mean of the source) * source(t)

`STANCE` is written the way it is judged, as it shows in game (degrees from the side and from the front). It is solved
once on the bodies' rest *through* `PostureModifier`'s constants, and the hips are placed by forward kinematics so both
frames' ankles sit at rest height. The sources are kept beside the results (`Idle_Mixamo`, `Idle_Neutral_Pack`) and a
built clip carries the metadata `stance_of`, so the tool can be re-run.

Both idles now share one stance, so the player and every roster entry on `Idle` / `Idle_Neutral` (50 of the 51)
stand the same way.

## Result (in game, Posture on)

| | target | Frame A | Frame B | before (A, the old player `Idle`) |
|---|---|---|---|---|
| uaF | within 5 of vertical | -3.0 | -2.8 | -8.9 |
| uaTorso | within 5 of the torso's line | 0.1 | 2.6 | |
| uaOut | a little off the body | 13.0 | 13.0 | 23.0 |
| elbow | a slight bend | 10.6 | 11.2 | 26.3 |
| faF | hands beside the thighs | 7.0 | 7.9 | 17.8 |
| handGap | a gap at the waist | 9.6 | 10.2 | 16.2 |
| chest | up | -3.0 | -3.0 | -2.2 |
| neck | vertical | -1.0 | -1.0 | 4.0 |
| head | level | 0.1 | 0.1 | -6.1 |
| clavF | shoulders back | -3.7 | -3.8 | 11.7 |
| thighF | legs under the hips | 3.4 | 2.9 | 13.2 |
| knee | straight, not locked | 5.4 | 4.7 | 18.8 |
| toe | forward | 5.0 | 5.0 | 20.6 |
| footY | on the ground | 0.0 | 0.0 | 1.3 |
| Run neck / head | the source's, no more | 16.2 / 3.6 | 16.2 / 3.6 | 46.2 / 35.9 |
| Walk handX / Run handX | beside the body | 14.1 / 8.1 | 11.1 / 6.7 | |

The "before" column is from the tables above (in game where that was measured, otherwise the library clip).

Renders: `assets/renders/characters/posture_fix/` (`before_*`, `after_*`, and the sheet `POSTURE_REVIEW.png`).

Not changed: the combat idles (`Idle_Gun`, `Idle_Sword`) keep their crouch, `Walk` is still the pack's clip (its legs
stay bent), and the run keeps the forward lean its source has (chest 22).

## Rebuild chain

    godot --headless --path . -s res://tools/bake_humanoid_animations.gd   (only to rebuild the library from the pack)
    godot --headless --path . -s res://tools/import_mixamo_clips.gd        (writes the BoneMap / KEEP_REST into each .import)
    godot --headless --path . --import                                      (only when that changed an .import)
    godot --headless --path . -s res://tools/import_mixamo_clips.gd        (bakes the retargeted clips)
    godot --headless --path . -s res://tools/build_stance.gd               (Idle / Idle_Neutral)
    godot --headless --path . -s res://tools/build_melee_stance.gd         (Idle_Sword's guard arm is cut from Idle)
    godot --headless --path . -s res://tools/build_player_anim.gd          (the player's animation tree)

The first four need `assets/packs/`. `build_stance.gd` onward work from the committed library alone.

To change the stance, edit `STANCE` in `tools/build_stance.gd` and run the last three steps.

## Checking it

    godot --headless --path . -s res://tools/verify_posture.gd             (the bands; needs no pack sources)
    godot --headless --path . -s res://tools/posture_probe.gd [-- <clip>]  (every step of the chain, same columns)
    godot --path . --resolution 1920x1080 -s res://tools/posture_shots.gd -- <tag>   (22 shots of both frames)
    python tools/posture_review_sheet.py                                   (before | after -> POSTURE_REVIEW.png)

`verify_posture.gd` builds a `CharacterBuilder` model of each frame, plays the library's clip and reads the pose after
the modifiers: the stance bands on `Idle` and `Idle_Neutral`, the arms and head in `Walk` and `Run`, Hollis as the
roster builds him, and that both idles are stance clips with their sources beside them.

## When it drifts

A failing band means the pose moved; find the step before widening anything. Run `posture_probe.gd` and see where the
number first goes wrong:

- **wrong in "library", right in "source"**: the import. A new Mixamo clip on a rig with an odd rest (check the neck /
  head against the raw FBX: `KEEP_REST`), or `_limbs()` not applied.
- **right in "library", wrong in "game"**: a modifier. `PostureModifier`'s constants changed without re-running
  `build_stance.gd` (the stance is solved through them), or a new modifier was added after it.
- **arms right, hands inside the hips or far out**: the bodies changed. `SHOULDER_IN` or the body's width moved the
  shoulder joints or the waist; retune `STANCE.upper_arm_out` / `forearm_out` (`handGap`, `handX`, `stride` are the
  bands that see it).
- **feet off the ground or sliding**: the leg lengths or the hips' height changed; `build_stance.gd` re-solves the
  hips' place on a re-run.
- **`Idle_Sword` broken after an Idle change**: `build_melee_stance.gd` was not re-run.
- **the library was rebuilt from the pack** (`bake_humanoid_animations.gd` makes a fresh one): run the whole chain.

"""Writes data/ability_juice.json: every ability in data/classes.json -> the clip it plays (the v7 library), its
sound (data/sfx.json event) and its VFX style (CombatJuice.VFX). Rules by class / type / effect source, then
OVERRIDES by name. Run: python tools/anim/ability_juice.py   (verify_combat_juice checks every ability has an entry,
its clip is in the library and its sound is an event).
Clips: "shoot" = the gun pipeline (Gun_Shoot / Rifle_Shoot with Run_Shoot when moving, by the held weapon); any
other name is a clip of res://assets/animations/humanoid_base_v6.res played as an upper-body one-shot."""
import json, os
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OVERRIDES = {
    # operator
    "Combat Knife": ("Melee_Jab", "swing", "slash"),
    "Frag Grenade": ("Cast_Release", "explosion", "nova"),
    "Flashbang": ("Cast_Release", "explosion", "nova"),
    "EMP Burst": ("Cast_Release", "explosion", "nova"),
    "Snare Trap": ("Pick_Up", "loot_item", "ground"),
    "Web Mine": ("Pick_Up", "loot_item", "ground"),
    "Sidewinder": ("Cast_Enter", "swing", "dash"),
    "Holo-Decoy": ("Cast_Enter", "shield", "buff"),
    "Scatter Shot": ("shoot", "shot_heavy", "muzzle_big"),
    "Volley": ("shoot", "shot_heavy", "muzzle_big"),
    "Aimed Shot": ("shoot", "shot_heavy", "muzzle_big"),
    "Killshot": ("shoot", "shot_heavy", "muzzle_big"),
    "Perfect Shot": ("shoot", "shot_heavy", "muzzle_big"),
    "Piercing Shot": ("shoot", "shot_heavy", "muzzle_big"),
    "Absolute Zero": ("Cast_Release", "shield", "nova"),
    "Flash Freeze": ("shoot", "shield", "muzzle_big"),
    # soldier
    "Crush": ("Melee_Sword", "swing", "slash"),
    "Plasma Bash": ("Melee_Cross", "hit_crit", "slash"),
    "Lacerate": ("Sword_Slash", "swing", "slash"),
    "Hobble": ("Melee_Jab", "swing", "slash"),
    "Disrupt": ("Melee_Jab", "swing", "slash"),
    "Counterstrike": ("Melee_Cross", "swing", "slash"),
    "Cleave": ("Melee_Sword", "swing", "slash"),
    "Execute": ("Melee_Sword", "hit_crit", "slash"),
    "Blade Rush": ("Melee_Sword", "swing", "dash"),
    "Phase Strike": ("Melee_Cross", "cast_release", "dash"),
    "Magnetic Grasp": ("Melee_Push", "cast_release", "beam"),
    "Hurl": ("Cast_Release", "swing", "beam"),
    "Breach Charge": ("Melee_Cross", "explosion", "dash"),
    "Shockwave": ("Melee_Push", "explosion", "nova"),
    "Whirlblade": ("Melee_Sword", "swing", "nova"),
    "Bladestorm": ("Melee_Sword", "swing", "nova"),
    "Battle Cry": ("Melee_Push", "hit_crit", "buff"),
    "Intimidating Roar": ("Melee_Push", "hit_crit", "nova"),
    "Rally": ("Melee_Push", "ui_confirm", "buff"),
    "Taunt": ("Melee_Push", "hit_crit", "buff"),
    "Second Wind": ("Cast_Enter", "heal", "heal"),
    # corpsman
    "Toxin Dart": ("Shoot_Pistol", "shot_light", "muzzle"),
    "Pulse": ("Cast_Release", "cast_release", "spell"),
    "Synapse Spike": ("Cast_Release", "cast_release", "spell"),
    "Neural Jolt": ("Cast_Release", "cast_release", "spell"),
    "Sedate": ("Cast_Release", "cast_release", "spell"),
    "Nanite Swarm": ("Cast_Release", "fire", "nova"),
    "Outbreak": ("Cast_Release", "fire", "nova"),
    "Pandemic": ("Cast_Release", "fire", "nova"),
    "Blight": ("Cast_Release", "fire", "spell"),
    "Wasting": ("Cast_Release", "fire", "spell"),
    "Parasite": ("Cast_Release", "fire", "spell"),
    "Purge": ("Cast_Enter", "heal", "heal"),
    "Resuscitate": ("Pick_Up", "heal", "heal"),
    "Synthesize Rations": ("Pick_Up", "loot_item", "buff"),
    "Nanite Ward": ("Cast_Release", "shield", "shield"),
    "Mending Pulse": ("Cast_Release", "shield", "shield"),
    "Attack": ("", "", ""),               # auto-attack: the class's attack_animation, its own sounds
}
def rule(cls, a):
    t, src = a.get("type", ""), a.get("effect_source", "")
    if cls == "corpsman" or src == "cast_hand":
        if t in ("heal", "heal_over_time", "chain_heal", "restore"):
            return ("Cast_Release", "heal", "heal")
        if t == "absorb_shield":
            return ("Cast_Release", "shield", "shield")
        if t == "buff":
            return ("Cast_Enter", "shield", "buff")
        return ("Cast_Release", "cast_release", "spell")
    if t in ("buff", "escape", "movement"):
        return ("Cast_Enter", "shield", "buff")
    if cls == "soldier":
        return ("Melee_Sword", "swing", "slash")
    if t in ("aoe_damage",):
        return ("shoot", "shot_heavy", "muzzle_big")
    if t == "debuff":
        return ("Cast_Enter", "cast_charge", "buff")
    return ("shoot", "shot_light", "muzzle")
d = json.load(open(os.path.join(ROOT, "data", "classes.json"), encoding="utf-8"))
out = {}
def walk(lst, cls):
    for a in lst:
        n = a.get("ability_name") or a.get("name")
        if n in out:
            continue
        clip, sfx, vfx = OVERRIDES.get(n) or rule(cls, a)
        out[n] = {"clip": clip, "sfx": sfx, "vfx": vfx}
for cid, c in d.items():
    if isinstance(c, dict):
        walk(c.get("abilities", []), cid)
        walk(c.get("spec_abilities", []), cid)
walk(d.get("general_abilities", []), "general")
doc = {"_about": "Generated by tools/anim/ability_juice.py -- edit that. ability name -> clip (an upper-body one-shot "
       "from the v7 library; \"shoot\" = the gun pipeline; \"\" = the class's attack_animation), sfx (data/sfx.json "
       "event, played at the caster as the ability goes off), vfx (CombatJuice.VFX style, in the class colour).",
       "abilities": out}
with open(os.path.join(ROOT, "data", "ability_juice.json"), "w", encoding="utf-8", newline="\n") as fh:
    json.dump(doc, fh, indent="\t")
    fh.write("\n")
from collections import Counter
print(len(out), "abilities;", Counter(v["clip"] for v in out.values()))

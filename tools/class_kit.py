"""The Classic-style class kits (levels 1-40) for data/classes.json: every class's general abilities, their ranks
(Classic: bought from the trainer every 6-8 levels, stronger and dearer), trainer prices, and the tuning that keeps
verify_balance / verify_specs green -- plus the spec abilities and talents reconciled with the kit (docs/ABILITIES.md
lists the overlaps), the Soldier's avoidance and the Rust Spinners' venom.
Run from the repo root, then rerun tools/build_abilities_doc.gd and the verify suite:
    python tools/class_kit.py
It rewrites only the class `abilities` blocks, the changed spec abilities and the listed top-level numbers in place
(classes.json is hand-formatted: everything else keeps its lines), and is idempotent."""
import json, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
# rank tuning: each rank's amount grows by AMOUNT_PER_LEVEL per level past rank 1's level; regen-resource costs by
# COST_PER_LEVEL (Rage costs stay: Classic)
AMOUNT_PER_LEVEL = 0.01
HEAL_PER_LEVEL = 0.005            # heal / HoT / shield ranks grow slower: a healer's ranks stack on every heal it casts
COST_PER_LEVEL = 0.02


def price(level):
    """Trainer price in Credits: Classic's curve (about 1.2 x level^2), to the nearest 5."""
    return 0 if level <= 1 else int(5 * round((1.2 * level * level + 10) / 5))


def ab(name, level, color, typ, desc, ranks=(), **f):
    d = {"ability_name": name, "unlock_level": level}
    if level > 1:
        d["train_cost"] = price(level)
    d["icon_color"] = color
    d["type"] = typ
    d.update(f)
    d["description"] = desc
    if ranks:
        d["_rank_levels"] = list(ranks)
    return d


def expand(d, regen):
    levels = d.pop("_rank_levels", None)
    if not levels:
        return d
    base_level = d["unlock_level"]
    out = []
    per = HEAL_PER_LEVEL if d["type"] in ("heal", "heal_over_time", "absorb_shield", "chain_heal") else AMOUNT_PER_LEVEL
    for lv in levels:
        k = 1.0 + per * (lv - base_level)
        r = {"unlock_level": lv, "train_cost": price(lv)}
        for key in ("amount", "amount_min", "amount_max"):
            if key in d and d[key] > 0:
                r[key] = round(d[key] * k, 2 if d[key] < 10 else 1)     # (small ticks need the second decimal to grow)
        if regen and d.get("cost", 0) > 0:
            r["cost"] = round(d["cost"] * (1.0 + COST_PER_LEVEL * (lv - base_level)))
        for key in ("stat_bonus",):
            if key in d:
                r[key] = {s: round(v * k) for s, v in d[key].items()}
        out.append(r)
    d["ranks"] = out
    return d


RED, AMBER, GREEN, CYAN, BLUE = [0.85, 0.3, 0.28], [0.95, 0.6, 0.2], [0.4, 0.9, 0.5], [0.5, 0.85, 0.95], [0.45, 0.6, 1.0]
M, S, SELF = "weapon_muzzle", "cast_hand", "self"

SOLDIER = [
    ab("Crush", 1, [0.8, 0.3, 0.3], "damage", "Strike your target at point-blank range with crushing force.", (8, 16, 24, 32, 40),
       target_type="enemy", effect_source=M, damage_scaling="power", amount=10.5, cast_range=5.0, cooldown=5.0, cost=20.0),
    ab("Plasma Bash", 1, [0.85, 0.55, 0.2], "damage", "Drive your weapon into the target with a burst of plasma energy.", (7, 14, 22, 30, 38),
       target_type="enemy", effect_source=M, damage_scaling="power", amount=13.5, cast_range=5.0, cooldown=4.0, cost=25.0),
    ab("Battle Cry", 2, [0.95, 0.5, 0.25], "buff", "A war cry that steels you and your party: more Might for two minutes.", (10, 18, 26, 34),
       target_type="party", effect_source=SELF, animation="melee", stat_bonus={"power": 1.5}, duration=120.0, cast_range=0.0, cooldown=0.0, cost=10.0),
    ab("Breach Charge", 4, [0.9, 0.45, 0.25], "charge", "Charge an enemy at least 8 m away: you crash into it, root it for a moment and come out of it with Rage.",
       target_type="enemy", effect_source=SELF, root_duration=1.0, resource_gain=15.0, min_range=8.0, cast_range=25.0, cooldown=15.0, cost=0.0),
    ab("Lacerate", 4, [0.75, 0.15, 0.12], "damage_over_time", "Open a ragged wound that bleeds for 15 seconds.", (12, 20, 28, 36),
       target_type="enemy", effect_source=M, damage_scaling="power", amount=0.6, tick_interval=3.0, duration=15.0, cast_range=5.0, cooldown=0.0, cost=10.0),
    ab("Shockwave", 6, [0.9, 0.8, 0.3], "aoe_damage", "Stomp and release a kinetic shockwave: every enemy within 10 m is hit and staggered, attacking slower for 10 seconds.", (14, 22, 30, 38),
       target_type="enemy", effect_source=SELF, damage_scaling="power", amount=14.0, aoe_radius=10.0, aoe_around_self=True, attack_slow=0.2, debuff_duration=10.0, cast_range=0.0, cooldown=9.0, cost=40.0),
    ab("Hobble", 8, [0.55, 0.75, 0.95], "damage", "A low strike at the legs: the target is slowed by half for 10 seconds.",
       target_type="enemy", effect_source=M, damage_scaling="power", amount=4.0, slow_amount=0.5, slow_duration=10.0, cast_range=5.0, cooldown=0.0, cost=10.0),
    ab("Disrupt", 10, [0.45, 0.8, 0.95], "damage", "A quick jab that interrupts the target's cast.",
       target_type="enemy", effect_source=M, damage_scaling="power", amount=4.0, interrupts=True, cast_range=5.0, cooldown=10.0, cost=10.0),
    ab("Second Wind", 12, [0.45, 0.9, 0.45], "heal", "Turn your fury into breath: spend Rage to heal yourself.", (20, 28, 36),
       target_type="self", effect_source=SELF, animation="melee", damage_scaling="power", amount=20.0, cast_range=0.0, cooldown=20.0, cost=25.0),
    ab("Intimidating Roar", 14, [0.85, 0.45, 0.35], "aoe_debuff", "A roar that cows every enemy within 10 m: they deal 20% less damage for 20 seconds.",
       target_type="enemy", effect_source=SELF, animation="melee", aoe_radius=10.0, weaken=0.2, debuff_duration=20.0, cast_range=0.0, cooldown=10.0, cost=10.0),
    ab("Counterstrike", 16, [0.95, 0.75, 0.3], "damage", "Punish an opening: a heavy strike you can only make for a few seconds after you dodge or block.", (24, 32, 40),
       target_type="enemy", effect_source=M, damage_scaling="power", amount=16.0, requires_avoid=True, cast_range=5.0, cooldown=5.0, cost=5.0),
    ab("Grit", 18, [0.6, 0.7, 0.85], "buff", "Set your jaw: you take 20% less damage for 10 seconds.",
       target_type="self", effect_source=SELF, animation="melee", damage_reduction=0.2, duration=10.0, cast_range=0.0, cooldown=90.0, cost=0.0),
    ab("Cleave", 20, [0.85, 0.35, 0.3], "damage", "A wide swing that hits your target and the enemy beside it.", (28, 36),
       target_type="enemy", effect_source=M, damage_scaling="power", amount=14.0, extra_targets=1, cast_range=5.0, cooldown=6.0, cost=20.0),
    ab("Rally", 24, [0.95, 0.85, 0.4], "buff", "Rally your party: 15% more maximum health for 20 seconds, and the health to fill it.",
       target_type="party", effect_source=SELF, animation="melee", max_health_pct=0.15, duration=20.0, cast_range=0.0, cooldown=180.0, cost=0.0),
    ab("Berserk Protocol", 30, [1.0, 0.35, 0.2], "buff", "Override your limiters: slows and roots fall off you and can't take hold for 10 seconds, and you gain Rage.",
       target_type="self", effect_source=SELF, animation="melee", cc_immune=True, resource_gain=25.0, duration=10.0, cast_range=0.0, cooldown=30.0, cost=0.0),
    ab("Hurl", 36, [0.8, 0.55, 0.35], "damage", "Throw a chunk of scrap at a distant enemy: damage and a lot of threat. Pulls from range.",
       target_type="enemy", effect_source=SELF, animation="melee", damage_scaling="power", amount=18.0, bonus_threat_multiplier=1.0, cast_range=30.0, cooldown=10.0, cost=10.0),
]

CORPSMAN = [
    ab("Nano Beam", 1, [0.4, 0.9, 0.5], "heal", "Channel a focused stream of healing nanobots at an ally. Requires a 1.5 second channel.", (7, 14, 21, 28, 35),
       target_type="ally", effect_source=S, damage_scaling="synapse", amount=22.0, cast_range=29.2, cooldown=1.5, cast_time=1.5, cost=20.0, animation="cast"),
    ab("Pulse", 1, [0.8, 0.4, 0.4], "damage", "Fire a concentrated energy pulse at an enemy.", (8, 15, 22, 29, 36),
       target_type="enemy", effect_source=S, damage_scaling="precision", amount=9.5, cast_range=25.0, cooldown=2.0, cost=15.0, animation="cast"),
    ab("Toxin Dart", 2, [0.55, 0.85, 0.25], "damage_over_time", "A dart of engineered toxin: it poisons the target for 12 seconds.", (10, 18, 26, 34),
       target_type="enemy", effect_source=M, damage_scaling="synapse", amount=1.5, tick_interval=2.0, duration=12.0, cast_range=25.0, cooldown=0.0, cost=15.0),
    ab("Nanite Ward", 4, [0.45, 0.8, 1.0], "absorb_shield", "A thin film of nanites over an ally (or yourself) that soaks up damage.", (14, 24, 34),
       target_type="ally", effect_source=S, damage_scaling="synapse", amount=8.0, duration=15.0, cast_range=29.2, cooldown=20.0, cost=20.0, animation="cast"),
    ab("Triage", 4, [0.5, 0.95, 0.7], "heal", "Rapidly apply emergency field medicine to yourself.", (11, 18, 25, 32, 39),
       target_type="self", effect_source=S, damage_scaling="synapse", amount=25.0, cast_range=0.0, cooldown=10.0, animation="cast"),
    ab("Neural Boost", 6, [0.6, 0.7, 1.0], "buff", "Tune your party's neural links: more Synapse for 30 minutes.", (16, 26, 36),
       target_type="party", effect_source=S, animation="cast", stat_bonus={"synapse": 3.0}, duration=1800.0, cast_range=0.0, cooldown=0.0, cost=20.0),
    ab("Mask Signature", 6, [0.55, 0.6, 0.7], "buff", "Scramble your bio-signature: every enemy fighting you loses half its threat on you.",
       target_type="self", effect_source=S, animation="cast", threat_drop=0.5, duration=0.0, cast_range=0.0, cooldown=30.0, cost=0.0),
    ab("Regen Field", 8, [0.4, 0.85, 0.85], "heal_over_time", "Bathe an ally in a regenerative nanofield, restoring health every second for 6 seconds.", (16, 24, 32, 40),
       target_type="ally", effect_source=S, damage_scaling="synapse", amount=6.0, tick_interval=1.0, duration=6.0, cast_range=25.0, cooldown=10.0, cost=25.0, animation="cast"),
    ab("Neural Jolt", 8, [0.7, 0.6, 1.0], "debuff", "A jolt to the target's nervous system: it reels, disoriented, for 4 seconds. Any damage snaps it out of it.",
       target_type="enemy", effect_source=S, animation="cast", sleep_duration=4.0, cast_range=20.0, cooldown=30.0, cost=15.0),
    ab("Purge", 10, [0.55, 0.95, 0.75], "cleanse", "Flush poisons and diseases out of an ally (or yourself).",
       target_type="ally", effect_source=S, animation="cast", cleanse_kinds=["poison", "disease"], cast_range=29.2, cooldown=0.0, cost=15.0),
    ab("Adrenal Boost", 12, [0.9, 0.9, 0.4], "buff", "Inject combat stimulants into an ally, boosting their movement speed by 30% for 6 seconds.",
       target_type="ally", effect_source=S, speed_multiplier=1.3, duration=6.0, cast_range=29.2, cooldown=15.0, animation="cast"),
    ab("Sedate", 14, [0.65, 0.55, 0.95], "debuff", "Put a beast or a humanoid under for 20 seconds. Damage wakes it. Machines don't sleep.",
       target_type="enemy", effect_source=S, animation="cast", sleep_duration=20.0, sleep_types=["beast", "humanoid"], cast_time=1.5, cast_range=25.0, cooldown=15.0, cost=20.0),
    ab("Synapse Spike", 16, [0.9, 0.35, 0.6], "damage", "Overload the target's nervous system with one concentrated spike.", (24, 32, 40),
       target_type="enemy", effect_source=S, animation="cast", damage_scaling="synapse", amount=30.0, cast_time=2.0, cast_range=25.0, cooldown=8.0, cost=30.0),
    ab("Resuscitate", 18, [0.95, 0.95, 0.6], "revive", "Restart a fallen ally's heart: they get up with a third of their health. Out of combat.",
       target_type="ally", effect_source=S, animation="cast", amount=33.0, out_of_combat=True, cast_time=6.0, cast_range=25.0, cooldown=0.0, cost=50.0),
    ab("Nanite Swarm", 20, [0.75, 0.85, 0.3], "aoe_damage", "Release a swarm of hungry nanites round your target: everything within 6 m is eaten at.", (28, 36),
       target_type="enemy", effect_source=S, animation="cast", damage_scaling="synapse", amount=10.0, aoe_radius=6.0, aoe_around_self=False, cast_range=25.0, cooldown=10.0, cost=30.0),
    ab("Synthesize Rations", 22, [0.85, 0.75, 0.5], "create_item", "Assemble two ration packs from field nutrients. Out of combat.",
       target_type="self", effect_source=S, animation="cast", item_id="ration_pack", item_count=2, out_of_combat=True, cast_time=3.0, cast_range=0.0, cooldown=0.0, cost=40.0),
    ab("Emergency Protocol", 26, [0.5, 0.75, 1.0], "buff", "Your suit's last-ditch protocol: you take 40% less damage for 8 seconds.",
       target_type="self", effect_source=S, animation="cast", damage_reduction=0.4, duration=8.0, cast_range=0.0, cooldown=120.0, cost=0.0),
    ab("Mass Mend", 30, [0.45, 0.95, 0.55], "chain_heal", "A wide nanite mist that mends you and every ally within 20 m.", (38,),
       target_type="self", effect_source=S, animation="cast", damage_scaling="synapse", amount=25.0, aoe_radius=20.0, cast_time=2.5, cast_range=0.0, cooldown=6.0, cost=40.0),
    ab("Overflow", 36, [0.4, 0.6, 1.0], "restore", "Channel the surplus of your nanite reservoir back into yourself: Energy every second for 6 seconds.",
       target_type="self", effect_source=S, animation="cast", amount=10.0, channel=True, tick_interval=1.0, cast_time=6.0, cast_range=0.0, cooldown=120.0, cost=0.0),
]

OPERATOR = [
    ab("Rail Shot", 1, [1.0, 0.45, 0.25], "damage", "Charge and fire a high-velocity rail slug at extreme range.", (8, 16, 24, 32, 40),
       target_type="enemy", effect_source=M, damage_scaling="precision", amount=26.0, amount_min=16.0, amount_max=36.0, cast_range=41.7, cooldown=4.0, cast_time=1.0, cost=25.0),
    ab("Combat Knife", 2, [0.85, 0.4, 0.35], "damage", "Draw a knife for the enemy that gets too close: a quick slash.", (10, 18, 26, 34),
       target_type="enemy", effect_source=M, animation="melee", damage_scaling="precision", amount=8.0, cast_range=5.0, cooldown=6.0, cost=15.0),
    ab("Hotshot", 4, [0.95, 0.5, 0.15], "damage_over_time", "Tag the target with a superheated tracer round that burns for 6 seconds.", (12, 20, 28, 36),
       target_type="enemy", effect_source=M, damage_scaling="precision", amount=6.0, tick_interval=1.5, duration=6.0, cast_range=33.3, cooldown=8.0, cost=20.0),
    ab("Target Acquired", 6, [0.95, 0.3, 0.3], "buff", "Lock your targeting system on the enemy. Gain +25% critical hit chance for 8 seconds.",
       target_type="self", effect_source=SELF, crit_bonus=0.25, duration=8.0, cast_range=0.0, cooldown=20.0, cost=15.0),
    ab("Mark Target", 6, [1.0, 0.55, 0.3], "debuff", "Paint the target for everyone: it takes 5% more damage from all sources for 30 seconds.",
       target_type="enemy", effect_source=SELF, vulnerability=0.05, debuff_duration=30.0, cast_range=40.0, cooldown=0.0, cost=10.0),
    ab("Tactical Uplink", 6, [1.0, 0.8, 0.35], "buff", "Share your targeting feed with your party: +3% critical strike chance for 30 minutes.",
       target_type="party", effect_source=SELF, crit_bonus=0.03, duration=1800.0, cast_range=0.0, cooldown=0.0, cost=20.0),
    ab("Rimeshot", 8, [0.5, 0.85, 0.95], "damage", "Fire a cryogenic round that deals damage and slows the target by 50% for 4 seconds.", (16, 24, 32, 40),
       target_type="enemy", effect_source=M, damage_scaling="precision", amount=15.0, cast_range=37.5, cooldown=10.0, cost=25.0, slow_amount=0.5, slow_duration=4.0),
    ab("Disruptor Round", 10, [0.45, 0.8, 0.95], "damage", "A round that scrambles whatever the target is doing: it interrupts its cast.",
       target_type="enemy", effect_source=M, damage_scaling="precision", amount=5.0, interrupts=True, cast_range=35.0, cooldown=12.0, cost=15.0),
    ab("Sidewinder", 10, [0.5, 0.75, 1.0], "movement", "Fire and roll: you leap 10 m straight back, out of reach.",
       target_type="self", effect_source=SELF, dash_back=10.0, cast_range=0.0, cooldown=20.0, cost=10.0),
    ab("Flashbang", 12, [0.95, 0.95, 0.75], "debuff", "A blinding, deafening bang: the target is stunned for a second and its cast is broken.",
       target_type="enemy", effect_source=SELF, freeze_duration=1.0, interrupts=True, cast_range=25.0, cooldown=25.0, cost=20.0),
    ab("Holo-Decoy", 14, [0.4, 0.7, 0.95], "escape", "Deploy a holographic decoy that draws enemy attention. All enemies targeting you immediately lose aggro and leave you alone for 15 seconds unless you attack them.",
       target_type="self", effect_source=SELF, aggro_drop=True, duration=15.0, cast_range=0.0, cooldown=30.0),
    ab("Scatter Shot", 16, [0.95, 0.65, 0.35], "aoe_damage", "A spread of buckshot in front of you: everything within 10 m in the cone is knocked back and dazed.", (22, 30, 38),
       target_type="enemy", effect_source=M, damage_scaling="precision", amount=6.0, aoe_around_self=True, cone_angle=60.0, knockback=6.0, cast_range=10.0, cooldown=20.0, cost=20.0),
    ab("Camo Field", 18, [0.55, 0.75, 0.6], "buff", "Bend the light round you: for 20 seconds enemies don't notice you, but you move slower. Out of combat; attacking ends it.",
       target_type="self", effect_source=SELF, stealth=True, speed_multiplier=0.7, out_of_combat=True, duration=20.0, cast_range=0.0, cooldown=30.0, cost=0.0),
    ab("Snare Trap", 20, [0.55, 0.85, 0.85], "trap", "Set a snare at your target's feet: the first enemy to step within 3 m is rooted for 4 seconds.",
       target_type="enemy", effect_source=M, amount=0.0, aoe_radius=3.0, root_duration=4.0, arm_delay=1.0, duration=30.0, cast_range=30.0, cooldown=20.0, cost=15.0),
    ab("Volley", 24, [1.0, 0.55, 0.25], "aoe_damage", "Rain fire on the area round your target for 4 seconds: everything within 6 m is hit every second.", (32, 40),
       target_type="enemy", effect_source=M, damage_scaling="precision", amount=8.0, aoe_radius=6.0, aoe_around_self=False, channel=True, tick_interval=1.0, cast_time=4.0, cast_range=35.0, cooldown=15.0, cost=40.0),
    ab("Adrenal Stim", 28, [1.0, 0.85, 0.4], "buff", "A stim of your own: casts, the global cooldown and your attacks are 20% faster for 12 seconds.",
       target_type="self", effect_source=SELF, haste_bonus=0.2, attack_speed_bonus=0.2, duration=12.0, cast_range=0.0, cooldown=120.0, cost=0.0),
    ab("Overwatch", 36, [1.0, 0.4, 0.25], "buff", "Settle into a perfect firing position: +50% critical hit chance for 10 seconds.",
       target_type="self", effect_source=SELF, crit_bonus=0.5, duration=10.0, cast_range=0.0, cooldown=180.0, cost=0.0),
]

KITS = {"soldier": (SOLDIER, False), "corpsman": (CORPSMAN, True), "operator": (OPERATOR, True)}

# spec abilities that the kit overlapped: they now go beyond it
SPEC_FIX = {
    "Cryo Round": {"amount": 12.0, "slow_amount": 0.55, "slow_duration": 5.0,
                   "description": "A cryogenic round that bites deeper than Rimeshot: damage and a 55% slow for 5 seconds."},
    "Piercing Shot": {"amount": 18.0},
    "Aimed Shot": {"amount": 26.0, "amount_min": 22.0, "amount_max": 30.0},
    "Flash Freeze": {"freeze_duration": 1.5,
                     "description": "Freeze your target solid for 1.5 seconds -- longer than a Flashbang's stun -- so it can't move or attack."},
    "Mending Pulse": {"heal_on_cast": 0.2,
                      "description": "Wrap an ally (or yourself) in a mending nanofield: it heals them at once and absorbs damage, more than a Nanite Ward."},
}
TALENT_RENAMES = {"Second Wind": "Undying Resolve", "Overwatch": "Kill Zone"}
# Starblade's Edge Stance: more damage taken (the ranked kit made the Starblade outlast 3 drones on its rotation)
EDGE_TAKEN = 0.4


# ------------------------------------------------------------------ the rest of the tuning
SOLDIER_AVOIDANCE = {"dodge": 0.02, "block": 0.02, "block_reduction": 0.3}
OPERATOR_HEALTH = 105.0
RUST_VENOM = {"name": "Rust Venom", "kind": "poison", "damage": 1.0, "interval": 2.0, "duration": 6.0}

# ------------------------------------------------------------------ classes.json style and in-place splice

INLINE_KEYS = {"attribute_names"}


def _scalar(v):
    return not isinstance(v, (dict, list))


def _dump(o, ind=0, key=None):
    t = "\t"
    if isinstance(o, list):
        if all(_scalar(x) for x in o):
            return json.dumps(o, ensure_ascii=False)
        inner = (",\n").join(t * (ind + 1) + _dump(x, ind + 1) for x in o)
        return "[\n" + inner + "\n" + t * ind + "]"
    if isinstance(o, dict):
        if o and all(_scalar(v) for v in o.values()) and (all(isinstance(v, (int, float)) and not isinstance(v, bool) for v in o.values()) or key in INLINE_KEYS):
            return json.dumps(o, ensure_ascii=False)
        if not o:
            return "{}"
        inner = (",\n").join(t * (ind + 1) + json.dumps(k, ensure_ascii=False) + ": " + _dump(v, ind + 1, k) for k, v in o.items())
        return "{\n" + inner + "\n" + t * ind + "}"
    return json.dumps(o, ensure_ascii=False)


NL = chr(10)
TAB = chr(9)
def match_close(text, i):
    """Index of the bracket closing the one at text[i], skipping strings."""
    close_c = {"[": "]", "{": "}"}[text[i]]
    depth, j, in_str = 0, i, False
    while j < len(text):
        c = text[j]
        if in_str:
            if c == "\\":
                j += 2
                continue
            if c == '"':
                in_str = False
        elif c == '"':
            in_str = True
        elif c in "[{":
            depth += 1
        elif c in "]}":
            depth -= 1
            if depth == 0:
                return j
        j += 1
    raise ValueError("unbalanced")


def class_region(text, cid):
    i = text.index(NL + TAB + '"%s": {' % cid)
    start = text.index("{", i)
    return start, match_close(text, start)




def write_classes(new):
    path = os.path.join(ROOT, "data", "classes.json")
    orig_text = open(path, encoding="utf-8").read()
    text = orig_text
    ABIL = NL + TAB * 2 + '"abilities": ['
    for cid in ("soldier", "corpsman", "operator"):
        s, e = class_region(text, cid)
        region = text[s:e + 1]
        old_cls = json.loads(region)
        # the class's own abilities
        k = region.index(ABIL)
        a0 = region.index("[", k)
        a1 = match_close(region, a0)
        region = region[:a0] + _dump(new[cid]["abilities"], 2) + region[a1 + 1:]
        # changed top-level numbers
        for key in ("base_health",):
            if new[cid].get(key) != old_cls.get(key):
                tag = NL + TAB * 2 + '"%s": ' % key
                k = region.index(tag)
                k2 = region.index(NL, k + 1)
                region = region[:k] + tag + json.dumps(new[cid][key]) + "," + region[k2:]
        # avoidance (new) just before the abilities
        if "avoidance" in new[cid] and '"avoidance"' not in region:
            k = region.index(ABIL)
            region = region[:k] + NL + TAB * 2 + '"avoidance": ' + json.dumps(new[cid]["avoidance"]) + "," + region[k:]
        # spec abilities that changed
        for sa in new[cid]["spec_abilities"]:
            key = '"ability_name": "%s"' % sa["ability_name"]
            k = region.find(key)
            if k < 0:
                continue
            o0 = region.rindex("{", 0, k)
            o1 = match_close(region, o0)
            old_obj = json.loads(region[o0:o1 + 1])
            if old_obj != sa:
                region = region[:o0] + _dump(sa, 3) + region[o1 + 1:]
        text = text[:s] + region + text[e + 1:]


    assert json.loads(text) == new, "spliced file differs from the kit data"
    open(path, "w", encoding="utf-8", newline="\n").write(text)


def main():
    d = json.load(open(os.path.join(ROOT, "data", "classes.json"), encoding="utf-8"))
    for cid, (kit, regen) in KITS.items():
        d[cid]["abilities"] = [expand(json.loads(json.dumps(a)), regen) for a in kit]
        for a in d[cid]["spec_abilities"]:
            if a["ability_name"] in SPEC_FIX:
                a.update(SPEC_FIX[a["ability_name"]])
    d["soldier"]["avoidance"] = SOLDIER_AVOIDANCE
    d["operator"]["base_health"] = OPERATOR_HEALTH
    write_classes(d)

    t_path = os.path.join(ROOT, "data", "talents.json")
    t = json.load(open(t_path, encoding="utf-8"))
    for e in t["trees"]["starblade"]["stance"]["effects"]:
        if e[0] == "damage_taken_pct":
            e[1] = EDGE_TAKEN
    for tree in t["trees"].values():
        for n in tree.get("nodes", []):
            if n.get("name") in TALENT_RENAMES:
                n["name"] = TALENT_RENAMES[n["name"]]
    open(t_path, "w", encoding="utf-8", newline="\n").write(json.dumps(t, indent="\t", ensure_ascii=False) + "\n")

    e_path = os.path.join(ROOT, "data", "enemy_types.json")
    e = json.load(open(e_path, encoding="utf-8"))
    for k in ("rust_widow", "the_rust_widow"):
        e.get("types", e)[k]["poison"] = RUST_VENOM
    open(e_path, "w", encoding="utf-8", newline="\n").write(json.dumps(e, indent="\t", ensure_ascii=False) + "\n")
    print("class kit written:", {c: len(k[0]) for c, k in KITS.items()})


if __name__ == "__main__":
    main()

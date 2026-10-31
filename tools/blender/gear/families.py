## Gear families (loot with a visual identity): one place for every family's id, name, where it drops and its pieces.
## Read by tools/blender/gear/build_families.py (the worn pieces, both frames), build_family_weapons.py (the weapons and
## the Maw's Last Tooth) and write_family_catalog.py (data/gear_catalog.json families + items).
## A family's pieces: slot -> (catalog id, display name); clothing pieces also name their character part (the clothing
## piece id: <body initial>_<part>); weapons their weapon kind (data/gear_catalog.json weapon_rules: Rifle, Pulse
## Pistol, Blade, Injector) and attach rule.

ARMOR = [("headgear", "head", "headwear"), ("shoulders", "shoulders", "shoulders"), ("chestplate", "torso", "torso"),
         ("gloves", "hands", "hands"), ("legs", "legs", "legs"), ("boots", "feet", "feet"), ("belt", "waist", "waist")]
## catalog slot -> clothing piece suffix -> character region (CharacterGear: region; shoulders / hands / waist overlays)
CATEGORY = {"headgear": "headgear", "shoulders": "shoulders", "chestplate": "chest", "gloves": "gloves", "legs": "legs",
            "boots": "boots", "belt": "belt"}
WEAPONS = [("rifle", "Rifle", "weapon"), ("pistol", "Pulse Pistol", "weapon"), ("melee", "Blade", "melee"),
           ("injector", "Injector", "weapon")]

FAMILIES = {
    "scrap": {
        "name": "Scrap", "levels": [1, 4], "source": "Ashen Reaches drops, levels 1-4",
        "look": "Patched cloth, dull scrap plates, tape and mismatched bolts; no glow.",
        # the old ragged line (build_clothing.py ragged_set) plus a belt and a rifle
        "armor": {"headgear": ("dented_scrap_helmet", "Dented Scrap Helmet", "ragged_head"),
                  "shoulders": ("scrap_pauldrons", "Scrap Pauldrons", "ragged_shoulders"),
                  "chestplate": ("scrap_plate_vest", "Scrap Plate Vest", "ragged_torso"),
                  "gloves": ("taped_scrap_gloves", "Taped Scrap Gloves", "ragged_hands"),
                  "legs": ("taped_leg_guards", "Taped Leg Guards", "ragged_legs"),
                  "boots": ("scrap_sole_boots", "Scrap-Sole Boots", "ragged_feet"),
                  "belt": ("taped_scrap_belt", "Taped Scrap Belt", "scrap_waist")},
        "weapons": {"rifle": ("scrap_pipe_rifle", "Pipe Rifle"), "pistol": ("taped_sidearm", "Taped Sidearm"),
                    "melee": ("rebar_cosh", "Rebar Cosh"), "injector": ("patchwork_injector", "Patchwork Injector")},
    },
    "salvager": {
        "name": "Salvager", "levels": [5, 8], "source": "Ashen Reaches drops, levels 5-8",
        "look": "Brown leather, riveted steel plates, crossed bandolier straps, brass rivets; a goggled leather cap.",
        "armor": {"headgear": ("salvager_goggled_cap", "Salvager's Goggled Cap", "salvager_head"),
                  "shoulders": ("salvager_shoulder_caps", "Riveted Shoulder Caps", "salvager_shoulders"),
                  "chestplate": ("salvager_strapped_jerkin", "Salvager's Strapped Jerkin", "salvager_torso"),
                  "gloves": ("salvager_work_gloves", "Salvager Work Gloves", "salvager_hands"),
                  "legs": ("salvager_riveted_breeches", "Riveted Salvager Breeches", "salvager_legs"),
                  "boots": ("salvager_strap_boots", "Salvager Strap Boots", "salvager_feet"),
                  "belt": ("salvager_pouch_belt", "Salvager's Pouch Belt", "salvager_waist")},
        "weapons": {"rifle": ("salvager_long_rifle", "Salvager Long Rifle"), "pistol": ("salvager_snub_pistol", "Salvager Snub Pistol"),
                    "melee": ("salvager_hook_blade", "Salvager's Hook-Blade"), "injector": ("salvager_field_injector", "Salvager Field Injector")},
    },
    "frontier_guard": {
        "name": "Frontier Guard", "levels": [9, 13], "source": "Ashen Reaches drops, levels 9 and up",
        "look": "Quilted olive padding under scavenged blue-grey security plates with hazard-yellow stripes; a brimmed helm.",
        "armor": {"headgear": ("guard_brimmed_helm", "Frontier Guard Helm", "guard_head"),
                  "shoulders": ("guard_shoulder_plates", "Guard Shoulder Plates", "guard_shoulders"),
                  "chestplate": ("guard_quilted_vest", "Quilted Guard Vest", "guard_torso"),
                  "gloves": ("guard_gauntlets", "Guard Gauntlets", "guard_hands"),
                  "legs": ("guard_padded_leggings", "Padded Guard Leggings", "guard_legs"),
                  "boots": ("guard_patrol_boots", "Guard Patrol Boots", "guard_feet"),
                  "belt": ("guard_duty_belt", "Guard Duty Belt", "guard_waist")},
        "weapons": {"rifle": ("guard_service_rifle", "Guard Service Rifle"), "pistol": ("guard_sidearm", "Guard Sidearm"),
                    "melee": ("guard_shock_baton", "Guard Shock Baton"), "injector": ("guard_med_injector", "Guard Med-Injector")},
    },
    "cinder_rat": {
        "name": "Cinder Rat", "levels": [1, 40], "source": "Cinder Rats and Vex Harrow (any level)",
        "look": "Charred black scrap with orange war stripes, rust-red rags, spikes everywhere, ember-glowing seams.",
        "armor": {"headgear": ("cinder_crest_helm", "Cinder Crest Helm", "cinder_head"),
                  "shoulders": ("cinder_spiked_pauldrons", "Spiked Cinder Pauldrons", "cinder_shoulders"),
                  "chestplate": ("cinder_war_vest", "War-Striped Scrap Vest", "cinder_torso"),
                  "gloves": ("cinder_knuckle_gloves", "Cinder Knuckle Gloves", "cinder_hands"),
                  "legs": ("cinder_striped_leggings", "Striped Scrap Leggings", "cinder_legs"),
                  "boots": ("cinder_stomp_boots", "Cinder Stomp Boots", "cinder_feet"),
                  "belt": ("cinder_trophy_belt", "Cinder Rat Trophy Belt", "cinder_waist")},
        "weapons": {"rifle": ("cinder_scattergun", "Cinder Scattergun"), "pistol": ("cinder_popper", "Cinder Popper"),
                    "melee": ("cinder_cleaver", "Cinder Cleaver"), "injector": ("cinder_stim_spike", "Cinder Stim-Spike Injector")},
    },
    "kessler_containment": {
        "name": "Kessler Containment", "levels": [12, 14], "source": "The Underdeep: Containment Warden K-7",
        "look": "Sleek pale-grey security armour, smooth panels, amber stripes and glowing amber lines; a full visor helm.",
        "armor": {"headgear": ("kessler_visor_helm", "Containment Visor Helm", "kessler_head"),
                  "shoulders": ("kessler_pauldrons", "Containment Pauldrons", "kessler_shoulders"),
                  "chestplate": ("kessler_cuirass", "Containment Cuirass", "kessler_torso"),
                  "gloves": ("kessler_gauntlets", "Containment Gauntlets", "kessler_hands"),
                  "legs": ("kessler_greaves", "Containment Greaves", "kessler_legs"),
                  "boots": ("kessler_treads", "Containment Treads", "kessler_feet"),
                  "belt": ("kessler_seal_belt", "Containment Seal Belt", "kessler_waist")},
        "weapons": {"rifle": ("kessler_lockdown_rifle", "Lockdown Rifle"), "pistol": ("kessler_pistol", "Containment Pistol"),
                    "melee": ("kessler_blade", "Containment Blade"), "injector": ("kessler_injector", "Containment Injector")},
    },
    "brood_chitin": {
        "name": "Brood-Chitin", "levels": [12, 14], "source": "The Underdeep: the Brood Matron and The Maw",
        "look": "Overlapping purple-black chitin plates, amber resin joins, faint green bioluminescent seams; a horned crown.",
        "armor": {"headgear": ("chitin_crown", "Chitin Crown", "chitin_head"),
                  "shoulders": ("chitin_mantle", "Chitin Mantle", "chitin_shoulders"),
                  "chestplate": ("chitin_carapace", "Brood-Chitin Carapace", "chitin_torso"),
                  "gloves": ("chitin_grips", "Chitin Grips", "chitin_hands"),
                  "legs": ("chitin_leg_plates", "Chitin Leg Plates", "chitin_legs"),
                  "boots": ("chitin_hide_boots", "Hatchling-Hide Boots", "chitin_feet"),
                  "belt": ("chitin_resin_girdle", "Resin-Bound Girdle", "chitin_waist")},
        "weapons": {"rifle": ("chitin_spine_rifle", "Spinemaw Rifle"), "pistol": ("chitin_spine_pistol", "Spinemaw Pulse Pistol"),
                    "melee": ("chitin_cleaver", "Chitin Cleaver"), "injector": ("chitin_eggsac_injector", "Egg-Sac Injector")},
    },
}

TRINKET = ("maws_last_tooth", "The Maw's Last Tooth")

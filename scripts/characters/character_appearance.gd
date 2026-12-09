class_name CharacterAppearance
extends Resource
## How a character looks (the character creator's output): body type, a part per slot (CharacterParts ids: a bald face
## type, hair, facial hair, brows, scar, eyewear, face paint, piercing, headwear, then the outfit -- a player's is the base
## layer, the undersuit and boots, since clothing is gear; NPC looks wear the packs' outfits), tints (the alpha is
## how strongly a tint replaces a part's own colours; 0 = as made -- or, for facial hair and brows, "the hair colour").
## Every character has its frame's one neutral body (no body sliders). Saved with the character as a plain dictionary
## (to_dict / from_dict) so it can move to an online store (Nakama) unchanged; CharacterBuilder turns it into a model.
## from_dict also reads the looks saved before heads were split into pieces (an old outfit head id -> its pieces), and
## drops the height / build / muscle / body fat a look saved while the creator had body sliders (SLIDER_KEYS).
## NPC looks also carry accessories: their own rigid pieces (part class "npc_gear", slot "accessory": headsets, belts,
## slung rifles, packs...), each skinned to one humanoid bone; players never have any (saved only when there are some).

const SKIN_TONES: Array[Color] = [Color(1.0, 0.86, 0.74), Color(0.96, 0.78, 0.62), Color(0.87, 0.66, 0.5), Color(0.74, 0.53, 0.38),
	Color(0.58, 0.4, 0.28), Color(0.42, 0.28, 0.19), Color(0.3, 0.2, 0.14)]
const HAIR_COLORS: Array[Color] = [Color(0.08, 0.07, 0.06), Color(0.28, 0.18, 0.1), Color(0.5, 0.33, 0.18), Color(0.86, 0.72, 0.45),
	Color(0.62, 0.25, 0.12), Color(0.75, 0.75, 0.74), Color(0.2, 0.55, 0.65), Color(0.75, 0.2, 0.45)]
## HAIR_COLORS' first NATURAL_HAIR are natural (black, browns, blonde, auburn, grey); the rest are dyes (teal, pink).
const NATURAL_HAIR := 6


## A hair colour for a generated person: natural, or a dye `dyed` of the time (Outpost-42's crowd 0.15; Ashfall 0).
static func pick_hair(rng: RandomNumberGenerator, dyed := 0.0) -> Color:
	if dyed > 0.0 and rng.randf() < dyed:
		return HAIR_COLORS[NATURAL_HAIR + rng.randi() % (HAIR_COLORS.size() - NATURAL_HAIR)]
	return HAIR_COLORS[rng.randi() % NATURAL_HAIR]


static func is_dyed(c: Color) -> bool:
	for i in range(NATURAL_HAIR, HAIR_COLORS.size()):
		if c.is_equal_approx(HAIR_COLORS[i]):
			return true
	return false


## Dark brown, hazel, amber, green, blue, grey, ice, red (implants glow in the eye colour).
const EYE_COLORS: Array[Color] = [Color(0.16, 0.1, 0.06), Color(0.42, 0.3, 0.12), Color(0.75, 0.5, 0.12), Color(0.2, 0.45, 0.2),
	Color(0.18, 0.38, 0.7), Color(0.45, 0.5, 0.52), Color(0.55, 0.85, 0.95), Color(0.75, 0.12, 0.1)]
## Frontier outfit swatches (rust, olive, slate, sand, teal, signal orange, charcoal, off-white).
const OUTFIT_COLORS: Array[Color] = [Color(0.55, 0.27, 0.15), Color(0.35, 0.4, 0.22), Color(0.3, 0.36, 0.42), Color(0.72, 0.62, 0.45),
	Color(0.15, 0.45, 0.45), Color(0.92, 0.45, 0.12), Color(0.16, 0.16, 0.17), Color(0.85, 0.84, 0.8)]
const COLOR_FIELDS: Array[String] = ["skin_tone", "hair_color", "facial_hair_color", "brow_color", "eye_color", "outfit_primary",
	"outfit_secondary", "outfit_accent"]
## The body sliders a look could carry once (dropped on load: every body is its frame's neutral one).
const SLIDER_KEYS: Array[String] = ["height", "build", "muscle", "body_fat"]

@export var body_type := "masculine"
## A bald face type (required).
@export var head := ""
## "" = bald.
@export var hair := ""
@export var facial_hair := ""
@export var brows := ""
@export var scar := ""
@export var eyewear := ""
@export var face_paint := ""
@export var piercing := ""
## A hat / helmet of the packs: NPC looks only (roster); players wear Headgear items instead.
@export var headwear := ""
@export var torso := ""
@export var legs := ""
@export var feet := ""
## Optional (only some outfits have a back part); "" = none.
@export var back := ""
## Gear overlays (pauldrons, gloves, belts): always "" in a look; gear fills them (CharacterGear).
@export var shoulders := ""
@export var hands := ""
@export var waist := ""
## NPC looks only: accessory part ids (slot "accessory"), shown as well as every slot's part.
@export var accessories: Array[String] = []
## Alpha 0 keeps the part's own skin / hair / eye colour.
@export var skin_tone := Color(1, 1, 1, 0)
@export var hair_color := Color(1, 1, 1, 0)
## Alpha 0 = the hair colour.
@export var facial_hair_color := Color(1, 1, 1, 0)
## Alpha 0 = the hair colour.
@export var brow_color := Color(1, 1, 1, 0)
@export var eye_color := Color(1, 1, 1, 0)
## The starter outfit colours (players: the creator's choice tints the class starter set's Cloth_Primary /
## Cloth_Secondary; NPC looks: the pack outfit's first two colours).
@export var outfit_primary := Color(1, 1, 1, 0)
@export var outfit_secondary := Color(1, 1, 1, 0)
@export var outfit_accent := Color(1, 1, 1, 0)


## A body type's default player look: its template outfit's face, hair and brows, the base layer, own colours.
static func default_for(body: String) -> CharacterAppearance:
	return from_outfit(body, CharacterParts.template_outfit(body), false).dress_base()


## A player look: the base layer (undersuit, basic boots) in the body slots, no back part -- clothing is gear now -- and
## no NPC accessories. Also migrates a look saved when the creator offered outfits. Returns itself.
func dress_base() -> CharacterAppearance:
	for slot in CharacterParts.BASE_SLOTS:
		set(slot, CharacterParts.base_part(body_type, slot))
	back = ""
	shoulders = ""
	hands = ""
	waist = ""
	accessories.clear()
	return self


## A whole outfit of the packs as an appearance (NPCs, tests): every outfit slot from `outfit`, its head split into
## pieces (face, hair, brows, facial hair, headwear). `with_back`: its back part too.
static func from_outfit(body: String, outfit: String, with_back := true) -> CharacterAppearance:
	var a := CharacterAppearance.new()
	a.body_type = body
	for slot in CharacterParts.OUTFIT_SLOTS:
		if slot != "back" or with_back:
			a.set(slot, CharacterParts.outfit_part(body, outfit, slot))
	a.apply_legacy_head(CharacterParts.outfit_head(body, outfit))
	if a.head == "":                            # (an outfit without a head of its own -- v7's pack outfits: the default face)
		a.apply_legacy_head(CharacterParts.outfit_head(body, CharacterParts.template_outfit(body)))
	return a


## Sets the head pieces an old whole outfit head maps onto (CharacterParts.legacy_head); no-op for an unknown id.
func apply_legacy_head(old_id: String) -> void:
	var m := CharacterParts.legacy_head(old_id)
	for k in m:
		set(k, String(m[k]))


## Changes the face type, refitting every face-fitted piece (beards, brows, scars, ...) to it.
func set_face(face: String) -> void:
	head = face
	for slot in CharacterParts.FACE_SLOTS:
		set(slot, CharacterParts.fit(String(get(slot)), face))


## A random look from the parts in `classes` (the creator's Randomize: "player" only): any body type and face, hair
## (sometimes bald), facial hair on most Frame A faces, brows, now and then a scar / eyewear / paint / piercing (and
## headwear, for NPC classes), the outfit (back: half the time), swatch colours, outfit tints half the time.
static func random(rng: RandomNumberGenerator, classes: Array = ["player"]) -> CharacterAppearance:
	var a := CharacterAppearance.new()
	var bodies := CharacterParts.body_types()
	a.body_type = String(bodies[rng.randi() % bodies.size()])
	var pick := func(slot: String, chance: float) -> String:
		var opts := CharacterParts.parts_for(a.body_type, slot, classes, a.head)
		return opts[rng.randi() % opts.size()] if not opts.is_empty() and rng.randf() < chance else ""
	a.head = pick.call("head", 1.0)
	a.hair = pick.call("hair", 0.92)
	a.facial_hair = pick.call("facial_hair", 0.6)
	a.brows = pick.call("brows", 0.97)
	a.scar = pick.call("scar", 0.2)
	a.eyewear = pick.call("eyewear", 0.1)
	a.face_paint = pick.call("face_paint", 0.15)
	a.piercing = pick.call("piercing", 0.25)
	a.headwear = pick.call("headwear", 0.1)
	if classes.has("npc_only"):                 # NPC looks wear pack outfits; players the base layer
		for slot in CharacterParts.OUTFIT_SLOTS:
			a.set(slot, pick.call(slot, 0.5 if slot == "back" else 1.0))
	else:
		a.dress_base()
	a.skin_tone = SKIN_TONES[rng.randi() % SKIN_TONES.size()]
	a.hair_color = HAIR_COLORS[rng.randi() % HAIR_COLORS.size()]
	a.facial_hair_color = HAIR_COLORS[rng.randi() % HAIR_COLORS.size()] if rng.randf() < 0.2 else Color(1, 1, 1, 0)
	a.brow_color = HAIR_COLORS[rng.randi() % HAIR_COLORS.size()] if rng.randf() < 0.1 else Color(1, 1, 1, 0)
	a.eye_color = EYE_COLORS[rng.randi() % EYE_COLORS.size()]
	for k in ["outfit_primary", "outfit_secondary", "outfit_accent"]:
		var c: Color = OUTFIT_COLORS[rng.randi() % OUTFIT_COLORS.size()]
		c.a = 0.85 if rng.randf() < 0.5 else 0.0
		a.set(k, c)
	return a


## Every part exists, belongs to the body type, the right slot and (face-fitted pieces) the face, and its class is in
## `classes` (players: "player").
func is_valid(classes: Array = ["player"]) -> bool:
	for slot in CharacterParts.SLOTS:
		var id := String(get(slot))
		if id == "":
			if slot in CharacterParts.REQUIRED_SLOTS:
				return false
			continue
		var p := CharacterParts.part(id)
		if p.is_empty() or p.body != body_type or p.slot != slot or not (classes.has(p.class) or p.class == "base"):
			return false
		if p.has("face") and String(p.face) != head:
			return false
	for id in accessories:
		var p := CharacterParts.part(id)
		if p.is_empty() or p.body != body_type or p.slot != "accessory" or not classes.has(p.class):
			return false
	return true


func part_ids() -> Array[String]:
	var out: Array[String] = []
	for slot in CharacterParts.SLOTS:
		if String(get(slot)) != "":
			out.append(String(get(slot)))
	out.append_array(accessories)
	return out


func to_dict() -> Dictionary:
	var d := {"body_type": body_type}
	for slot in CharacterParts.SLOTS:
		d[slot] = String(get(slot))
	for k in COLOR_FIELDS:
		var c: Color = get(k)
		d[k] = [c.r, c.g, c.b, c.a]
	if not accessories.is_empty():
		d["accessories"] = accessories.duplicate()
	return d


static func from_dict(d: Dictionary) -> CharacterAppearance:
	var a := CharacterAppearance.new()
	a.body_type = String(d.get("body_type", "masculine"))
	for slot in CharacterParts.SLOTS:
		a.set(slot, CharacterParts.migrated(String(d.get(slot, ""))))
	if not CharacterParts.has_part(a.head) and not CharacterParts.legacy_head(a.head).is_empty():
		var m := CharacterParts.legacy_head(a.head)          # saved before heads were split into pieces
		for k in m:
			if k == "head" or String(d.get(k, "")) == "":
				a.set(k, String(m[k]))
	for k in COLOR_FIELDS:
		var c: Array = d.get(k, [1, 1, 1, 0])
		a.set(k, Color(c[0], c[1], c[2], c[3] if c.size() > 3 else 1.0))
	for id: Variant in d.get("accessories", []):
		a.accessories.append(CharacterParts.migrated(String(id)))
	return a                                   # (any saved SLIDER_KEYS are dropped: the neutral body)


func equals(other: CharacterAppearance) -> bool:
	return other != null and to_dict() == other.to_dict()

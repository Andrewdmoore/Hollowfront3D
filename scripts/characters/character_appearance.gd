class_name CharacterAppearance
extends Resource
## How a character looks (the character creator's output): body type, a part per slot (CharacterParts ids), skin tone,
## hair colour and three outfit tints (the alpha is how strongly the tint replaces a part's own colours; 0 = as made).
## Saved with the character as a plain dictionary (to_dict / from_dict) so it can move to an online store (Nakama)
## unchanged; CharacterBuilder turns it into a model.

const SKIN_TONES: Array[Color] = [Color(1.0, 0.86, 0.74), Color(0.96, 0.78, 0.62), Color(0.87, 0.66, 0.5), Color(0.74, 0.53, 0.38),
	Color(0.58, 0.4, 0.28), Color(0.42, 0.28, 0.19), Color(0.3, 0.2, 0.14)]
const HAIR_COLORS: Array[Color] = [Color(0.08, 0.07, 0.06), Color(0.28, 0.18, 0.1), Color(0.5, 0.33, 0.18), Color(0.86, 0.72, 0.45),
	Color(0.62, 0.25, 0.12), Color(0.75, 0.75, 0.74), Color(0.2, 0.55, 0.65), Color(0.75, 0.2, 0.45)]
## Frontier outfit swatches (rust, olive, slate, sand, teal, signal orange, charcoal, off-white).
const OUTFIT_COLORS: Array[Color] = [Color(0.55, 0.27, 0.15), Color(0.35, 0.4, 0.22), Color(0.3, 0.36, 0.42), Color(0.72, 0.62, 0.45),
	Color(0.15, 0.45, 0.45), Color(0.92, 0.45, 0.12), Color(0.16, 0.16, 0.17), Color(0.85, 0.84, 0.8)]

@export var body_type := "masculine"
@export var head := ""
@export var torso := ""
@export var legs := ""
@export var feet := ""
## Optional (only some outfits have a back part); "" = none.
@export var back := ""
## Alpha 0 keeps the part's own skin / hair colour.
@export var skin_tone := Color(1, 1, 1, 0)
@export var hair_color := Color(1, 1, 1, 0)
@export var outfit_primary := Color(1, 1, 1, 0)
@export var outfit_secondary := Color(1, 1, 1, 0)
@export var outfit_accent := Color(1, 1, 1, 0)


## A body type's default look: its template outfit, own colours.
static func default_for(body: String) -> CharacterAppearance:
	var a := CharacterAppearance.new()
	a.body_type = body
	var outfit := CharacterParts.template_outfit(body)
	for slot in CharacterParts.REQUIRED_SLOTS:
		a.set(slot, CharacterParts.outfit_part(body, outfit, slot))
	return a


## A whole outfit of the packs as an appearance (NPCs, tests): every slot from `outfit`.
static func from_outfit(body: String, outfit: String) -> CharacterAppearance:
	var a := CharacterAppearance.new()
	a.body_type = body
	for slot in CharacterParts.SLOTS:
		a.set(slot, CharacterParts.outfit_part(body, outfit, slot))
	return a


## A random look from the parts in `classes` (the creator's Randomize: "player" only): any body type, a random part per
## slot (back: half the time, when there is one), swatch colours, outfit tints half the time.
static func random(rng: RandomNumberGenerator, classes: Array = ["player"]) -> CharacterAppearance:
	var a := CharacterAppearance.new()
	var bodies := CharacterParts.body_types()
	a.body_type = String(bodies[rng.randi() % bodies.size()])
	for slot in CharacterParts.SLOTS:
		var opts := CharacterParts.parts_for(a.body_type, slot, classes)
		if slot == "back" and (opts.is_empty() or rng.randf() < 0.5):
			a.back = ""
			continue
		a.set(slot, opts[rng.randi() % opts.size()] if not opts.is_empty() else "")
	a.skin_tone = SKIN_TONES[rng.randi() % SKIN_TONES.size()]
	a.hair_color = HAIR_COLORS[rng.randi() % HAIR_COLORS.size()]
	for k in ["outfit_primary", "outfit_secondary", "outfit_accent"]:
		var c: Color = OUTFIT_COLORS[rng.randi() % OUTFIT_COLORS.size()]
		c.a = 0.85 if rng.randf() < 0.5 else 0.0
		a.set(k, c)
	return a


## Every part exists, belongs to the body type and the right slot, and its class is in `classes` (players: "player").
func is_valid(classes: Array = ["player"]) -> bool:
	for slot in CharacterParts.SLOTS:
		var id := String(get(slot))
		if id == "":
			if slot in CharacterParts.REQUIRED_SLOTS:
				return false
			continue
		var p := CharacterParts.part(id)
		if p.is_empty() or p.body != body_type or p.slot != slot or not classes.has(p.class):
			return false
	return true


func part_ids() -> Array[String]:
	var out: Array[String] = []
	for slot in CharacterParts.SLOTS:
		if String(get(slot)) != "":
			out.append(String(get(slot)))
	return out


func to_dict() -> Dictionary:
	var d := {"body_type": body_type}
	for slot in CharacterParts.SLOTS:
		d[slot] = String(get(slot))
	for k in ["skin_tone", "hair_color", "outfit_primary", "outfit_secondary", "outfit_accent"]:
		var c: Color = get(k)
		d[k] = [c.r, c.g, c.b, c.a]
	return d


static func from_dict(d: Dictionary) -> CharacterAppearance:
	var a := CharacterAppearance.new()
	a.body_type = String(d.get("body_type", "masculine"))
	for slot in CharacterParts.SLOTS:
		a.set(slot, String(d.get(slot, "")))
	for k in ["skin_tone", "hair_color", "outfit_primary", "outfit_secondary", "outfit_accent"]:
		var c: Array = d.get(k, [1, 1, 1, 0])
		a.set(k, Color(c[0], c[1], c[2], c[3] if c.size() > 3 else 1.0))
	return a


func equals(other: CharacterAppearance) -> bool:
	return other != null and to_dict() == other.to_dict()

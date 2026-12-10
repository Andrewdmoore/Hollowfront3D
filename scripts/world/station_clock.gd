class_name StationClock
extends RefCounted
## Outpost-42's day (docs/OUTPOST42.md "A living city"): a station day of CYCLE real seconds, from the system clock
## (the same for every character), so the city has its hours -- morning commuters on the spokes and boulevards, busy
## markets at midday, the Leisure deck's nightlife after dark, quiet residential streets at night.
## Phases: morning 6-10, day 10-17, evening 17-22, night 22-6. Tests pin the hour (pin()).

## One station day, in real seconds (48 minutes).
const CYCLE := 2880.0
const PHASES := {"morning": [6.0, 10.0], "day": [10.0, 17.0], "evening": [17.0, 22.0]}
## Walkers per route by phase and district (O42People: CROWD_PER_ROUTE is the "day" Commerce value).
const CROWD := {
	"morning": {"Boulevards": 3, "Ring": 3, "Residential": 2, "Commerce": 1, "Leisure": 1, "Civic": 2, "_": 2},
	"day": {"Commerce": 3, "Boulevards": 2, "Ring": 2, "Civic": 2, "Leisure": 1, "Residential": 1, "_": 2},
	"evening": {"Leisure": 3, "Commerce": 2, "Ring": 2, "Boulevards": 2, "Residential": 2, "_": 2},
	"night": {"Leisure": 3, "Ring": 1, "Boulevards": 1, "Commerce": 1, "Residential": 1, "Civic": 1, "_": 1},
}
## Share of seats with someone on them, by phase: the bars and the lounge fill at night.
const NIGHTLIFE_SITTERS := {"morning": 0.12, "day": 0.2, "evening": 0.35, "night": 0.5}

static var _pinned := -1.0


## The station hour now, 0..24.
static func hour() -> float:
	if _pinned >= 0.0:
		return _pinned
	return fmod(Time.get_unix_time_from_system(), CYCLE) / CYCLE * 24.0


## Pins the clock at `h` (tests, screenshots); -1 lets it run again.
static func pin(h: float) -> void:
	_pinned = h


static func phase() -> String:
	var h := hour()
	for p: String in PHASES:
		if h >= float(PHASES[p][0]) and h < float(PHASES[p][1]):
			return p
	return "night"


## Whether a "when" (any / morning / day / evening / night, or several with "|") holds now.
static func is_now(when: String) -> bool:
	return when == "" or when == "any" or phase() in when.split("|")


## "07:40" for the HUD and the boards.
static func label() -> String:
	var h := hour()
	return "%02d:%02d" % [int(h), int(fmod(h, 1.0) * 60.0)]


## The city chunk's district (the CROWD keys) from its chunk name.
static func district(chunk: String) -> String:
	for k in ["Boulevards", "Residential", "Commerce", "Leisure", "Civic", "Ring"]:
		if chunk.contains(k):
			return k
	return "_"


## How many walkers a route of `chunk` gets now.
static func crowd_per_route(chunk: String) -> int:
	var t: Dictionary = CROWD[phase()]
	return int(t.get(district(chunk), t["_"]))


static func sitters(chunk: String) -> float:
	var s: float = NIGHTLIFE_SITTERS[phase()]
	return s if district(chunk) == "Leisure" else minf(s, 0.25)

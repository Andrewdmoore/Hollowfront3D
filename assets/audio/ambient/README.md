# Ambient sound

Optional loops the game plays when they are here (it runs fine without them; `[atmosphere]` / `[o42_audio]` print the
missing ones):

Ashfall Station and the Reaches (`scripts/fx/atmosphere.gd`): `wind_outside.ogg`, `station_hum.ogg`,
`campfire_crackle.ogg`, `pool_water.ogg`, `cave_ambience.ogg`, `ruin_interior.ogg`.

Outpost-42 (`scripts/world/o42_audio.gd`):

- `o42_crowd.ogg`: the crowd's murmur, everywhere in the city (a synthesized murmur plays until it's here).
- `o42_hum.ogg`: the station's air handlers (a synthesized hum stands in).
- `o42_announcements.ogg`: the public address, played every couple of minutes.
- `o42_tram.ogg`: the maglev's hum and whoosh, positional on each train.
- `o42_bar_music.ogg`: The Event Horizon's music, from its stage (the Music bus).
- `o42_underdecks.ogg`: drips and steam in the Underdecks (the Steamworks).

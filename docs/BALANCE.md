# Balance

## The Underdeep (level 13-14 dungeon)

Tuned (2026-10-31) for a party of five at level 13 in questing gear: Field-Tested pieces and a Reclaimed weapon, the
gear `/party` companions get (`scripts/world/companion.gd` `_make_gear`) and roughly what questing to 13 leaves you
wearing. The instance is sized for the party (`scripts/world/underdeep.gd`: per member past the first, +100% health
and +25% damage; five = x5 / x2) and re-sized whenever the party changes inside (`sync_scaling`): idle mobs at once
(a wounded one stays as wounded), mobs in a fight once they're out, a boss only before its pull.

| Pull | Target | Measured (`tools/verify_party.gd`) | Before this pass |
|---|---|---|---|
| Trash pack (five Skitters) | 25-45 s | 27-48 s | ~16 s |
| Elite's pack (Spitter Mother + Spitter) | 45-75 s | 45-55 s | ~10 s |
| Containment Warden K-7 | 3-4 min | 205-227 s | ~45 s |
| Brood Matron | 3-4 min | 182-207 s | ~64 s |
| The Maw | 4-6 min | 249-357 s | ~99 s |

"Before" is with the party correctly sized at entry. Entering solo and then summoning the party left the instance
sized for one (4.2x less health): faster still. Every mechanic now fires several times a kill: K-7 ~7 sweeps,
~7 lockdowns, ~6 purges; the Matron ~8 egg waves (she lays fresh sacs when too few are left), ~5 tunnels; The Maw
5-8 roars with pillars shattering, the 50% ceiling and the 25% enrage. The healer heals 1.2-6x the tank's health
over a kill: the pulls need the tank and the healer.

Alone at 13-14 the bosses are sized for a long fight: ~2-3.5 min at a level-13 damage dealer's ~55 dps
(`tools/verify_underdeep.gd` `_sizing`). That's a sizing check, not a played solo kill.

### How the tests hold it

- `tools/verify_party.gd`: each boss is killed three times (a fresh instance each round); the median kill must land
  in its window and pass the rest (mechanic minimums, no wipe, tank holding it, the healer needed). The trash and
  elite pulls are timed once. Every window allows `TOLERANCE` (15%) either side: an AI party's pull varies by about
  a fifth from run to run. The tuning aims at the middle of each window, not the edges.
- `tools/verify_underdeep.gd`: each boss's (and the two timed packs') party health over the party dps measured by
  verify_party (`PARTY_DPS`) lands in its window, and the solo sizing in `SOLO_TIME`, so a data edit that breaks the
  targets fails without a 50-minute run. It also checks the re-sizing as the party changes (solo -> five -> solo, a
  boss mid-fight untouched).

### Known issues (to improve later)

- **AI roar dodging is the companions' weakest skill.** On The Maw they get caught by the Devouring Roar up to
  about a third of the time they had to hide, mostly during the enraged back-to-back pairs through the rockfall.
  verify_party allows two in five (`roar_hits * 5 <= roars * members * 2`). A person hides better.
- **The Maw lets two of the five go down** (`MAX_DOWN`); the other bosses allow one. Its kill time also varies the
  most (~250-360 s), because a death or two slows the rest of the fight.
- **An elite's pull may cost one companion** (the Spitter Mother's acid rain); a trash pull may not.
- The roar was softened for this (70% of health, was 85%; its warning is never shorter than 4.2 s, enraged or not)
  and the Maw's mechanic multipliers lowered when its base damage went up. Better roar dodging would let these go
  back toward the original intent.
- Packs 1 and 2 sit against K-7's hall. Companions now keep out of a waiting boss's room (no paths, dodges or
  dashes into it; catching up beside you if the only way round runs through it), but those pulls are still messier
  than the open ones, so they aren't the ones timed.

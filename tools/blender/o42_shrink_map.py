## Outpost-42's second pull-in (docs/OUTPOST42.md "Shrink pass"): the planar map S from the compact layout (after
## outpost42_compact.py) to the shrunk one, heights untouched. exec'd by outpost42_shrink.py (which applies it) and by
## outpost42_polish.py (which composes it into the compact warp W when scene["o42_shrink"] is set, so the stairs pass
## lays every flight where the shrunk city has its landings).
##   the Concourse (r < 58)          to CON2: the open plaza is where the room is
##   the building lots               barely (LOT2): the compact pass already took them to 30 % -- squeezing them again
##                                   (a first try at 55 %) crushed the shops round their full-size counters and doors
##   the arc streets                 to STREET2 of their width
##   the ring                        to RING2 of its width
##   the outer modules               pulled in with the ring and compressed along their axis (MOD2: the Docks 65 %,
##                                   the Leisure Deck 62 %, the Spire and Homestead 80 %), across at the ring's own
##                                   squeeze (ACROSS2); the views beyond slid in by the same amount
## Tangentially everything scales with its new radius (S2(r) / r), as the compact pass did -- except round the doorways:
## the shrink applies S (below), which holds them. The Docks to the lounge: 439 m of navmesh path -> 339 m (68 s at a run).
import math

CON2 = 0.75
LOT2 = 0.9
STREET2 = 0.8
RING2 = 0.75
## (compact radius where a stretch starts, its factor): the bands of outpost42_compact.py's SEGS, in compact metres
SEGS2 = [(0.0, CON2), (58.4, 0.8), (61.9, LOT2), (72.1, STREET2), (78.7, LOT2), (93.7, STREET2), (101.4, LOT2),
         (115.8, STREET2), (122.95, LOT2), (132.85, 0.75), (135.85, RING2), (150.85, 1.0)]
RING_OUT = 150.85                        # the ring's outer edge (compact)
## the modules in compact metres: axis angle, half width, where they end, factor along beyond the ring
MOD2 = {"N": (90.0, 64.1, 246.05, 0.65), "S": (270.0, 68.8, 246.05, 0.62), "E": (0.0, 44.8, 242.0, 0.80),
        "W": (180.0, 47.1, 230.75, 0.80)}
MOD_START = 134.85                       # (compact f(288): where the compact pass began treating a module as one)
MOD_MARGIN = 2.0


def g2(r):
    """The central city's radius map (compact -> shrunk)."""
    out = 0.0
    for i, (r0, k) in enumerate(SEGS2):
        r1 = SEGS2[i + 1][0] if i + 1 < len(SEGS2) else 1e9
        if r <= r0:
            break
        out += (min(r, r1) - r0) * k
    return out


R_OUT_S = g2(RING_OUT)
ACROSS2 = R_OUT_S / RING_OUT


MOD_BLEND = 6.0          # m: a module's straight map hands over to the radial one over this (no seam to tear at)


def _smooth(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3.0 - 2.0 * t)


def S2(x, y):
    """Compact plan position -> shrunk plan position."""
    r = math.hypot(x, y)
    if r < 1e-6:
        return (0.0, 0.0)
    k = g2(r) / r
    rx, ry = x * k, y * k
    for _k, (deg, half, end, along_k) in MOD2.items():
        a = math.radians(deg)
        ax, ay = math.cos(a), math.sin(a)
        along = x * ax + y * ay
        across = -x * ay + y * ax
        w = _smooth((along - MOD_START + MOD_BLEND) / MOD_BLEND) * _smooth((half + MOD_MARGIN + MOD_BLEND - abs(across)) / MOD_BLEND)
        if w <= 0.0:
            continue
        if along <= RING_OUT:
            al = g2(along)
        elif along <= end:
            al = R_OUT_S + (along - RING_OUT) * along_k
        else:
            al = R_OUT_S + (end - RING_OUT) * along_k + (along - end)
        ac = across * ACROSS2
        mx, my = al * ax - ac * ay, al * ay + ac * ax
        return (rx + (mx - rx) * w, ry + (my - ry) * w)
    return (rx, ry)


## The anchored map S (what the shrink applies): first a stretch ACROSS every doorway and narrow way of the compact city
## (o42_shrink_anchors.json, from o42_shrink_anchors.py), then S2. S2 squeezes a way by k along its across-direction n;
## the stretch widens it by 1 / k first -- within its half width plus ANCHOR_HOLD of its middle (the opening, its jambs
## and whatever stands in it end up their own size) -- and takes that back over the next 2.5 x as far either side (at
## least ANCHOR_BLEND m). Along the way (through a wall's depth, down an alley) it holds for ANCHOR_DEPTH m and fades
## over ANCHOR_FADE m (and its weight in the average fades over as far beyond its blend). The finder casts along four directions: each direction's anchors make one stretch along that
## fixed axis (overlapping anchors averaged), and the four are applied one after the other. Each is fold-free (its
## Jacobian is 1 + dc/ds, and dc/ds stays above -1: the fade along the way is a shear, which keeps areas), so all of S
## is: a first try that added the four in one go sheared them into each other and turned floors upside down in a ring
## gate -- the navmesh won't stand on a floor facing down. Away from the ways S is S2: the path is as short (335 m).
import json as _json, os as _os
ANCHOR_HOLD = 0.4
ANCHOR_BLEND = 2.0
ANCHOR_DEPTH = 2.5
ANCHOR_FADE = 3.0
ANCHOR_MIN_W = 0.8
_CELL = 6.0
_AXES = [(1.0, 0.0), (0.7071068, 0.7071068), (0.0, 1.0), (-0.7071068, 0.7071068)]
_STEPS = [{} for _ in _AXES]          # per axis: a grid of (ax, ay, h, b, e)
_here = globals().get("HERE") or _os.path.dirname(_os.path.abspath(globals().get("__file__", "tools/blender/x")))
_af = _os.path.join(_here, "o42_shrink_anchors.json")
ANCHORS = _json.load(open(_af)) if _os.path.exists(_af) else []


def _stretch(q, x, y):
    """Axis q's stretch at (x, y) (after the axes before it)."""
    nx, ny = _AXES[q]
    sa = sc = 0.0
    for ax, ay, h, b, e in _STEPS[q].get((math.floor(x / _CELL), math.floor(y / _CELL)), ()):
        s = (x - ax) * nx + (y - ay) * ny
        if abs(s) >= h + b + ANCHOR_FADE:
            continue
        m = abs(-(x - ax) * ny + (y - ay) * nx)
        if m >= ANCHOR_DEPTH + ANCHOR_FADE:
            continue
        t = 1.0 if m <= ANCHOR_DEPTH else 1.0 - (m - ANCHOR_DEPTH) / ANCHOR_FADE
        att = t * t * (3.0 - 2.0 * t)
        if abs(s) > h + b:                         # (its stretch is done: its weight fades out of the average, gently)
            t = 1.0 - (abs(s) - h - b) / ANCHOR_FADE
            att *= t * t * (3.0 - 2.0 * t)
            sa += att
            continue
        sa += att
        sc += att * (e * s if abs(s) <= h else math.copysign(e * h * (1.0 - (abs(s) - h) / b), s))
    if sa <= 0.0:
        return x, y
    c = sc / max(1.0, sa)
    return x + nx * c, y + ny * c


def _build():
    by_axis = [[] for _ in _AXES]
    for x, y, z, w, nx, ny in ANCHORS:
        if w < ANCHOR_MIN_W or math.hypot(nx, ny) < 0.5:
            continue
        q = round(math.degrees(math.atan2(ny, nx)) / 45.0) % 4
        ux, uy = _AXES[q]
        p = S2(x + ux / 2, y + uy / 2)
        r = S2(x - ux / 2, y - uy / 2)
        k = math.hypot(p[0] - r[0], p[1] - r[1])
        if k >= 0.995:
            continue
        h = w / 2 + ANCHOR_HOLD
        e = 1.0 / k - 1.0
        by_axis[q].append((x, y, h, max(ANCHOR_BLEND, 2.5 * e * h), e))
    for q in range(len(_AXES)):
        for x, y, h, b, e in by_axis[q]:
            for qq in range(q):                    # (where the axes before have moved it)
                x, y = _stretch(qq, x, y)
            reach = math.hypot(h + b + ANCHOR_FADE, ANCHOR_DEPTH + ANCHOR_FADE)   # (in every cell it reaches)
            for i in range(math.floor((x - reach) / _CELL), math.floor((x + reach) / _CELL) + 1):
                for j in range(math.floor((y - reach) / _CELL), math.floor((y + reach) / _CELL) + 1):
                    _STEPS[q].setdefault((i, j), []).append((x, y, h, b, e))


_build()


def S(x, y):
    """Compact plan position -> shrunk plan position, the ways held open."""
    for q in range(len(_AXES)):
        x, y = _stretch(q, x, y)
    return S2(x, y)

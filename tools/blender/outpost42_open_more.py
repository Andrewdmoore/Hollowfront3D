## Outpost-42 opened up, the last two (after outpost42_open.py and outpost42_open_fix.py; once, scene["o42_open_more"]):
## Run once more for the second round (MORE2). The first: the shallow Synth-Sake bay on the south spoke and the Residential noodle bar's sign front, opened as counter-service
## stalls (the counter out on the street, the keeper between it and the shelves) -- the city's shut share under 16%.
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_open_more.py
import bpy, os

HERE = os.path.dirname(os.path.abspath(__file__))
_q = open(os.path.join(HERE, "outpost42_open.py"), encoding="utf-8").read()
exec(_q[:_q.index("\nmain()")])

MORE = [("Door_Boulevards_34", 90), ("Door_ResidentialRing_38", 91)]
## a second round (scene["o42_open_more2"]): after outpost42_open_unblock.py shut the Datachips stall again
MORE2 = [("Door_ResidentialRing_39", 92)]


def more():
    global MIN_BAY
    flag, todo = ("o42_open_more", MORE) if not SC.get("o42_open_more") else ("o42_open_more2", MORE2)
    if SC.get(flag):
        print("[o42_open_more] already applied")
        return
    MIN_BAY = -1.0
    for name, n in todo:
        d = bpy.data.objects[name]
        district = district_of(d)
        kind = SIGN_KIND.get(String_first(d.get("signs", "")), MIX[district][n % len(MIX[district])])
        res = stall_front(n, d, district, kind)
        if res is None:
            print("[o42_open_more] %s: %s" % (name, WHY.get(name)))
            continue
        keeper, shop_name, w, dp = res
        d["role"] = "storefront"
        d["label"] = "OPEN"
        d["display"] = shop_name
        d["shop"] = BUSINESS[kind][2]
        d["vendor"] = keeper
        if "locked_text" in d:
            del d["locked_text"]
        print("[o42_open_more] opened %s: %s (%s), bay %.2f m" % (name, shop_name, kind, dp))
    SC[flag] = True
    bpy.ops.wm.save_mainfile()
    print("[o42_open_more] saved")


more()

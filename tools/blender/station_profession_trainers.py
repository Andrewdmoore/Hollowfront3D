## The professions' trainers' spawn markers in Ashfall Station (the outpost .blend, edited by hand otherwise: this adds
## or moves just these three NPC_* empties in NPC_Spawns; the empty's +Y is the way the NPC faces):
##   NPC_ScrapBoss   Grit Malloy, Salvaging: on the trade deck beside Trader Sol
##   NPC_Botanist    Sage Okafor, Botany and Chemistry: on the concourse by Pip's pool (clear of Iri, Pip and Tamsin:
##                   F talks to the nearest NPC)
##   NPC_Engineer    Tess Varga, Field Engineering: by the landing pad, facing the shuttle
## (Tamsin teaches Cooking where she stands.) Roster: data/npc_roster.cfg; lines: data/npc_dialogue.json.
##   blender -b assets/models/hollowfront_outpost.blend --python tools/blender/station_profession_trainers.py
##   blender -b assets/models/hollowfront_outpost.blend --python tools/blender/outpost_export.py
import bpy, math

TRAINERS = {
    "NPC_ScrapBoss": ((-24.2, -5.2, 0.12), -90.0),
    "NPC_Botanist": ((-25.3, 16.5, 0.12), 0.0),          # (1.3 m off the wall at her right: it stood 0.8 m away)
    "NPC_Engineer": ((12.4, -15.6, 0.10), 90.0),
}
coll = bpy.data.collections["NPC_Spawns"]
for name, (at, yaw) in TRAINERS.items():
    ob = bpy.data.objects.get(name)
    if ob is None:
        ob = bpy.data.objects.new(name, None)
        coll.objects.link(ob)
    ob.empty_display_type = "SINGLE_ARROW"
    ob.empty_display_size = 1.0
    ob.location = at
    ob.rotation_euler = (0, 0, math.radians(yaw))
bpy.ops.wm.save_mainfile()
print("[trainers] %d markers, saved" % len(TRAINERS))

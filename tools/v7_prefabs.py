"""Reads the POLYGON Sci-Fi Worlds character prefabs (Unity YAML) into JSON: which mesh each character is, the
material (atlas variant) on each renderer, and every attachment the prefab hangs on a bone (its mesh, bone, local
position / rotation / scale, material).

    python -I tools/v7_prefabs.py [<extracted pack>] [<out.json>]

Defaults: assets/packs/synty/scifi-worlds/extracted (tools/unitypackage_extract.py) and
assets/packs/synty/v7_work/prefabs.json (both git-ignored). Also lists the attachment prefabs (Prefabs/Characters/
Attachments: one mesh each, no bone: the bone is chosen when one is worn).
Unity space: left-handed, +Y up, metres; tools/v7_import.gd converts.
"""
import glob
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PACK = "Assets/PolygonSciFiWorlds"


def docs(text):
    """{fileID: (type, body)} of a Unity YAML file."""
    out = {}
    for m in re.finditer(r"--- !u!(\d+) &(-?\d+)[^\n]*\n(.*?)(?=\n--- !u!|\Z)", text, re.S):
        out[m.group(2)] = (int(m.group(1)), m.group(3))
    return out


def vec(body, key):
    m = re.search(key + r": \{([^}]*)\}", body)
    if not m:
        return None
    return {k.strip(): float(v) for k, v in (p.split(":") for p in m.group(1).split(","))}


def ref(body, key):
    m = re.search(key + r": \{fileID: (-?\d+)(?:, guid: (\w+))?", body)
    return (m.group(1), m.group(2)) if m else (None, None)


def read_prefab(path, guids):
    d = docs(open(path, encoding="utf-8", errors="replace").read())
    go_name = {}
    comps = {}                                   # gameobject id -> [component ids]
    active = {}
    for fid, (t, body) in d.items():
        if t == 1:                               # GameObject
            go_name[fid] = re.search(r"m_Name: (.*)", body).group(1).strip()
            comps[fid] = re.findall(r"component: \{fileID: (-?\d+)\}", body)
            active[fid] = "m_IsActive: 0" not in body
    tr_of = {}                                   # gameobject -> transform id
    father = {}
    trs = {}
    for fid, (t, body) in d.items():
        if t in (4, 224):                        # Transform
            go, _ = ref(body, "m_GameObject")
            tr_of[go] = fid
            father[fid] = ref(body, "m_Father")[0]
            trs[fid] = {"go": go, "pos": vec(body, "m_LocalPosition"), "rot": vec(body, "m_LocalRotation"),
                        "scale": vec(body, "m_LocalScale")}
    name_of_tr = {tr: go_name.get(v["go"], "?") for tr, v in trs.items()}
    nodes = []
    for go, name in go_name.items():
        mesh = mats = None
        skinned = False
        for c in comps.get(go, []):
            if c not in d:
                continue
            t, body = d[c]
            if t in (33, 137):                   # MeshFilter, SkinnedMeshRenderer
                fid, guid = ref(body, "m_Mesh")
                if guid:
                    mesh = os.path.basename(guids.get(guid, guid))
                skinned = skinned or t == 137
            if t in (23, 137):                   # MeshRenderer, SkinnedMeshRenderer
                mats = [os.path.basename(guids.get(g, g)) for g in re.findall(r"- \{fileID: \d+, guid: (\w+)", body.split("m_Materials:")[1].split("m_")[0])] if "m_Materials:" in body else []
        tr = tr_of.get(go)
        if mesh is None or tr is None or not active.get(go, True):   # (a prefab holds every mesh of its FBX: one is on)
            continue
        nodes.append({"name": name, "mesh": mesh, "skinned": skinned, "materials": mats,
                      "bone": name_of_tr.get(father.get(tr), None), **{k: trs[tr][k] for k in ("pos", "rot", "scale")}})
    return nodes


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "assets/packs/synty/scifi-worlds/extracted")
    out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "assets/packs/synty/v7_work/prefabs.json")
    guids = json.load(open(os.path.join(src, "guids.json"), encoding="utf-8"))
    result = {"characters": {}, "attachments": {}}
    for f in sorted(glob.glob(os.path.join(src, PACK, "Prefabs/Characters/*.prefab"))):
        result["characters"][os.path.basename(f)[:-7]] = read_prefab(f, guids)
    for f in sorted(glob.glob(os.path.join(src, PACK, "Prefabs/Characters/Attachments/*.prefab"))):
        nodes = read_prefab(f, guids)
        result["attachments"][os.path.basename(f)[:-7]] = nodes[0] if nodes else None
    os.makedirs(os.path.dirname(out), exist_ok=True)
    json.dump(result, open(out, "w", encoding="utf-8"), indent=1)
    for c, nodes in result["characters"].items():
        print("%-46s %s" % (c, ", ".join("%s%s@%s %s" % (n["name"] if n["skinned"] else n["mesh"][:-4], "(skinned)" if n["skinned"] else "", n["bone"], [m[:-4] for m in n["materials"]]) for n in nodes)))
    print("%d attachment prefabs -> %s" % (len(result["attachments"]), out))


if __name__ == "__main__":
    main()

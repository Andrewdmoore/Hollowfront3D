"""Outpost-42's fronts inventory (city/fronts.json, written by the QOL pass) brought up to date with the Door markers
after the open passes (tools/blender/outpost42_open*.py): each front's role, label, name and vendor from its marker.
Run after outpost42_export.py:  python tools/o42_fronts_sync.py"""
import json, os

CITY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "models", "zones", "outpost42", "city")
markers = {m["name"]: m for m in json.load(open(os.path.join(CITY, "markers.json"), encoding="utf-8"))}
path = os.path.join(CITY, "fronts.json")
data = json.load(open(path, encoding="utf-8"))
changed = 0
for f in data["fronts"]:
    m = markers.get(f["marker"])
    if m is None:
        continue
    p = m["props"]
    new = {"role": p.get("role", f["role"]), "label": p.get("label", f.get("label", "")),
           "name": p.get("display", f.get("name", "")), "vendor": p.get("vendor", "")}
    if new["role"] == "storefront":
        new["kind"] = "open"
    if any(f.get(k) != v for k, v in new.items()):
        f.update(new)
        changed += 1
json.dump(data, open(path, "w", encoding="utf-8", newline="\n"), indent=1)
print("[o42_fronts] %d fronts, %d brought up to date" % (len(data["fronts"]), changed))

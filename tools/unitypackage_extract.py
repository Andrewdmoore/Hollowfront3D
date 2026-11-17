"""Extracts a Unity .unitypackage (a tar -- gzipped, or plain in older Asset Store packages -- of GUID folders: asset, asset.meta, pathname) into a folder tree rebuilt
from each entry's 'pathname'.

    python tools/unitypackage_extract.py <package.unitypackage> <out_dir> [--list]

Writes <out_dir>/<pathname> for every entry with an asset (and <pathname>.meta beside it: the GUIDs materials and
prefabs reference), plus <out_dir>/guids.json (guid -> pathname) and a .gdignore so Godot doesn't import the raw tree
(tools copy what they need into a work folder). Raw pack files: extract only under assets/packs/ (git-ignored).
"""
import json
import os
import sys
import tarfile


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) < 2:
        raise SystemExit(__doc__)
    pkg, out = args
    entries = {}
    with tarfile.open(pkg, "r:*") as tar:
        for m in tar:
            if not m.isfile():
                continue
            parts = m.name.replace("\\", "/").lstrip("./").split("/")
            if len(parts) != 2:
                continue
            guid, kind = parts
            entries.setdefault(guid, {})[kind] = m
        if "--list" in sys.argv:
            for guid, e in sorted(entries.items(), key=lambda kv: kv[0]):
                if "pathname" in e:
                    print(tar.extractfile(e["pathname"]).read().decode("utf-8").splitlines()[0])
            return
        os.makedirs(out, exist_ok=True)
        guids = {}
        n = 0
        for guid, e in entries.items():
            if "pathname" not in e:
                continue
            path = tar.extractfile(e["pathname"]).read().decode("utf-8").splitlines()[0].strip()
            guids[guid] = path
            if "asset" not in e:
                continue                                   # (a folder)
            dst = os.path.normpath(os.path.join(out, path))
            if not dst.startswith(os.path.normpath(out)):  # (no path may leave out_dir)
                print("skipped (outside the output folder):", path)
                continue
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            with open(dst, "wb") as f:
                f.write(tar.extractfile(e["asset"]).read())
            if "asset.meta" in e:
                with open(dst + ".meta", "wb") as f:
                    f.write(tar.extractfile(e["asset.meta"]).read())
            n += 1
    with open(os.path.join(out, "guids.json"), "w", encoding="utf-8") as f:
        json.dump(guids, f, indent=0)
    open(os.path.join(out, ".gdignore"), "w").close()
    print("%d files from %d entries -> %s" % (n, len(entries), out))


if __name__ == "__main__":
    main()

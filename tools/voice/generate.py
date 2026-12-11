"""Hollowfront voice-over: makes the OGG for every line tools/voice_lines.gd extracted.

Run with the TTS venv (outside the repo; Qwen3-TTS, Apache-2.0):
    C:/Tools/voices/.venv/Scripts/python.exe tools/voice/generate.py <voice_lines.json> [--groups intro,quest]
        [--voices mira,pip] [--limit N] [--batch 6] [--refs-only] [--dry-run] [--max-make N] [--low-mem]

   --max-make N: make at most N of the lines still to do, then stop (run it again to go on: a low-RAM machine does the
   work in short runs, the model loaded fresh each time). --low-mem: the model's weights streamed straight onto the GPU
   (no second copy in system RAM), the GPU cache emptied after every batch.

1. Each voice in data/voice_cast.json gets a reference clip, tools/voice/refs/<voice>.wav: Qwen3-TTS-VoiceDesign
   speaks the voice's `ref` line in the voice its `design` describes (an invented voice, never a real person's).
   It is made once; a change to design / ref / rev makes it again (and every line of that voice).
2. Every line is then cloned from its voice's clip by Qwen3-TTS-Base, so a character sounds the same in every line.
   Output: assets/audio/voice/<voice>/<key>.ogg (key = md5 of the shown text, 12 hex: VoiceOver.key), trimmed,
   levelled, Vorbis. assets/audio/voice/manifest.json: line id -> {voice, key, file, text_hash, seconds}. A line
   is made again only when its file is missing or what it says / its voice changed (text_hash); files no line uses
   any more are deleted (with the full line set only: not with --groups / --voices / --limit).
"""
import argparse, hashlib, json, os, re, sys, time
from pathlib import Path

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parents[2]
CAST = ROOT / "data" / "voice_cast.json"
REFS = ROOT / "tools" / "voice" / "refs"
OUT = ROOT / "assets" / "audio" / "voice"
MANIFEST = OUT / "manifest.json"
MODELS = Path("C:/Tools/voices/models")
RETRY = ROOT / "tools" / "voice" / "retry.json"      # line id -> takes so far (qa.py --redo): another seed each take
SR_OUT = 24000


def md5(s: str) -> str:
    return hashlib.md5(s.encode("utf-8")).hexdigest()


def voice_sig(v: dict) -> str:
    return md5(json.dumps([v.get("design"), v.get("ref"), v.get("rev", 0)]))[:12]


def tidy(wav: np.ndarray, sr: int) -> np.ndarray:
    """Trims silence at both ends (keeps 80 ms) and levels to about -20 dBFS RMS with peaks under -1 dBFS."""
    wav = np.asarray(wav, dtype=np.float32).flatten()
    if wav.size == 0:
        return wav
    frame = int(sr * 0.02)
    env = np.array([np.abs(wav[i:i + frame]).max() for i in range(0, len(wav), frame)])
    loud = np.where(env > max(0.012, env.max() * 0.03))[0]
    if loud.size:
        pad = int(sr * 0.08)
        wav = wav[max(0, loud[0] * frame - pad): min(len(wav), (loud[-1] + 1) * frame + pad)]
    rms = float(np.sqrt(np.mean(wav ** 2))) or 1e-6
    wav = wav * (0.1 / rms)
    peak = float(np.abs(wav).max())
    if peak > 0.89:
        wav = wav * (0.89 / peak)
    fade = min(len(wav) // 4, int(sr * 0.01))
    if fade:
        wav[:fade] *= np.linspace(0, 1, fade)
        wav[-fade:] *= np.linspace(1, 0, fade)
    return wav


def pitch(wav: np.ndarray, sr: int) -> float:
    """Median F0 (Hz) of the voiced frames (pYIN)."""
    import librosa
    y = librosa.resample(np.asarray(wav, dtype=np.float32), orig_sr=sr, target_sr=16000)
    f, voiced, _ = librosa.pyin(y, fmin=60, fmax=420, sr=16000, frame_length=1024)
    f = f[voiced & ~np.isnan(f)]
    return float(np.median(f)) if f.size else 0.0


_gender = None


def p_male(wav: np.ndarray, sr: int) -> float:
    """How likely the voice is a man's (a wav2vec2 speech gender classifier in C:/Tools/voices/models/gender;
    0.5 if it isn't there)."""
    global _gender
    path = MODELS / "gender"
    if not path.exists():
        return 0.5
    import librosa, torch
    from transformers import AutoFeatureExtractor, AutoModelForAudioClassification
    if _gender is None:
        _gender = (AutoFeatureExtractor.from_pretrained(str(path)),
                   AutoModelForAudioClassification.from_pretrained(str(path)).to("cuda:0").eval())
    fe, m = _gender
    x = fe(librosa.resample(np.asarray(wav, dtype=np.float32), orig_sr=sr, target_sr=16000), sampling_rate=16000,
           return_tensors="pt").to("cuda:0")
    with torch.no_grad():
        return float(torch.softmax(m(**x).logits, -1)[0, 1])


LOW_MEM = False


def load_model(name: str):
    import torch
    from qwen_tts import Qwen3TTSModel
    kw = {"low_cpu_mem_usage": True} if LOW_MEM else {}
    return Qwen3TTSModel.from_pretrained(str(MODELS / name), device_map="cuda:0", dtype=torch.bfloat16,
                                         attn_implementation="sdpa", **kw)


def free(model):
    import gc, torch
    del model
    gc.collect()
    torch.cuda.empty_cache()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("lines")
    ap.add_argument("--groups", default="")
    ap.add_argument("--voices", default="")
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--batch", type=int, default=6)
    ap.add_argument("--refs-only", action="store_true")
    ap.add_argument("--takes", type=int, default=4)
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--max-make", type=int, default=0)
    ap.add_argument("--low-mem", action="store_true")
    a = ap.parse_args()
    global LOW_MEM
    LOW_MEM = a.low_mem

    cast = json.loads(CAST.read_text(encoding="utf-8"))["voices"]
    lines = json.loads(Path(a.lines).read_text(encoding="utf-8"))["lines"]
    full = not (a.groups or a.voices or a.limit or a.max_make)
    if a.groups:
        lines = [l for l in lines if l["group"] in a.groups.split(",")]
    if a.voices:
        lines = [l for l in lines if l["voice"] in a.voices.split(",")]
    if a.limit:
        lines = lines[: a.limit]
    unknown = sorted({l["voice"] for l in lines} - set(cast))
    if unknown:
        sys.exit("voices not in the cast: %s" % unknown)

    manifest = json.loads(MANIFEST.read_text(encoding="utf-8")) if MANIFEST.exists() else {"lines": {}}
    old = manifest.get("lines", {})
    by_file = {e["file"]: e for e in old.values()}

    def text_hash(l):
        return md5(l["say"] + "|" + voice_sig(cast[l["voice"]]))[:12]

    todo = []
    for l in lines:
        f = "%s/%s.ogg" % (l["voice"], l["key"])
        e = by_file.get(f)
        if not (OUT / f).exists() or e is None or e.get("text_hash") != text_hash(l):
            todo.append(l)
    left = len(todo)
    if a.max_make:
        todo = todo[: a.max_make]
    need_refs = sorted({l["voice"] for l in lines} | (set(a.voices.split(",")) - {""} if a.refs_only else set()))
    if a.refs_only and not a.voices:
        need_refs = sorted(cast)
    stale_refs = [v for v in need_refs if not (REFS / (v + ".json")).exists() or not (REFS / (v + ".wav")).exists()
                  or json.loads((REFS / (v + ".json")).read_text(encoding="utf-8")).get("sig") != voice_sig(cast[v])]
    print("[generate] %d lines, %d to make (%d this run), %d reference voices to design" % (len(lines), left, len(todo), len(stale_refs)))
    if a.dry_run:
        return

    t0 = time.time()
    stats = {"refs_s": 0.0, "lines_s": 0.0, "made": 0, "audio_s": 0.0}
    REFS.mkdir(parents=True, exist_ok=True)
    if stale_refs:
        t = time.time()
        design = load_model("Qwen3-TTS-12Hz-1.7B-VoiceDesign")
        for v in stale_refs:
            # several takes of the voice, kept: the one whose pitch fits its gender best (a deep voice can come out
            # high when the description asks for energy); then the clearest
            import torch
            torch.manual_seed(int(md5(v)[:8], 16))
            n = a.takes
            wavs, sr = design.generate_voice_design(text=[cast[v]["ref"]] * n, instruct=[cast[v]["design"]] * n,
                                                    language=["English"] * n)
            lo, hi = (80.0, 165.0) if cast[v]["gender"] == "m" else (165.0, 290.0)
            scored = []
            for w in wavs:
                w = tidy(w, sr)
                f0 = pitch(w, sr)
                dur = len(w) / sr
                pace = len(cast[v]["ref"].split()) / max(dur, 0.1)
                pm = p_male(w, sr)
                off = max(0.0, lo - f0, f0 - hi) + (40.0 if pace < 1.4 or pace > 4.5 else 0.0)                     + 200.0 * (1.0 - pm if cast[v]["gender"] == "m" else pm)
                scored.append((off, w, f0))
            off, w, f0 = min(scored, key=lambda t: t[0])
            sf.write(REFS / (v + ".wav"), w, sr)
            (REFS / (v + ".json")).write_text(json.dumps({"sig": voice_sig(cast[v]), "ref": cast[v]["ref"],
                                                          "f0": round(f0)}), encoding="utf-8")
            print("[generate] designed %s (%.1f s, %d Hz; takes %s)" % (
                v, len(w) / sr, f0, [round(t[2]) for t in scored]), flush=True)
        free(design)
        stats["refs_s"] = time.time() - t
    if a.refs_only or not todo:
        print("[generate] references done in %.0f s; nothing else to make" % stats["refs_s"])
    else:
        import torch
        t = time.time()
        clone = load_model("Qwen3-TTS-12Hz-1.7B-Base")
        prompts = {}
        for v in sorted({l["voice"] for l in todo}):
            w, sr = sf.read(REFS / (v + ".wav"), dtype="float32")
            prompts[v] = clone.create_voice_clone_prompt(ref_audio=(w, sr), ref_text=cast[v]["ref"])
        retry = json.loads(RETRY.read_text(encoding="utf-8")) if RETRY.exists() else {}
        by_voice = {}
        for l in todo:
            by_voice.setdefault(l["voice"], []).append(l)
        done = 0
        for v, ls in sorted(by_voice.items()):
            ls.sort(key=lambda l: len(l["say"]))
            while ls:
                # long lines in smaller batches (padding and memory); another take (retry.json) on its own
                take = int(retry.get(ls[0]["id"], 0))
                if take:
                    group = ls[:1]
                else:
                    n = a.batch if len(ls[0]["say"]) < 160 else (1 if len(ls[0]["say"]) > LONG else max(1, a.batch // 3))
                    group = [l for l in ls if not int(retry.get(l["id"], 0))][:n]
                for g in group:
                    ls.remove(g)
                torch.manual_seed(int(md5(group[0]["say"])[:8], 16) + 7919 * take)
                if len(group) == 1 and len(group[0]["say"]) > LONG:
                    l = group[0]
                    l["_parts"] = []
                    for piece in split_long(l["say"]):
                        w1, sr = clone.generate_voice_clone(text=piece, language="English", voice_clone_prompt=prompts[v])
                        l["_parts"].append(w1[0])
                    wavs = [np.zeros(1, dtype=np.float32)]
                else:
                  try:
                      wavs, sr = clone.generate_voice_clone(text=[l["say"] for l in group],
                                                            language=["English"] * len(group),
                                                            voice_clone_prompt=prompts[v] * len(group))
                  except torch.OutOfMemoryError:
                      torch.cuda.empty_cache()
                      wavs = []
                      for l in group:
                          w1, sr = clone.generate_voice_clone(text=l["say"], language="English",
                                                              voice_clone_prompt=prompts[v])
                          wavs.append(w1[0])
                for l, w in zip(group, wavs):
                    if l.get("_parts"):               # (a long line: made in pieces, joined with a breath between)
                        w = np.concatenate([np.concatenate([tidy(p, sr), np.zeros(int(sr * 0.35), dtype=np.float32)]) for p in l["_parts"]])
                    w = tidy(w, sr)
                    f = "%s/%s.ogg" % (v, l["key"])
                    (OUT / v).mkdir(parents=True, exist_ok=True)
                    write_ogg(OUT / f, w, sr)
                    old[l["id"]] = {"voice": v, "key": l["key"], "file": f, "text_hash": text_hash(l),
                                    "seconds": round(len(w) / sr, 2), "text": l["text"]}
                    stats["audio_s"] += len(w) / sr
                    stats["made"] += 1
                done += len(group)
                el = time.time() - t
                print("[generate] %d/%d  %s  %.0f s elapsed, ~%.0f min left" % (
                    done, len(todo), v, el, el / done * (len(todo) - done) / 60), flush=True)
                write_manifest(manifest, old, cast)          # (every batch: an interrupted run loses nothing)
                if LOW_MEM:
                    import gc
                    gc.collect()
                    torch.cuda.empty_cache()
        free(clone)
        stats["lines_s"] = time.time() - t

    if full:
        keep = {"%s/%s.ogg" % (l["voice"], l["key"]) for l in lines}
        ids = {l["id"] for l in lines}
        for k in [k for k in old if k not in ids]:
            del old[k]
        for p in OUT.glob("*/*.ogg"):
            rel = p.relative_to(OUT).as_posix()
            if rel not in keep:
                p.unlink()
                imp = p.with_suffix(".ogg.import")
                if imp.exists():
                    imp.unlink()
                print("[generate] pruned %s" % rel)
    write_manifest(manifest, old, cast)
    total = sum((OUT / e["file"]).stat().st_size for e in old.values() if (OUT / e["file"]).exists())
    print("[generate] made %d lines (%.1f min of audio) in %.1f min (references %.1f min); %d lines in the "
          "manifest, %.1f MB of OGG" % (stats["made"], stats["audio_s"] / 60, (time.time() - t0) / 60,
                                        stats["refs_s"] / 60, len(old), total / 1e6))


def write_ogg(path, w, sr):
    """OGG Vorbis, written a second at a time (libsndfile's Vorbis encoder overflows the stack on Windows when a
    long clip goes in one call)."""
    with sf.SoundFile(path, "w", samplerate=sr, channels=1, format="OGG", subtype="VORBIS") as f:
        for i in range(0, len(w), sr):
            f.write(w[i:i + sr])


LONG = 260


def split_long(text: str) -> list:
    """A long line in pieces of up to LONG characters, at sentence ends (else at commas)."""
    import re
    parts, cur = [], ""
    for sent in re.split(r"(?<=[.!?:])\s+", text):
        if cur and len(cur) + 1 + len(sent) > LONG:
            parts.append(cur)
            cur = sent
        else:
            cur = (cur + " " + sent).strip()
    if cur:
        parts.append(cur)
    return parts


def write_manifest(manifest, lines, cast):
    manifest["lines"] = dict(sorted(lines.items()))
    manifest["voices"] = {v: voice_sig(cast[v]) for v in sorted(cast)}
    manifest["_about"] = ("Voice-over lines (tools/voice/generate.py): line id -> its file under assets/audio/voice/, "
                          "the hash of what it says and its voice (text_hash: made again when it changes), length.")
    OUT.mkdir(parents=True, exist_ok=True)
    tmp = MANIFEST.with_suffix(".tmp")
    tmp.write_text(json.dumps(manifest, indent="\t", ensure_ascii=False), encoding="utf-8")
    os.replace(tmp, MANIFEST)


if __name__ == "__main__":
    main()

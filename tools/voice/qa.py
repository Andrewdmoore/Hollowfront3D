"""Listens to the generated voice-over so a person doesn't have to hear 700 lines: Whisper (small.en, local) writes down
what each file says and it's compared with what it should say (word error rate); each voice's pitch is checked
against its gender (a female voice that came out as a man's, or the other way round).

    C:/Tools/voices/.venv/Scripts/python.exe tools/voice/qa.py <voice_lines.json> [--refs] [--redo] [--wer 0.3]

--refs     check the reference clips (tools/voice/refs) instead of the lines
--redo     lines over the threshold get another take: their file is deleted and tools/voice/retry.json counts the
           attempt (generate.py makes them again, on a different seed); a line already retried 3 times is kept and listed
Writes tools/voice/qa_report.json (qa_refs.json with --refs; gitignored).
"""
import argparse, json, re, sys
from pathlib import Path

import numpy as np
import soundfile as sf
import torch

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "audio" / "voice"
REFS = ROOT / "tools" / "voice" / "refs"
RETRY = ROOT / "tools" / "voice" / "retry.json"
CAST = ROOT / "data" / "voice_cast.json"
WHISPER = "C:/Tools/voices/models/whisper-small.en"
NUM = {"0": "zero", "1": "one", "2": "two", "3": "three", "4": "four", "5": "five", "6": "six", "7": "seven",
       "8": "eight", "9": "nine", "10": "ten", "12": "twelve", "42": "forty two", "900": "nine hundred"}


def words(s: str) -> list:
    s = s.lower().replace("-", " ").replace("'", "")
    s = re.sub(r"[^a-z0-9 ]", " ", s)
    return [NUM.get(w, w) for w in s.split()]


def wer(ref: list, hyp: list) -> float:
    d = np.arange(len(hyp) + 1)
    for i, r in enumerate(ref, 1):
        prev, d[0] = d[0], i
        for j, h in enumerate(hyp, 1):
            cur = min(d[j] + 1, d[j - 1] + 1, prev + (r != h))
            prev, d[j] = d[j], cur
    return d[len(hyp)] / max(1, len(ref))


def pitch(wav: np.ndarray, sr: int) -> float:
    """Median F0 (Hz) of the voiced frames (pYIN)."""
    import librosa
    y = librosa.resample(wav, orig_sr=sr, target_sr=16000)
    f, voiced, _ = librosa.pyin(y, fmin=60, fmax=420, sr=16000, frame_length=1024)
    f = f[voiced & ~np.isnan(f)]
    return float(np.median(f)) if f.size else 0.0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("lines")
    ap.add_argument("--refs", action="store_true")
    ap.add_argument("--redo", action="store_true")
    ap.add_argument("--wer", type=float, default=0.3)
    a = ap.parse_args()
    from transformers import pipeline
    asr = pipeline("automatic-speech-recognition", model=WHISPER, device="cuda:0", torch_dtype=torch.float16)
    cast = json.loads(CAST.read_text(encoding="utf-8"))["voices"]
    if a.refs:
        items = [{"id": "ref." + v, "voice": v, "say": cast[v]["ref"], "path": REFS / (v + ".wav")} for v in sorted(cast)
                 if (REFS / (v + ".wav")).exists()]
    else:
        lines = json.loads(Path(a.lines).read_text(encoding="utf-8"))["lines"]
        items = [dict(l, path=OUT / l["voice"] / (l["key"] + ".ogg")) for l in lines]
        items = [i for i in items if i["path"].exists()]
    bad, pitches, report = [], {}, []
    for n, it in enumerate(items):
        wav, sr = sf.read(it["path"], dtype="float32")
        if wav.ndim > 1:
            wav = wav.mean(1)
        w16 = np.interp(np.arange(0, len(wav), sr / 16000), np.arange(len(wav)), wav).astype(np.float32)
        heard = asr({"raw": w16, "sampling_rate": 16000}, return_timestamps=len(w16) > 16000 * 29)["text"].strip()
        e = wer(words(it["say"]), words(heard))
        f0 = pitch(wav, sr)
        pitches.setdefault(it["voice"], []).append(f0)
        dur = len(wav) / sr
        rate = len(words(it["say"])) / max(dur, 0.1)        # words a second: too fast or a long silence / babble
        rec = {"id": it["id"], "voice": it["voice"], "wer": round(e, 3), "f0": round(f0), "seconds": round(dur, 2),
               "wps": round(rate, 2), "heard": heard}
        report.append(rec)
        if e > a.wer or rate < 1.0 or rate > 5.0:
            bad.append(rec)
        if n % 50 == 0:
            print("[qa] %d/%d" % (n, len(items)), flush=True)
    gender_bad = []
    for v, fs in sorted(pitches.items()):
        med = float(np.median(fs))
        g = cast[v]["gender"]
        if (g == "m" and med > 175) or (g == "f" and med < 150):
            gender_bad.append({"voice": v, "gender": g, "f0": round(med)})
    print("[qa] %d checked, %d over WER %.2f or off-pace, mean WER %.3f" % (
        len(report), len(bad), a.wer, np.mean([r["wer"] for r in report]) if report else 0))
    for r in bad[:40]:
        print("   %-28s %-12s wer %.2f  %.1f wps  heard: %s" % (r["id"][:28], r["voice"], r["wer"], r["wps"], r["heard"][:90]))
    print("[qa] voice pitch (median Hz): " + ", ".join("%s %d" % (v, np.median(f)) for v, f in sorted(pitches.items())))
    print("[qa] voices whose pitch doesn't fit their gender: %s" % gender_bad)
    (ROOT / "tools" / "voice" / ("qa_refs.json" if a.refs else "qa_report.json")).write_text(
        json.dumps({"bad": bad, "gender": gender_bad, "lines": report}, indent=1, ensure_ascii=False), encoding="utf-8")
    if a.redo and not a.refs:
        retry = json.loads(RETRY.read_text(encoding="utf-8")) if RETRY.exists() else {}
        kept = []
        for r in bad:
            n = int(retry.get(r["id"], 0))
            if n >= 3:
                kept.append(r["id"])
                continue
            retry[r["id"]] = n + 1
            p = OUT / r["voice"] / (next(i for i in items if i["id"] == r["id"])["key"] + ".ogg")
            p.unlink(missing_ok=True)
        RETRY.write_text(json.dumps(retry, indent=1, sort_keys=True), encoding="utf-8")
        print("[qa] %d lines queued for another take; %d kept after 3 tries: %s" % (len(bad) - len(kept), len(kept), kept))


if __name__ == "__main__":
    main()

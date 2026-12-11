# Voice-over pipeline

Every spoken line in the game gets an AI voice, generated locally with **Qwen3-TTS**. The models are Apache-2.0 and
run on an 8 GB GPU.

## Setup

Do this once, outside the repo:

```
uv venv --python 3.12 C:\Tools\voices\.venv
uv pip install --python C:\Tools\voices\.venv torch torchaudio --index-url https://download.pytorch.org/whl/cu128
uv pip install --python C:\Tools\voices\.venv qwen-tts soundfile huggingface_hub transformers
```

Then download these models into `C:\Tools\voices\models\` (one folder per model, using `huggingface_hub.snapshot_download`):

- `Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign`, which builds a voice from a written description
- `Qwen/Qwen3-TTS-12Hz-1.7B-Base`, which clones that voice for every line
- `openai/whisper-small.en`, used only by `qa.py`

## Running it

```
# 1. every line and its voice
godot --headless --path . -s res://tools/voice_lines.gd -- C:/somewhere/voice_lines.json
# 2. audio: designs the missing reference voices, then makes the new or changed lines
C:/Tools/voices/.venv/Scripts/python.exe tools/voice/generate.py C:/somewhere/voice_lines.json
# 3. listen by machine: Whisper transcript vs script, pitch vs gender; --redo re-takes the bad ones (then run 2 again)
C:/Tools/voices/.venv/Scripts/python.exe tools/voice/qa.py C:/somewhere/voice_lines.json --redo
# 4. check
godot --headless --path . -s res://tools/verify_voice.gd
```

## How it works

- **Voices.** The cast is `data/voice_cast.json`. Each voice is invented from its text description and never cloned
  from a real person.
- **Changing a voice.** Edit its description or reference line, or bump its `rev`. Its reference clip and every one of
  its lines are then made again.
- **Changing a line.** Only that line is made again: files are keyed by a hash of the text, and the manifest keeps a
  hash of what is said in which voice.
- **Text the game fills in at runtime.** A line with a runtime value in it (a fish's name, a level) isn't voiced.
- **The player's name.** A player-name token is spoken as "recruit".

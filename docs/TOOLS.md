# Agent tools (Claude Code skills)

These are installed for this project only (project scope), not globally. They are guidance for Claude Code; the game
never loads them. `.claude/` is a hidden folder, so Godot doesn't import it and exports leave it out.

## Plugins (`.claude/settings.json`)

From the marketplace **gamedev-skills/awesome-gamedev-agent-skills** (Apache-2.0). Plugin files live in Claude Code's
plugin cache; the settings file declares the marketplace and enables:

- `router@awesome-gamedev-agent-skills`: the game-dev router (picks the engine / discipline skill for a task).
- `godot@awesome-gamedev-agent-skills`: the Godot bundle (16 skills: GDScript, nodes and scenes, signals and groups,
  physics, UI, animation, shaders, 3D, resources, audio, multiplayer, export, C#, headless testing and more).

To reinstall on another machine: `claude plugin marketplace add gamedev-skills/awesome-gamedev-agent-skills --scope project`,
then `claude plugin install router@awesome-gamedev-agent-skills --scope project` (and `godot@...` the same way).

## Project skills (`.claude/skills/`)

- **From awesome-gamedev-agent-skills** (Apache-2.0; `LICENSE` and `NOTICE` kept in each folder):
  game-feel, audio-design, performance-optimization, level-design, save-systems, game-ui-ux, dialogue-systems, game-ai
  (disciplines) and rpg (genres). These are copied, not installed as the
  `disciplines` plugin, which would bring in all 15 discipline skills.
- **From arjun988/blender-skills** (MIT; `LICENSE` kept in each folder): lowpoly-style, sci-fi-punk-worlds,
  neon-retrofuturism, asset-optimization, lod-pipeline, collision-proxy, godot-export, qa-review, set-dressing,
  environment-artist. Their shared checklists are in `.claude/skills/references/` (asset pipeline, naming, polycount
  budgets, validation, visual match, reference analysis / image match).
- `.claude/skills/_licenses/` holds each source repository's licence files.

## How the Blender skills apply here

**Our pipeline runs Blender headless from scripts, not through Blender MCP.** The pattern is
`blender -b <file>.blend --python tools/blender/<script>.py`; see `tools/blender/` and the "Rebuild" sections in
`docs/OUTPOST42.md`. The Blender skills are written for an MCP-connected Blender (`get_viewport_screenshot`, "via MCP"
queries and operations). Treat them as **guidance**: their budgets, naming, LOD, collision and export rules, and
style direction. Carry their steps out as Python in our headless scripts, not as MCP calls. Their `.mcp.json` and MCP
reference pages were not copied.

Where the skills disagree with this project, the project wins:

- the hand-edited `.blend` files are the source of truth;
- the export and import steps are those in `tools/blender/` and `scenes/**/*_import.gd`;
- the checks are the `tools/verify_*.gd` scripts.

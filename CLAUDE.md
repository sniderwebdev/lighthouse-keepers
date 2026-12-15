# CLAUDE.md — rules for implementing The Lighthouse Keepers

You are implementing a two-player co-op lighthouse-restoration game: a real 3D
world, controller-first, demanding but never cruel (direction set by the author
2026-12-10 — see `DESIGN.md` v3). Read `DESIGN.md`
for the vision and systems; read `PLAN.md` for the milestone ladder and what to build
next. This file is the law of the repo: conventions and constraints that apply to
every task. When a task conflicts with this file, this file wins; if something here
seems wrong, stop and ask rather than silently deviating.

## Tech pins

- **Godot 4.3+** (GDScript, typed). Project lives in `godot/`.
- **Nakama 3.x** server, **TypeScript runtime** in `nakama/` (tsc → `nakama/build/`).
- **nakama-godot** addon for the client (`godot/addons/com.heroiclabs.nakama/`).
- Local stack via `docker-compose.yml` at repo root (Nakama + Postgres).
- **FLUX** (api.bfl.ai) for concept images and **Meshy** (api.meshy.ai) for
  generated models, rigging and animation clips — DESIGN.md §6b.
- **Blender 4.5 LTS** for all models, driven by script and run headless
  (`/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup
  --python …`). Sources in `art/blender/`, glTF output in `godot/assets/models/`.
- Do not add other networking layers, ENet, or Godot high-level multiplayer. All
  shared state flows through the Nakama match. No exceptions.

## Architecture law (non-negotiable)

1. **Clients never mutate shared state.** Every state-changing player action is a
   `Command` (see `godot/game/command.gd`) sent via `Net.send_command()`. The match
   (`nakama/match_handler.ts`) validates, applies, persists, broadcasts diffs.
2. **`WorldState` is a read-only mirror** on the client. Systems read it and listen
   to `EventBus` echoes. If you find yourself writing to `WorldState` outside
   `apply_diff()`, you are doing it wrong.
3. **Opcodes and payload shapes must stay in sync** between `command.gd` and
   `match_handler.ts`. Any change touches both files in the same commit.
4. **Keeper slots, not connections.** The world has exactly two keeper identities:
   `keeper_a` and `keeper_b`. A connection *claims* one slot (online play) or both
   (couch play — one machine, two controllers). All gameplay logic (presence,
   tandem gates, per-keeper position) is keyed by slot, never by socket/userId.
   This is how couch and online co-op are the same code path.
5. **Tandem gates** (`TANDEM` opcode) fire only when *both slots* have submitted
   the matching intent within the gate window — regardless of how many
   connections those slots arrive on.
6. **Content is data.** Items, recipes, milestones, bottles, NPC stages are `.tres`
   resources under `godot/content/`, mirrored in authoritative server tables.
   Never hardcode content values in scenes or scripts.

## Controller-first law (non-negotiable)

The game must be fully playable start-to-finish with a gamepad, designed for
gamepad *first*. Keyboard/mouse is an adaptation, never the design target.
The move to 3D changes none of this: no camera stick, no aiming, no cursor.

- **Input actions, never raw keys/buttons.** All input goes through the actions
  defined in `project.godot` (`move_*`, `interact`, `cancel`, `use_tool`,
  `menu_radial`, `menu_pause`, plus `p2_*` mirrors for the second local pad).
- **One context-sensitive interact button.** Proximity + facing selects the target;
  a small prompt shows what `interact` will do. No cursors, no click targets.
- **All menus navigable by d-pad/stick + confirm/cancel.** Crafting and inventory
  are grid or radial UIs with visible focus. Every focusable element must be
  reachable by directional navigation (test: unplug the mouse).
- **Text advances on button press**, never on click or timer alone.
- **Couch = two pads on one machine.** Device 0 → the slot chosen at session start,
  device 1 → the other. Never assume keyboard exists.
- **Console-ready posture:** UI respects a 5% overscan safe area; all text ≥ the
  equivalent of 16px at 1080p; button glyphs come from one glyph helper so they
  can be re-skinned per platform later; no OS dialogs, no file pickers.

## Rendering & art law (3D since 2026-12-10; hand-painted look since 2026-12-15)

- **The world is 3D.** `Node3D` scenes, a fixed **orthographic top-down 3/4
  camera looking north**, no player camera control. Gameplay happens on the
  ground plane; a keeper's position on the wire is still two numbers.
- **The look is DESIGN.md §6 (v4, author 2026-12-15): one hand-painted
  storybook picture.** Painted ground, painted generated buildings, props and
  furniture, an ink line on **everything** (a screen pass; characters keep
  their own heavier outline), a painted sea, paper over the page. Reference
  captures live in `design/lookdev/painted/`. Nothing on screen is a flat
  untextured colour unless it is a light, the sea, the sky or the UI.
- **The odd-one-out test.** Before calling any new visible thing done, capture
  it in the running game beside the cottage and a keeper. If it reads as a
  different style, or its size is wrong against a keeper (doors a keeper fits,
  waist-high crates), it is not done.
- **Sea, sky and weather behave like the real thing (DESIGN.md §6a)** and are
  drawn in the painted hand. They are built from shaders and noise made in
  code, and what is DRAWN is presentation only: which weather it is comes from
  `WorldState.weather` (server-owned, like the tide), and every rule the
  weather has (the gale's surge, what rain and gales restock) lives in
  `match_handler.ts`. Nothing drawn decides anything. The weather adds no `Light3D`.
- **Do not turn on `light_angular_distance` (PCSS) on the sun, and keep
  `shadows_disabled` on any full-screen transparent sheet.** Both timed the GPU
  out on the author's Mac (Metal) — found by bisection, 2026-12-11.
- **No custom shader on opaque scenery.** One on the island's grass lost the
  GPU on the same Mac about one run in eight (5 of 40 runs with it, 0 of 30
  without, 2026-12-12) — with or without shadows, with or without any vertex
  work. Custom shaders are for the transparent register (sea, mist, rain,
  beam, glass) and for screen passes drawn as transparent sheets (the ink
  pass, the paper). Solid things that move are moved from code: transforms,
  `MultiMesh` instances, ordinary materials.
- **The palette is the key, not a pixel check.** Lights, sea, sky, UI and any
  remaining flat material take their colour from the ramps in `DESIGN.md` §6.
  Painted textures and generated models are asked for in that family (muted,
  earthy; cool world, warm people) but are images and are not held to exact
  hexes. The 2D UI art still is.
- **The warm/cool law applies to lights.** Every light source is warm and means
  something (lamp, lantern, window, hearth, story object). At most three per
  scene besides the sky. Never add a warm light for decoration.
- **The sky is the tide UI.** Sun/moon, ambient and sea tint are derived from
  `WorldState.tide` via the dusk ramp, and the water plane rises with it — do
  not build a separate tide meter.
- **Generated models and textures, by recipe (DESIGN.md §6b, author
  2026-12-12, widened 2026-12-15).** Characters, buildings, props, furniture
  and the painted textures are generated (concept image → 3D service) and
  used as delivered, texture included. New ones reuse the shared style line
  in the existing recipes so they match. Its recipe —
  concept image, prompts and settings, the service's unedited file — is
  committed under `art/generated/<name>/`, and `art/blender/generated.py` is
  the only thing that turns it into `godot/assets/models/<name>.glb`. Never
  hand-edit one; change the recipe. Prompts sent to a service describe the
  model only — nothing about the author or the project. API keys are read from
  the author's own file at call time and never enter the repo or a log.
- **Painted textures come from `art/painted/`** (`bake_ground.py`,
  `textures.py`, sources and prompts in `src/`); never hand-save one.
- **Everything else comes from scripts.** Every other model is produced by a Blender Python
  script under `art/blender/` and exported to glTF. A model that exists only as
  a hand-saved file is not in the repo. Animation is by rig or by code, never by
  swapping meshes per frame.
- **UI stays 2D and stays as mocked.** The UI canvas remains 640×360 logical
  units, scaled to the window; the 3D world renders at the window's resolution
  behind it. Flat fills, hard edges, palette-locked, per `design/UI_BRIEF.md`.

## Code conventions

- GDScript: typed everywhere (`var x: int`), signals via `EventBus`, node paths via
  `%UniqueName` or exported NodePaths — never brittle absolute paths.
- Scenes: one scene per logical entity; `snake_case` filenames; scene root script
  matches scene name.
- Server TS: no `any` on new code; pure functions for validation logic so they're
  unit-testable; every opcode handler validates before mutating.
- Commits: one milestone sub-task per commit, message prefixed with the milestone
  id (`M2: beach colliders follow tide phase`).

## Testing law

- Harness navigation targets named `TestMarker3D` nodes; timed movement legs are
  forbidden (they break when a prop moves).
- Synthesized-input checks prove systems, not feel. Feel parameters (speeds,
  timings, deadzones) are tuned only via logged human playtests
  (`PLAYTESTS.md`); do not silently change them based on automated runs.
- **When a deliberate design change contradicts a test's letter, reinterpret
  the test toward the intent it was defending** — never delete the guard, never
  let a dead assertion block shipped design. Flag the judgment in `STATUS.md`
  and keep the change revert-clean.

## Definition of done (every task)

- Meets the acceptance criteria listed for it in `PLAN.md` — literally, as written.
- Works with gamepad only (unplug the mouse).
- Works in BOTH play modes: two instances online, and one instance with two pads.
- No client-side mutation of shared state snuck in.
- `godot --headless --check-only` passes (script errors) and `tsc` compiles clean.

## UI mock gate (author-in-the-loop)

Five screens have visual reference mocks that the AUTHOR produces in Claude
Design using `design/UI_BRIEF.md`. They land as PNGs in `design/ui/`:

| Screen | Expected file | Needed by |
|---|---|---|
| Radial crafting menu | `design/ui/radial_crafting.png` | M4 |
| Milestone board | `design/ui/milestone_board.png` | M5 |
| Keeper's log book | `design/ui/keepers_log.png` | M6 |
| Letter / bottle reader | `design/ui/bottle_reader.png` | M6 |
| Title & session flow | `design/ui/title_session.png` | M7 |

Rule: **before implementing any of these screens, check the file exists.** If it
is missing, do NOT invent the design and do NOT skip ahead into that screen's UI
tasks. Instead, pause that task and prompt the author with the exact
instructions in `PLAN.md` §"UI mock checkpoint" (tell them which file is
missing, where the brief is, and where to export). Non-UI tasks in the same
milestone may proceed while waiting. Preferred mock format is the Claude Design **.dc.html export** (it carries
exact hexes and the d-pad order notes); accept `.png` as fallback — same
filenames, either extension. When the mock exists, implement to match its
layout, hierarchy, focus behavior, and palette, adapted to 640×360 — visual
simplification is fine; structural deviation is not.

## Session protocol

Two documents carry state between sessions, and they have different owners.
Writing to the one you do not own is how they start disagreeing.

- **On session start:** read `NEXT.md` and `STATUS.md` before touching code.
  Execute `NEXT.md` top-down.
- **On session end (or when a pause is requested):** regenerate `STATUS.md`
  from evidence — runs made this session, not recollection — in the
  established format; update `NEXT.md` item states; commit both.
- **`STATUS.md` is written by the implementation session only.**
  **`NEXT.md` is written by the planning session only**, with item state
  markers the one exception the implementation session may touch.
- Mark each `NEXT.md` item `[DONE]`, `[BLOCKED: why]` or `[SKIPPED: why]` in
  place. Never delete an item. When every item is terminal, say so in
  `STATUS.md` and await a new `NEXT.md`.
- If an item conflicts with this file or with reality, mark it `[BLOCKED]`
  with one sentence and continue. Do not improvise around it.
- **Push `main` to `origin` at session end.** Work that exists only on one
  machine is one disk failure from not existing.

### STATUS.md provenance

`STATUS.md` is a claim about the world, and the expensive failures are the
claims that were true once. So every factual claim carries its provenance:

- **`[VERIFIED <date>]`** — re-proven by a run *this session*.
- **`[CARRIED]`** — inherited from a previous STATUS and NOT re-proven. A
  carried claim is a lead, not a fact.
- **Any AC whose measurement apparatus changed since its last pass reverts to
  `UNVERIFIED` automatically, until it is re-run.** A passing test that was
  edited is not a passing test — it is an untested test that used to pass.

That last rule exists because it has already bitten: M8 AC1 read PASS for days
against a binary nobody had built.

## Things you must NOT do

- Don't invent content (item names, dialogue, recipe values) beyond what
  `PLAN.md`/`DESIGN.md` specify — stub with `TODO_CONTENT` markers instead. The
  bottles and the closing beat are personal; the author writes those.
- Don't add damage, hunger, death, or anything that takes away progress or
  banked inventory. Demanding, never cruel. Challenge comes from exactly three
  places — two-person jobs, tide pressure, storm nights (DESIGN.md §5) — and a
  fourth needs the author's say-so.
- Don't optimize prematurely; two players and a crab do not need spatial hashing.
- Don't upgrade engine/server versions mid-milestone.

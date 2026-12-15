# PLAN.md — implementation ladder

Work top to bottom. Each milestone is shippable and verified by its acceptance
criteria (AC) before moving on. `CLAUDE.md` rules apply to every task. Content
values marked here are canonical for the MVP; anything not specified gets a
`TODO_CONTENT` stub, not an invention.

Locked decisions: top-down 3/4 perspective · couch AND online co-op from day one
(keeper-slot model) · PC now, console-ready posture · controller-first ·
640×360 integer-scaled pixel art · palette per DESIGN.md §6.

---

## M0 — Boot & backbone

Stand up the whole pipe end to end with debug visuals only.

Tasks:
- Repo hygiene: Godot 4.3 project boots at 640×360 integer scale; input map
  defines `move_left/right/up/down`, `interact`, `cancel`, `use_tool`,
  `menu_radial`, `menu_pause` + `p2_*` mirrors (pad device 0 and 1).
- `docker compose up` starts Nakama + Postgres; `nakama/` TS builds with `tsc`
  and the `lighthouse` match registers (see `nakama/main.ts`).
- Install nakama-godot addon; implement the TODOs in `godot/autoload/net.gd`:
  device auth, socket, join-or-create world match via RPC `join_world(world_code)`.
- Keeper slots: joining client claims `keeper_a` or `keeper_b` (or BOTH for couch
  mode) via join metadata; match tracks slot→connection mapping.
- Debug scene: labels showing connection status, claimed slot(s), tide phase.

AC:
- [ ] Two Godot instances on one PC both join world code `TEST01`; each claims a
      different slot; both debug labels show the same tide phase value.
- [ ] Killing one instance and rejoining restores its slot within 5s.
- [ ] One instance started in couch mode claims both slots successfully.
- [ ] `tsc` clean; `godot --headless --check-only` clean.

## M1 — Keepers exist and move

- Player controller: 8-dir top-down movement, stick + d-pad, accel/decel tuned
  cozy (max ~90 px/s), pixel-snapped camera following the local keeper.
- Couch mode: both keepers in one instance, pad 0 and pad 1; shared camera frames
  both (midpoint + zoom-to-fit between 1.0x and 1.5x, clamped to room bounds).
- Position sync: local keeper sends position at 10Hz (unreliable channel is fine);
  remote keeper interpolates. Positions are presentation, not command-validated.
- Placeholder keeper sprites: two silhouette-distinct 16×24 stand-ins using
  palette ramps (yellow coat A, red-scarf-forward B). Y-sort enabled.

AC:
- [ ] Online: each instance moves its own keeper; the other's mirror moves
      smoothly (no teleporting at 10Hz).
- [ ] Couch: both pads move their own keeper simultaneously; camera keeps both
      on screen across the test room.
- [ ] Gamepad-only playable; no mouse handler exists in the player path.

## M2 — The tide is real

- Server: tide loop per `match_handler.ts` (8-min cycle) broadcasting phase +
  normalized t; pause when zero keepers present.
- Client: `TideClock` interpolation; **sky/ambient tint driven by the DESIGN §6
  dusk ramp indexed by tide t** (this IS the tide UI); a CanvasModulate or
  equivalent applies it.
- Beach test scene: three shore zones (sandbar/mid-beach/yard) whose access
  colliders enable/disable by phase per DESIGN §2 table; "caught by water" =
  fade + teleport to yard + 20s slow-walk, keep inventory.

AC:
- [ ] Phase flips appear on both clients within 500ms of each other.
- [ ] Sky tint visibly progresses LOW→HIGH and reads as time passing.
- [ ] Standing on the sandbar at the MID flip triggers the gentle catch; nothing
      is lost; both clients see the caught keeper reappear at the yard.
- [ ] With no keepers connected, server tide t does not advance.

## M3 — Gather → shared inventory

- `GATHER` command end-to-end: interactable resource nodes (driftwood, kelp,
  brass_scrap, glass_shard) with per-node yields defined server-side; node
  depletion + respawn rolls on tide-cycle boundaries (spawn tables).
- Context-sensitive interact prompt (world-space, shows action + button glyph).
- Shared inventory UI: controller-grid, opens with `menu_radial` hold or
  `menu_pause`→Inventory; both keepers see the same counts live.
- Content files: `godot/content/items/*.tres` for the four items above (+ icons
  as palette-correct 12×12 placeholders).

AC:
- [ ] Keeper A gathers 3 driftwood; keeper B's inventory shows +3 within 500ms,
      both modes.
- [ ] A depleted node visibly empties on both clients and respawns after the
      configured number of cycles.
- [ ] Spamming interact during flight of a prior command does not double-grant
      (server-side idempotency per node per roll).
- [ ] Inventory fully navigable by d-pad; focus visible; cancel closes.

## UI mock checkpoint (read at M4, M5, M6, M7)

The five UI screens are implemented from author-made mocks (see CLAUDE.md
"UI mock gate" for the file table). When a required PNG is missing, pause the
UI task and print this prompt to the author, filling in the blanks:

> **Mock needed before I build the {screen name}.**
> 1. Open Claude Design and start (or continue) the Lighthouse Keepers UI project.
> 2. Paste `design/UI_BRIEF.md` if you haven't already, then say:
>    "Design screen {N} ({screen name}) as a 1280×720 artboard per the brief."
> 3. Iterate until you're happy (watch for the two failure modes the brief
>    names: web-app polish and off-palette colors).
> 4. Export the artboard as PNG to `design/ui/{expected_filename}` in this repo.
> 5. Tell me "mock ready" and I'll implement it adapted to 640×360.
> Meanwhile I'll continue with: {list the non-UI tasks you can proceed with}.

Never invent these five screens without their mock. All other UI (debug labels,
placeholder HUD, prompts) does not need mocks — build it directly per the
controller-first law.

## M4 — Craft & cook

- `CRAFT` command with stations: workbench (craft) and stove (cook). Recipes:
  `patch_kit` (3 driftwood + 1 kelp), `lamp_oil` (2 kelp + 1 fish_stub),
  `chowder` (TODO_CONTENT values) — server-authoritative tables mirror `.tres`.
- Radial crafting menu at station: hold `interact` at station opens radial;
  stick selects, release confirms; shows affordability from `WorldState`.
  **GATE: requires `design/ui/radial_crafting.png` — see UI mock checkpoint.**
- Recipe unlock via flags (`unlock_flag` on RecipeDef) — locked recipes render
  as "???" silhouettes.

AC:
- [ ] Craft succeeds only when affordable; inputs decrement + output increments
      on both clients atomically (never a frame with both states wrong).
- [ ] Unaffordable recipe visibly disabled; selecting it does nothing server-side.
- [ ] Radial is stick-only operable; also d-pad operable.

## M5 — Restoration milestones (the hearth)

- `ADVANCE_STEP` end-to-end with `MilestoneDef`: MVP chain `clear_hearth` →
  `fix_stairs` → `repair_glass` → `restore_lens` → `relight_lamp` (costs in
  DESIGN §7; exact numbers: clear_hearth 4 driftwood; fix_stairs 6 driftwood +
  1 patch_kit; repair_glass 3 glass_shard + 1 patch_kit; restore_lens 3
  brass_scrap + 2 glass_shard; relight_lamp 2 lamp_oil).
- Visual state machine on the tower scene: each completed milestone swaps/enables
  its layer (cold hearth → lit fire glow, broken → fixed stairs, etc.), driven by
  flags, warm-palette only for the lit states.
- Milestone board UI in the tower: shows chain, next step, costs, controller-nav.
  **GATE: requires `design/ui/milestone_board.png` — see UI mock checkpoint.**

AC:
- [ ] Completing `clear_hearth` lights the fire on BOTH clients within 500ms and
      persists across full server restart (Nakama storage).
- [ ] Steps enforce order server-side (cannot fund `repair_glass` before
      `fix_stairs` even with resources).
- [ ] Each visual state uses warm ramp only where DESIGN's warm/cool law allows.

## M6 — Story & the crab

- `READ_BOTTLE` end-to-end with `BottleDef` spawn rows: bottles wash in on cycle
  boundaries respecting `min_tide_cycle` + `requires_flag`; reading opens a
  controller-paged letter UI and sets flags. Ship 3 bottle stubs with
  `TODO_CONTENT` text markers (the author writes the real letters).
- NPC framework + Hermit Crab stage 1–2: proximity talk (`interact`), stage
  advances on flag conditions, hands out `unlock_flag` recipes. Dialogue box:
  button-advanced, portrait slot, no timers.
- Keeper's log v1 (`LOG_SESSION`): on session end (both keepers gone 60s or
  explicit "turn in" at the bed), server assembles an entry from that session's
  completed flags/milestones using template strings; log book UI lists entries.

AC:
- [ ] A bottle spawns only when its cycle+flag conditions hold; reading it on one
      client marks it read for the world (no double-reads).
- [ ] Crab stage 2 recipe appears in the radial only after its flag sets.
- [ ] Ending a session writes exactly one log entry; reconnecting shows it in
      the book on both clients.
- [ ] All three UIs (letter, dialogue, log) pass the unplugged-mouse test.

## M7 — The lamp (vertical slice complete)

- Generalize the gate: `TANDEM(gate_id)` opcode replacing LIGHT_LAMP; gate fires
  when both slots submit within a 10s window; partial submission shows "waiting
  for your keeper" shimmer on the other client (and on the other half of the
  couch screen).
- The relight sequence: both keepers at the crank → tandem gate → scripted beat:
  lamp room floods warm, beam sweeps the water (shader or animated sprite),
  `lamp_lit` flag, log entry, closing text stub (`TODO_CONTENT` — the author
  writes this one to her).
- Title/session flow polish: world code entry, slot pick, couch/online toggle —
  all controller-first.
  **GATE: requires `design/ui/title_session.png` — see UI mock checkpoint.**

AC:
- [ ] Gate does NOT fire with one keeper, in either mode; fires within 500ms of
      the second submission.
- [ ] Full Session-1-through-5 playthrough possible: boot → join → gather →
      craft → all five milestones → tandem relight → log shows the story, using
      only gamepads, in both play modes.
- [ ] Fresh checkout + `docker compose up` + documented steps reproduces all of
      the above (see Runbook).

## POST-SLICE LADDER (re-planned after the M0–M7 report)

Slice findings drive M8–M11. Standing order: merge `m0-boot-backbone` to main
first (re-run the M7 AC checklist on the merge result before anything else).

## M8 — Playtest build & feel tuning

Nothing new; make the slice *playable and tunable by humans*.

- Tuning overlay (debug menu, controller-nav like everything else): live-adjust
  walk speed, camera smoothing, tide cycle length, radial deadzone. Values
  persist to a local `tuning.cfg`; final numbers get committed as the new
  defaults after playtests.
- **Feel-test room**: a story-free scene (no bottles, no milestones, no crab)
  with movement space, tide-gated zones, a test crank for tandem timing, and
  props to weave around. This is the AUTHOR-AND-SPOUSE playtest space — it
  exists so feel can be tuned together without spoiling Session 1–5 content.
- Windows export preset + one-command build so playtests don't need the editor.
- Test harness refactor (slice finding): autowalk routes target named
  `TestMarker` nodes, never timed legs. Re-point existing routes.

AC:
- [ ] Full-content playthrough runs from a built .exe, not just the editor.
- [ ] All four tuning values adjustable mid-session from a pad; a changed value
      visibly applies within 1s; values survive relaunch.
- [ ] Feel-test room contains zero story content (grep: no BottleDef,
      MilestoneDef, or NPC references in its scene).
- [ ] Moving any test-room prop 40px breaks no harness test.
- [ ] At least one two-human playtest logged in `PLAYTESTS.md` (date, mode,
      tuned values, top 3 friction notes). The author runs this; Claude prompts
      for it and blocks M9 content-tuning tasks until the file has an entry.

## Pre-M11 parked work

- **Log event tape** — the keeper's log has authored FLAVOR lines for gathering,
  crafting and being caught, plus SOLO variants, but none can fire: the match
  records only `milestone:`, `bottle:`, `npc:` and `gate:` events, and a log
  entry carries no count of how many keeper slots were active. Needs
  `gather:` / `craft:` / `caught:` events plus an active-slot count on the
  entry. Authored content is already in `content/log/entries.tres` waiting for
  it. NOT scheduled — do not build it as part of M9 or M10.

## M9 — Slice debt (the three real findings)

- **The arrival** (fixes the empty first session): new worlds initialize with
  scripted shore state at cycle 0 — wrecked crates of your own belongings on
  the beach (narratively: what's left of the city life washing in), 1 bottle
  pre-spawned, resource nodes pre-rolled. Implemented as an `arrival` spawn
  table applied in `loadWorld()` when creating a fresh world. Session 1 must
  have story in reach within 60 seconds of spawn.
- **Keepers stay warm at HIGH tide** (DESIGN §6 law): keeper sprites exempted
  from full ambient modulation + a small warm lantern halo that scales up as
  the sky ramp darkens. The find-the-human-by-warmth law must hold in the
  darkest phase.
- **Bottle pacing**: bottles may also roll on phase boundaries (not just full
  cycles) when a story flag is "hungry" (next chapter unlocked but unspawned),
  so story never starves behind the tide clock.

AC:
- [x] Fresh world: a readable bottle and gatherable arrival crates exist at
      spawn; the "reach the story in 60s" walk is verified by harness.
      *(`verify_m9.sh` AC1 — reached in 6.94s.)*
- [x] Screenshot harness at HIGH tide: keeper sprite luminance stays within
      warm-ramp range while environment drops; both keepers distinguishable.
      *(`verify_m9.sh` AC3 — warm pixels read 81 luminance above the shore.)*
- [x] With chapter 2 unlocked and unspawned, a bottle arrives within one phase,
      not one cycle. *(`verify_m9.sh` AC4 — unlocked at cycle 1, arrived at
      cycle 1, so it came from a phase boundary and not a rollover.)*

Also delivered in this pass, from CONTENT.md's bottle_2 implementation note
rather than from the list above: the LOW-tide shoal glimmer (three flashes, a
pause, three), visible only after bottle_2 is read. `verify_m9.sh` AC2.

## M10 — Sound & sight (parallel tracks)

Audio track (direction now exists — keep it small):
- Three ambient beds crossfaded by tide phase: sea+gulls (LOW), wind (MID/HIGH),
  fire crackle inside the tower. ~10 one-shot SFX: gather, craft, place,
  milestone-complete, bottle-open, page-turn, radial tick, tandem-ready, beam
  ignition, caught-by-tide. One music decision deferred to the author:
  none / single dusk theme / theme-per-act (prompt for it, don't pick).
- Sources: CC0 packs (freesound, Sonniss GDC) quantity-limited to the list
  above. No audio middleware; Godot buses (Master/Ambience/SFX) + settings
  sliders.

Art track (see ASSET_MANIFEST.md when added; keepers first):
- Replace the two keeper stand-ins with real sprite sheets (idle/walk 4-dir +
  gather), palette-locked, silhouette-distinct. Then tower interior tileset.
  Everything else stays programmer art until M11.

Music decision: **ONE dusk theme loop** (author, 2026-07-31). Not none, not
theme-per-act.

AC:
- [x] Ambience crossfades track phase flips on both clients; SFX fire on their
      events in both play modes; sliders persist.
      *(`verify_m10.sh` AC1–AC3 — 11 checks.)*
- [x] Keeper sheets pass the silhouette test (grayscale thumbnails at 50%
      scale are still tellable-apart) and the palette check (no off-ramp hexes).
      *(`tools/check_art.py`, run by `verify_m10.sh` AC4 — worst silhouette
      overlap 0.72 against a 0.85 limit; zero off-ramp hexes.)*

Both tracks are **placeholder-complete, not art-complete**: the beds and
one-shots are synthesised (`tools/gen_placeholder_audio.py`) and the keeper
sheets are drafted in code. `ASSET_MANIFEST.md` is the replacement list and
`CREDITS.md` records every source and licence.

## M11 — Content Sessions 2–5 (the real game)

The Session 2–5 beats per DESIGN §7 in full: remaining milestones' visual
states, crab stages, bottle chain (author writes final letters — TODO_CONTENT
gates remain), beach dressing, room dressing, remaining icons. Exit criteria:
a stranger-couple could play Act 1 start to finish without the editor, and the
author has run the full five-session arc in couch mode.

## V3 LADDER — the 3D world (planned 2026-12-10, after DESIGN v3)

DESIGN v3 changed two things: the world is 3D, and the game asks something of
two people. The server, the wire, the UI and the content are untouched by the
first; this ladder rebuilds the client's world layer room by room and then adds
the three sanctioned sources of challenge. The 2D rooms and their verifiers
stayed working until M15 replaced them; they were deleted in M15 slice 3
(2026-12-11) and the M0–M10 verifiers now run against the 3D world.

The 3D layer lives beside the 2D one (`godot/game3d/`, scenes suffixed `_3d`)
and reuses everything that is not presentation: `Net`, `WorldState`,
`Command`, `TideClock`, `DuskRamp`, the UI, the harness.

## M12 — The 3D feel room

The story-free tuning room, rebuilt in the v3 world. First because it is the
smallest thing that exercises every new part: scripted models, the 3D keeper,
the fixed camera, a sky and sea driven by the tide, zones, a tandem gate.

Tasks:
1. `art/blender/lk.py` (palette-locked kit, ink hull, glTF export),
   `art/blender/build_models.py`, `tools/build_models.sh`.
2. `Keeper3D`, `Interactor3D`/`Interactable3D`, `Crank3D`, `ShoreZone3D`,
   `KeeperCamera3D`, `TideSky`, `PlayableWorld3D`, `TestMarker3D`.
3. `scenes/feel_test_3d.tscn`, reachable as `--scene=feel3d`.
4. The harness steers on the ground plane in either kind of world.

Acceptance criteria (`tools/verify_m12.sh`):
- [x] AC1 Every model on disk is rewritten by `tools/build_models.sh`; the kit
      refuses a material colour that is not on the locked ramps.
- [x] AC2 `feel3d` opens in couch mode with no script errors.
- [x] AC3 The harness reaches `tm_feel_far` by marker; the tide closes the
      sandbar; the SERVER reports the catch; the keeper is set down at the safe
      return; inventory is unchanged; the camera kept both keepers in frame.
- [x] AC4 Both slots reach the crank and the server fires the gate.
- [x] AC5 Online: two instances, B sees A's mirror cross the room.
- [x] AC6 Zero story content in the room.
- [x] AC7 High water renders darker than low, with the keepers' light in it.
- [ ] AC8 **A human playtest of the 3D room is logged in `PLAYTESTS.md`** —
      the author and their partner, on the couch. Not a machine's to pass.

Feel values: `Tuning.walk_speed` is unchanged and converted (24 px = 1 m).
Camera framing (`KeeperCamera3D.NEAR_SIZE`/`FAR_SIZE`) and light energies are
first guesses and belong to the playtest.

## M13 — The island's models, and the stage they stand on

The author's instruction (2026-12-10): do not wait on the playtest — judge the
look from the running game and keep going. So M13 is judged from in-engine
screenshots by the lead, and the author keeps the last word on all of it.

Tasks:
1. Models, each from `art/blender/build_models.py`: tower (lamp and windows as
   separate objects the game lights), cottage, pier, driftwood, kelp, three
   rocks, the crab (inked, limbs separate), the island's ground.
2. The island is a height GRID plus decks, not one slope: `PlayableWorld3D`
   reads it from `island.json`, so feet, mesh and pier agree.
3. `sea.gdshader`: faceted swell, clear shallows, foam where it meets anything.
4. `scenes/island_3d.tscn` (`--scene=island3d`): the stage Act 1 is ported onto
   in M15. No story in it. `Tower3D` reads `lamp_lit` and is dark without it.

Acceptance criteria (`tools/verify_m13.sh`):
- [x] AC1 Every model is rewritten by the build; the ink outline is on
      `keeper_a`, `keeper_b` and `crab` and on nothing else.
- [x] AC2 `island3d` opens; the lamp is dark; at most three warm lights.
- [x] AC3 The harness tours tower → home → pier head → pier end by marker and
      ends standing on the deck; the camera holds both keepers throughout.
- [x] AC4 Setting `lamp_lit` on the server lights the tower on the client, and
      the lamp is one of three lights, not a fourth.
- [x] AC5 Online: B sees A's mirror walk the pier, at deck height.
- [x] AC6 No story content.
- [x] AC7 Five screenshots written; night darker than dusk; a lit lamp
      brighter than an unlit night.

Still owed inside M13 (not started): keeper faces/hands and a carry pose,
resource nodes, stations, the hearth and tower INTERIOR, a walk cycle better
than swinging limbs. `ASSET_MANIFEST.md` still lists sprites and needs
rewriting as a model list.

## M14 — The two-person carry

The first sanctioned source of challenge (DESIGN §5), as a mechanic with no
content attached: a heavy crate in the feel room and a mark to set it on.

Rules — the lead's calls, all revisable by the author:
- Each keeper takes an end with `interact`. One keeper alone tilts it and goes
  nowhere. With both holding it lifts and rides between them.
- Either keeper pressing `interact` again sets it down where it is. Walking
  more than the tether (3.4 m) apart sets it down for you.
- Carrying is slower (`Keeper3D.CARRY_SPEED_SCALE` 0.6 — a feel value, a guess).
- Set down on its mark, it is placed: a flag is granted and it stays.
- It is never lost, never reset, and the world remembers where it was left.

The server owns all of it (`CARRYABLES`, `world.carry`, `CARRY_ASSIST
{object_id, slot, hold}`). It reads the relayed poses only to answer "are you
near it" and "where is the middle of you two".

Acceptance criteria (`tools/verify_m14.sh`):
- [x] AC1 One keeper cannot lift it; walking off lets go; it has not moved.
- [x] AC2 Couch: two keepers carry it to the mark; the server grants the flag
      once; the carry leg is measurably slower than a walk.
- [x] AC3 Pulling apart sets it down between them — not home, not gone.
- [x] AC4 A client joining later finds it where it was left.
- [x] AC5 Online: an end each from two connections; both instances agree.
- [x] AC6 Payload shape in sync; no client writes `WorldState.carry`; `tsc`
      clean; no script errors.

Not in M14: what Act 1's keepers actually carry and what it earns them
(TODO_CONTENT — the author's), the tide taking back a thing left on the
sandbar, and any carry on the island.

## M15 — Act 1 in the 3D world (absorbs M11)

Port beach and tower to 3D on the M13 models, with tide pressure that makes
the low-water window a real decision. Content authority: the author's
instruction of 2026-12-10 — the lead may create and decide story. New text is
recorded in `CONTENT.md` under "Lead-authored content"; the author's own text
is never edited, and the [PERSONAL] final card stays the author's.

### Slice 1 — the tide matters, and Elio's sea chest (DONE)

- The island's shore floods by distance inland, not by boxes: a local keeper
  on covered sand reports it, the server rules on it (`CAUGHT`, unchanged).
  The pier is above it.
- `sea_chest`: on the west sandbar; an end each to the cottage door. Left on
  sand the tide covers, or in your hands when it catches you, it goes back to
  where it lay. Home, it grants `second_lantern` (keeper B's light) and the
  lens's price in brass and glass — a shortcut, not a gate.
- The server mirrors the island's shore as one function (`ROOM_INLAND`).

Acceptance criteria (`tools/verify_m15.sh`), all passing:
- [x] AC1 Before the chest, the island has one lantern, and the chest is on the bar.
- [x] AC2 Couch: carried home; flag granted once; B's lantern lights; the
      basket gains 3 brass scrap + 2 glass shards; still at most three lights.
- [x] AC3 Left on the bar at mid water: taken back, keepers caught, nothing lost.
- [x] AC4 Caught while carrying: it comes down and the sea takes it back.
- [x] AC5 A keeper on the pier at mid water is not caught.
- [x] AC6 Online: both instances agree it is home and B's lantern is lit.
- [x] AC7 Log sentence exists; CONTENT.md records it as lead-authored; the
      [PERSONAL] card is untouched; server and terrain agree on the shore.

### Slice 2 — everything the 2D rooms had, in 3D (DONE)

Author's instruction, 2026-12-11: "recreate everything from 2d into 3d".

- **Three rooms**: `island3d` (outside), `tower3d` and `cottage3d` (inside).
  Interiors are cutaways lit by their own fires. A `Doorway3D` asks the session
  to swap rooms, exactly as the 2D door did; you come out at the door you used.
- **On the island**: all 13 gathering spots, the three bottles, the crab as an
  NPC, the shoal glimmer, both doors.
- **In the tower**: the milestone board, the bed, the crank, and the five
  restorations as before/after model parts driven by flags.
- **In the cottage**: the stove and the workbench (they stood in the yard in
  2D; a stove belongs indoors — lead's call).
- The UI (wheel, board, reader, dialogue, log) is the 2D UI, unchanged.
- Starting from the title screen enters the 3D island. Sessions started by
  flags still default to the 2D beach, which M0–M10's verifiers are written
  against.

Acceptance criteria (`tools/verify_m15_act1.sh`), all passing:
- [x] AC1 13 gathering spots and 3 bottles are on the island; gathering fills the basket.
- [x] AC2 The crab talks; a bottle is read to its end and leaves the sand.
- [x] AC3 Through the cottage door; kelp becomes tea at the stove.
- [x] AC4 Into the tower; sealing a step lights the hearth; the bed opens the log.
- [x] AC5 Both keepers on the crank relight the lamp; the tower is lit outside.
- [x] AC6 In by a door, out by the same door, for both buildings.
- [x] AC7 The shoal glimmer is dark until bottle 2 is read, then flashes at low water.
- [x] AC8 Online: one keeper goes in, the other's screen stops drawing them.
- [x] AC9 Title enters 3D; no shared-state writes; no errors.

### Slice 3 — retire the 2D rooms (DONE 2026-12-11)

Port the M0–M10 verifiers to the 3D rooms (most routes already run there: the
marker ids are shared), make `island3d` the default scene, delete `beach`,
`tower`, `room`, `feel` and the 2D entity scripts. Then one whole Act 1 played
start to finish in 3D by the harness, and a binary rebuild.

## M16 — The weather, then storm nights

Author, 2026-12-11: "I want the environment to play a major role in this game …
really realistic, especially the waves in the ocean smashing against the shore
… rain, fog, all kinds of different weather types." DESIGN.md §2 and §6a.

### Slice 1 — weather you see and hear (DONE)

1. Server: `world.weather { kind, since }`, kinds `clear|mist|rain|gale`,
   rolled every half cycle by the pure `nextWeather` (fair first evening, no
   early gale, bad weather never follows bad), in the join snapshot and the
   save. Dev RPC `debug_set_weather {world_code, kind}` pins one.
2. Client mirror: `WorldState.weather`, `EventBus.weather_changed`.
3. `game3d/weather_rig.gd` (`WeatherRig`): eases cloud/fog/rain/wind/swell
   between kinds over 9 s; rain and its landings, mist sheets, spray, the wet
   line, wet ground, lightning. Made by `TideSky`, so every world with a sea
   has weather.
4. `game3d/sea.gdshader` rewritten: shoaling swell, shore-following breakers,
   swash, foam, refraction, caustics, rain rings. `TideSky` builds the mesh
   and hands the shader the terrain.
5. Sound: `rain` and `surf` beds layered over the existing bed by weather,
   quieter indoors; `thunder`.

**AC (machine, `tools/verify_m16.sh`):** the roll's rules; a fresh world is
fair; an unknown kind is refused; the natural roll reaches the client; each
kind settles to its values; a gale brings lightning then thunder; weather
eases, it does not switch; both online clients settle to the same gale; a late
joiner joins it; rain is heard indoors at the indoor level; a windowed gale
compiles every shader, keeps the GPU and adds no light; nothing in the rig
writes shared state.
**Not provable by machine:** that it looks right. Judged from
`.m16-evidence/*.png` by the lead; the author's eye is the real test.

### Slice 2 — weather with teeth (DONE — author: "I like it all", 2026-12-11)

Each is filed under one of pillar 1's three sources of challenge.

1. **A gale is tide pressure.** `WEATHER_SURGE` (server) / `SURGE` (island):
   two metres more beach at MID and HIGH. `floodLine(phase, weather)` is pure.
   A carryable resting in the reach is taken back when the gale arrives; a
   keeper standing in it reports `caught` on the sandbar's rule. Two metres,
   not three: three left the yard's spawn 0.6 m from the water at high tide.
2. **Bad weather pays.** `weatherTurned`: rain or a gale arriving restocks the
   pools (`fish_stub`, `smooth_stone`); a gale ENDING restocks `driftwood`,
   `kelp`, `brass_scrap`, `glass_shard`, and the evening's log gets
   `weather:gale`.
3. **Mist is a two-person job.** No rule: the mist sheets thin to nothing
   within ~2.5 m of a keeper and are whole by ~10 m, and are lit by the lamp
   and lanterns. Whether that is ENOUGH to make one keeper guide the other is
   a feel question no machine can answer.

**AC (machine, `verify_m16.sh` AC7):** the flood line per phase and weather; a
spot 12 m inland is dry at MID when fair and catches a keeper in a gale; rain
does not bring driftwood, a blowing gale does not, a gale that has ended does,
and the server did it; the log has the line.

### Slice 4 — the storm night (DONE — author: "Yes build the storm night", 2026-12-11)

The set piece pillar 1 reserved (DESIGN §5, source 3).

- **When:** the lamp is lit, BOTH keepers are present, and a gale arrives on
  HIGH water. At most one evening in three (`STORM_EVERY_CYCLES`), counted
  from the night the lamp was lit; when one is due, a high water brings it
  35% of the time. A keeper alone is never given one.
- **What it asks:** the flame drops (`WorldState.storm.flame`, the server's).
  One keeper works the **oil pump** at the tower's foot — a stroke of the
  button every couple of seconds — and it only lifts while there is oil in
  its filler. The other carries **cans of oil** from Elio's store by the
  cottage, one at a time, across the yard. Opcode 13 `STORM {slot, act}` with
  `can`, `pour`, `pump`; the server checks the keeper's pose is at the thing.
- **The only meter is the lamp.** It dims and gutters with the flame; the
  beam dims with it. No HUD.
- **Losing:** the flame reaches zero → `lamp_lit` goes false. Nothing else
  changes; the crank relights it as it always did. Caught by the surge with a
  can in hand, the can is lost (not the keeper's progress).
- **Winning:** held to the end → `storm_held`, and `bell_rope_01` appears on
  the sandbar, once ever (item `bell_rope`, Act 2's first thread).
- **If somebody leaves:** the storm passes with no result.

**Changed from the design the author approved, and why.** The approved text
had one keeper inside at the crank and one fetching driftwood from the tower
door. On the couch — the way this game is actually played — both keepers
share a screen and go through doors together, so that job could not be done.
The whole night is therefore OUTDOORS: the crank became a pump at the tower's
foot, and the wood became oil (which is what the lamp burns — CONTENT.md)
fetched from a store 16 m away by the cottage, so "going out into the
weather" is a real run, a stride from the surge.

**Numbers (all guesses until a logged playtest):** storm 90 s; a full flame
alone is out in 45 s; pumped with oil it fills in 30 s; a can is 5 s of
lift; the filler holds two cans; a stroke lasts 2.5 s.

**AC (machine, `verify_m16_storm.sh`, 25 checks):** the flame arithmetic; no
storm without the lamp, with one keeper, or at mid tide; two idle keepers
lose the flame and nothing banked; a harness playing both roles holds it,
the lamp stays lit and the bell rope arrives and can be gathered; online,
both screens see one storm; no client writes, opcode in sync, no new lights.

**Not proven:** that it is fun, or the right difficulty. A harness that never
fumbles keeps the flame above 0.8; what two people do is a playtest.

### Slice 3 — polish (PART DONE 2026-12-12)

Done: wind in the grass (the island carries one `blade` and a list of where
blades stand; `weather_rig.gd` plants them as a `MultiMesh` and leans each
from code — no shader, see CLAUDE.md);
the keepers' scarf tails hinge and stream downwind; rain runs down the cottage
window from inside (`RainPane` marker + `rain_pane.gdshader`); the lamp's beam
shows in mist and rain as a cone riding the spot light (a mesh, not a light).
`verify_m16.sh` AC5 (grass) and AC8 (window).
The tower's window takes rain too once it is glazed (2026-12-12).
Owed: coats do not move, only scarves; cloud shadow crossing the island at dusk; snow or hail
if the author wants more kinds.

## ACT 2 LADDER (approved shape, 2026-12-12 — `design/ACT2_OUTLINE.md`)

Feel first, then place, then story — the order Act 1's 3D rebuild took.

- **M17 — The boat on the water. BUILT 2026-12-12** (`tools/verify_m17.sh`).
  A test sea with no story (`--scene=sea3d`): one rows, one sits in the bow
  with the light; one keeper alone can hang their lantern on the bow and go
  slower. Couch and online. No tide window yet, no grounding penalty.
  - `BOAT` is **opcode 14**: `{ boat_id, slot, seat: "oars"|"bow"|"ashore" }`.
    The server owns who sits where and where she lies when nobody rows; while
    somebody rows she is where the rower's pose is (the carry's trust, reused).
    You board from within reach of her and step off only at a landing.
  - One stick, one button: the stick says where to go and she comes round to
    it; the button is take the oars / sit in the bow / step ashore.
  - She needs 0.3 m of water. Rocks bite only when the tide leaves less than
    0.9 m over them, so high water is safe and low water is not — the tide
    window M19 needs falls out of this for free.
  - Feel numbers (speed 3.2 m/s, alone ×0.6, turn, way) are the lead's first
    guesses: tuned by playtest only.
  - Not as planned: rocks do NOT show "only in the lantern's light" — they are
    faint shapes under the water at dusk and at night, with or without it, and
    the lantern lights very little water. Making the dark sea hide them, so
    that the bow light is what finds them, is M19's job and is unsolved.
- **M18 — The slip and the boat chain. BUILT 2026-12-12**
  (`tools/verify_m18.sh`). Elio's slip, east of the tower; the hull in five
  states (keel and ribs → planking → pitch → oars → bow bracket); the launch
  as a two-person carry, or alone on the rollers, slower.
  - Five milestones in a second chain (`MilestoneDef.chain = "boat"`), opened
    by `lamp_lit`, costing existing items only. Elio's plans at the slip open
    the SAME board screen on that list (header "ACT TWO · THE BOAT"): same
    layout and focus order as the mock, different steps. Lead's call.
  - `CarryDef` gained `requires_flag`, `solo` and `floats`. A solo carry goes
    ahead of the one keeper at 0.3× walking speed (two: 0.6×).
  - Set on the slip's foot (dry only at LOW water) she is `boat_launched`, and
    `elios_boat` in `BOATS` lies at the pier end, boardable.
  - A keeper holding something can now always set it down without turning to
    face it (`Interactor3D`): applies to the sea chest too.
  - `debug_grant` RPC (dev only) so late mechanics can be tested without an
    hour of gathering.
  - Not done: on the island the sea inside the room is a few metres wide, so
    she can be boarded but there is nowhere to row. Rowing out is M19.
- **M19 — Crossing the shoal. SLICE 1 BUILT 2026-12-15**
  (`tools/verify_m19.sh`, 26 checks). Planned: the channel and its tide
  window; `ENTER_ZONE` (opcode 12); grounding sets the boat back at the pier
  with its cargo; mist takes two, a gale closes the sea; the beam as the way
  home.
  - Built: a second place, `shoal3d` (`scenes/shoal_3d.tscn`, model
    `shoal_room`): a sand bar that dries at low water, one winding channel
    through it, sixteen rocks on its flanks, the wreck at the west end (seen,
    not landed on — that is M20).
  - A boat can lie in more than one place (`BoatRest.r`) and has `passages`.
    Rowing south off the island's pier end takes her to the shoal; rowing east
    off the shoal brings her to her berth. No button: she is rowed the way it
    leads. `ENTER_ZONE` is sent by the rower's client and validated by the
    server (at the oars, at the passage, sea open to this crew).
  - The author's rule is `passageRefusal` on the server and is told to the
    keepers at the pier: alone in fair daylight; two in mist or at night
    (HIGH water); nobody in a gale.
  - The screen goes with the boat (the whole screen on one machine; each
    machine with its own keeper online). Lead's call: on one screen she will
    not put out with only one of two local keepers aboard.
  - The tide window: at LOW the bar is dry and only the channel carries her;
    from about mid-tide she goes over the bar anywhere.
  - Never lost: a boat left empty where nobody can walk to her comes home on
    the tide (server), and is at her berth when they next look.
  - NOT built (slice 2): grounding sets nothing back yet — she just stops;
    the weather does not turn while you are out (a gale arriving mid-crossing
    changes nothing); the dark sea does not hide the rocks, so the bow light
    still has no real job; the beam is not yet the way home; nothing to carry.
  - Feel values (the bar's height, the channel's width, the 22 m frame at
    sea) are the lead's first guesses.
- **M20 — The wreck.** A third place, reached by boat: foredeck, deckhouse,
  hold, each with its tide zone; the camp; the three wreck pages (author's
  edit first); salvage; the catalogue shelf in the tower.
- **M21 — The gull and the seal**, and the crab's third stage.
- **M22 — The bell.** Windlass (a held two-person job), the carry down the
  deck, the heavy row home, the hanging, the ring (`TANDEM`), the answer, the
  closing log line. Needs `bell_rope` (already earned by a held storm).

Done ahead of the ladder: the wreck's first-pass model stands on the shoal
(M13, 2026-12-12).

## Act 2 pre-decisions (locked now, implemented later)

- **Zone authority**: Act 2 introduces coarse position truth — an `ENTER_ZONE`
  command (**opcode 12**) marking which named zone each SLOT occupies. This was
  planned as opcode 9, but the slice spent 9/10/11 on `CAUGHT`/`TALK`/`CLAIM`;
  12 is reserved for it in both `command.gd` and `match_handler.ts` (the boat's
  seats took 14 in M17; next free is 15). Enough to
  validate "who is rowing" and boat tandem gates; full position authority stays
  out. Do not implement before the boat exists.
- Audio direction above is Act-1-scoped; boat/storm audio re-planned with Act 2.

---

## Runbook (environment)

- `cd nakama && npm i && npx tsc` → outputs `build/index.js`. Do this FIRST:
  compose mounts `nakama/build/` at `<data>/modules`, and Nakama refuses to
  start if the entrypoint is missing.
- `docker compose up -d` → Nakama console at `http://127.0.0.1:7351`
  (admin/password per compose), game socket `7350`.
- Godot: open `godot/`, run scene `scenes/boot.tscn` (the nakama-godot addon is
  vendored under `godot/addons/`). Running with no flags gets the title screen;
  `godot --path godot -- --slot=keeper_b --world=HARBO` skips it. Couch mode:
  `--couch`, or the title-screen toggle — either way the session starts with ONE
  keeper and the second joins when a second player first presses something
  (`--couch-both` claims both up front; that is the harness path, not a human one).
- Server logs: `docker compose logs -f nakama`.
- `tools/verify_m0.sh` … `verify_m7.sh` run each milestone's acceptance criteria
  and write evidence to `.m0-evidence/` … `.m7-evidence/`. Each run uses a fresh
  world code, so they are safe to re-run.

## Open items intentionally deferred

Steam packaging, invite flow beyond world codes, storm cycles, boat systems,
save-slot management for multiple worlds, accessibility pass (remapping UI),
audio direction. Flag these if a task seems to need them — don't build them.

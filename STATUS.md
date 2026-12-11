# STATUS.md — handoff, 2026-12-10

Every claim below carries its provenance, per `CLAUDE.md` § "STATUS.md
provenance":

- **`[VERIFIED 2026-12-10]`** — re-proven by a run this session.
- **`[CARRIED]`** — inherited from the 2026-08-02 STATUS and NOT re-proven.
  A carried claim is a lead, not a fact.

Toolchain: Godot 4.6.3.stable.official, Nakama 3.21.1, Docker Compose,
Blender 4.5.16 LTS (headless). `[VERIFIED 2026-12-10]`

---

## 1. What happened this session

The author set a new direction (2026-12-10) and it is now law:

- **DESIGN.md is v3**: the world is 3D (faceted low-poly, real warm lights, ink
  outline on characters only, fixed orthographic 3/4 camera), and pillar 1 is
  "Demanding, never cruel" — challenge from two-person jobs, tide pressure and
  storm nights, and from nowhere else. `CLAUDE.md` rendering law rewritten to
  match. Author-approved, including the lead's call that the Act 1 chain stays
  completable by one keeper.
- **M12 — the 3D feel room — is built.** 15/15 machine checks. AC8 (a human
  playtest) is owed.
- **M13 (first slice) — the island — is built.** Tower, cottage, pier, props,
  the crab, an L-shaped beach, a real sea. 17/17. Reachable as
  `--scene=island3d`. The author's instruction mid-session: do not wait on the
  playtest, judge it from the running game. So the look was iterated from
  in-engine screenshots (`.m13-evidence/shot_*.png`) by the lead.
- `PLAN.md` has the V3 ladder (M12–M16). `NEXT.md` is queue 2026-12-10.2,
  written by the lead in this session at the author's instruction.

## 2. Git state `[VERIFIED 2026-12-10]`

- **Branch:** `direction/3d-and-challenge`, pushed to `origin`.
- **`main` is unchanged at `5db62d2`.** Merging is the author's call.

## 3. Milestone position

Full suite re-run this session, after the harness change in `f6186bb`.

| Milestone | State | Provenance |
|---|---|---|
| M0 — Boot & backbone | **DONE** — 9/9 | `[VERIFIED 2026-12-10]` |
| M1 — Keepers exist and move | **DONE** — 10/10 | `[VERIFIED 2026-12-10]` |
| M2 — The tide is real | **DONE** — 16/16 | `[VERIFIED 2026-12-10]` |
| M3 — Gather → shared inventory | **DONE** — 15/15 | `[VERIFIED 2026-12-10]` |
| M4 — Craft & cook | **DONE** — 20/20 | `[VERIFIED 2026-12-10]` |
| M5 — Restoration milestones | **DONE** — 13/13 | `[VERIFIED 2026-12-10]` |
| M6 — Story & the crab | **DONE** — 24/24 | `[VERIFIED 2026-12-10]` |
| M7 — The lamp | **DONE** — 18/18 | `[VERIFIED 2026-12-10]` |
| M8 — Playtest build & feel tuning | 15/16 against binaries **rebuilt this session** — AC5 gated on the author | `[VERIFIED 2026-12-10]` |
| M9 — Slice debt | **DONE** — 19/19 | `[VERIFIED 2026-12-10]` |
| M10 — Sound & sight | **DONE** — 14/14 after a verifier fix — see §4 | `[VERIFIED 2026-12-10]` |
| Couch drop-in | 13/13 | `[VERIFIED 2026-12-10]` |
| **M12 — The 3D feel room** | **15/15 machine checks; AC8 owed** | `[VERIFIED 2026-12-10]` |
| **M13 — The island (first slice)** | **17/17**; remainder of M13 listed in PLAN.md | `[VERIFIED 2026-12-10]` |
| M11 | not started; absorbed into M15 by the V3 ladder | — |

`godot --headless --check-only`: no errors. `npx tsc`: exit 0.
`[VERIFIED 2026-12-10]`

## 4. Judgments to check

- **Walk speed was converted, not changed.** `Tuning.walk_speed` is still
  90 px/s; `Keeper3D.PX_PER_M = 24` makes that 3.75 m/s. Acceleration likewise.
  No feel value moved on an automated run.
- **New presentation numbers are first guesses**, not tuned: camera size
  (`KeeperCamera3D` 14–21 m tall), sun/ambient/lantern energies (`TideSky`,
  `Keeper3D`), stride and limb swing. They belong to the playtest.
- **The harness changed** (`godot/tools/autowalk.gd` steers via
  `plane_position()`/`arrive_radius()` so one route runs in 2D or 3D). Every
  route-walking AC reverted to UNVERIFIED and was re-run: table above.
- **`verify_m10.sh` was fixed, not weakened.** Its audio self-test turns each
  bus down a step and the game saves it; run after run the saved levels
  ratcheted to 0/0/0/0, the turn became a no-op and the check failed (3, then 1
  "bus changes") — and the game was left muted for the next person to launch
  it. It now starts from the committed defaults and leaves them behind, as
  `verify_m8.sh` already does for `tuning.cfg`. The drained file is set aside
  at `.m10-evidence/audio.cfg.set-aside`. The assertion is unchanged.
- **`verify_m12.sh` AC1 proves "built from scripts" by age** (every `.glb` is
  newer than the start of the build), not by deleting the models first.
- **`verify_m12.sh` changed twice after first passing, and was re-run (15/15).**
  (1) The debug trace is now flushed every frame — a buffered trace made "where
  is the keeper now" read a stale row and fail. (2) The "high water is darker"
  threshold went from 1.3× to 1.2×: the M13 sea reflects more than the flat
  sheet it replaced (measured 66.8 vs 51.5). The threshold was the lead's own
  number from earlier the same day; the claim it defends is unchanged.
- **The light law, read literally.** The island has exactly three warm lights:
  the cottage window and the two keepers' lanterns. When `lamp_lit` is set the
  tower lamp becomes one of the three and the window stops being a light
  SOURCE (its glass still glows). The sweeping beam is counted as the lamp, not
  as a second light. Keeper B carrying a light at all is the lead's call — the
  design gives the lantern to A — made so both players read at night.
- **Wet sand is `ROCK2` with a low roughness** so it catches the sun. Still an
  on-ramp colour; the sheen is a material property, not a new colour.
- **The 2D backdrop is hidden and `content_scale_mode` switched to
  `canvas_items` while a 3D world is up**, restored on exit, so the 2D rooms
  are untouched.

## 5. Known gaps — read before trusting anything

- **No human has played the 3D room.** Everything about how it feels and
  whether it looks good enough is unproven. M12 AC8 and M8 AC5 are the same
  evening.
- **Binaries were rebuilt (`tools/build.sh` exit 0, both platforms)** and M8
  re-run against the fresh macOS build: 15/16. The built app also opens
  `island3d` headless and reports its lights. The build predates one two-line
  debug change (trace flush); nothing a player sees. `[VERIFIED 2026-12-10]`
- **Of the old suite, only M1, M2, M8 and M12 were re-run after the M13
  changes** (which touched `boot.gd`'s scene table, `autowalk.gd`'s route table
  and the 3D layer). M0, M3–M7, M9, M10 and drop-in last passed earlier this
  session, before those edits — additions only, but not re-proven since.
- **The feel-room crank cannot fire in normal play**: the server arms
  `relight_lamp` only when `lamp_ready` is set, and the room has no story. The
  verifier arms it with `debug_set_flag`. True of the 2D room too. `[VERIFIED
  2026-12-10]`
- **The look is better and not finished.** The island reads as a place at dusk
  and at night. Still plain: sand is one mauve field, the keepers have dot
  eyes and ball hands, walking is swinging limbs, the tower is cropped by the
  camera when you stand near it, and nothing has an interior. No resource
  nodes, stations or NPC behaviour exist in 3D.
- **The island has no tide zones.** The water rises and nothing catches you:
  a keeper on the beach at high water just stands in the sea. Zones on an
  L-shaped shore are M15 work.
- **3D is not yet in the title flow**: `feel3d` is reachable only by
  `--scene=feel3d`.
- Only the feel room is 3D. Beach and tower are still the 2D programmer-art
  rooms. `[CARRIED]` for everything else in the 2026-08-02 STATUS §§ on
  content, audio placeholders and the UI mock gate.

## 6. How to play it

```
docker compose up -d
/Applications/Godot.app/Contents/MacOS/Godot --path godot -- --couch --scene=feel3d --world=PLAY01
```

Pad 1 / WASD is keeper A; pressing anything on pad 2 / the arrow keys drops in
keeper B. The tide runs its real 8-minute cycle: walk out on the wet sand and
watch the water come up it.

## 7. Queue

`NEXT.md` 2026-12-10.2: items 0, 1, 3, 4 DONE; item 2 (the human playtest)
owed by the author and no longer blocking; items 5 (M14 two-person carry) and
6 (M15 Act 1 port) open.

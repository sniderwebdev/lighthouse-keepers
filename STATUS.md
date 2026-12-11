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
- `PLAN.md` has the V3 ladder (M12–M16). `NEXT.md` is queue 2026-12-10.1,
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
| M8 — Playtest build & feel tuning | 15/16 against a **stale binary** — see §5 | **UNVERIFIED** for this tree |
| M9 — Slice debt | **DONE** — 19/19 | `[VERIFIED 2026-12-10]` |
| M10 — Sound & sight | **DONE** — 14/14 after a verifier fix — see §4 | `[VERIFIED 2026-12-10]` |
| Couch drop-in | 13/13 | `[VERIFIED 2026-12-10]` |
| **M12 — The 3D feel room** | **15/15 machine checks; AC8 owed** | `[VERIFIED 2026-12-10]` |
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
- **The 2D backdrop is hidden and `content_scale_mode` switched to
  `canvas_items` while a 3D world is up**, restored on exit, so the 2D rooms
  are untouched.

## 5. Known gaps — read before trusting anything

- **No human has played the 3D room.** Everything about how it feels and
  whether it looks good enough is unproven. M12 AC8 and M8 AC5 are the same
  evening.
- **The built binaries in `build/` predate this session.** `verify_m8.sh`
  passed 15/16 against them, which says nothing about today's tree. `build.sh`
  was not run; the export has never included a 3D scene or a `.glb`.
- **The feel-room crank cannot fire in normal play**: the server arms
  `relight_lamp` only when `lamp_ready` is set, and the room has no story. The
  verifier arms it with `debug_set_flag`. True of the 2D room too. `[VERIFIED
  2026-12-10]`
- **The look is a first pass.** Ground, rocks, crates, crank and both keepers
  are simple shapes; the sea is a flat plane with a foam line; there is no
  walk animation beyond swinging limbs. The ink outline is thin at gameplay
  distance. M13 is where this gets good, and it waits on the playtest.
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

`NEXT.md` 2026-12-10.1: items 0–1 DONE, items 2–3 BLOCKED on the author's
playtest. Nothing else is queued; awaiting the playtest and a new queue.

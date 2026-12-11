# NEXT.md — instruction queue (planning session → implementation session)

Execute top-down. Mark items terminal in place.

Queue version: 2026-12-10.1

Written by the lead in the same session that implemented it, at the author's
instruction ("act as lead", 2026-12-10). Direction: DESIGN.md v3; ladder:
PLAN.md § "V3 LADDER".

## 0. [DONE] M12 — the 3D feel room (PLAN.md § M12, tasks 1–4)
Built; `tools/verify_m12.sh` 15/15 machine checks. AC8 is the author's.

## 1. [DONE] Re-run the whole suite after the harness change
`tools/autowalk.gd` now steers in either kind of world. Per the provenance law
every AC that uses it reverted to UNVERIFIED until re-run. Result in STATUS.md.

## 2. [BLOCKED: needs the author] M12 AC8 — play the 3D room
Two people, one couch: `godot --path godot -- --couch --scene=feel3d --world=PLAY01`
(pad 1 / WASD is keeper A; pad 2 / arrows drops in as keeper B). Log it in
PLAYTESTS.md. Camera distance, walk speed and how dark high water gets are the
things to have an opinion about.

## 3. [BLOCKED: waits on item 2] M13 — asset production
Do not start until the room has been played: the playtest decides camera
distance, and camera distance decides how much detail a model needs.

## Standing author items
- The playtest above. It is also M8 AC5, still open since August.
- Say whether `direction/3d-and-challenge` should merge to `main`.

---

## Previous queue (2026-07-31.3) — terminal, kept for the record

## 0. [DONE] Retry-helper audit (the 17 silent firings)
All 16 re-measured firings classified (a); converted to named awaited
conditions; zero firings afterwards. Table in the 2026-08-02 STATUS.md §9.

## 1. [DONE] Then stop

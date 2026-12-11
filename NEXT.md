# NEXT.md — instruction queue (planning session → implementation session)

Execute top-down. Mark items terminal in place.

Queue version: 2026-12-10.2

Written by the lead in the same session that implemented it, at the author's
instruction ("act as lead", 2026-12-10). Direction: DESIGN.md v3; ladder:
PLAN.md § "V3 LADDER".

## 0. [DONE] M12 — the 3D feel room (PLAN.md § M12, tasks 1–4)
Built; `tools/verify_m12.sh` 15/15 machine checks. AC8 is the author's.

## 1. [DONE] Re-run the whole suite after the harness change
`tools/autowalk.gd` now steers in either kind of world. Per the provenance law
every AC that uses it reverted to UNVERIFIED until re-run. Result in STATUS.md.

## 2. [BLOCKED: needs the author] M12 AC8 — play the 3D room
Still owed and still only the author's: a logged playtest cannot be invented.
It no longer blocks anything (author, 2026-12-10: "you should be able to test
this all yourself"), so feel values simply stay at their converted defaults
until two people have an opinion.
`godot --path godot -- --couch --scene=feel3d --world=PLAY01` — or
`--scene=island3d` for the island.

## 3. [DONE] M13 (first slice) — the island's models and stage
`tools/verify_m13.sh` 17/17. What is still owed inside M13 is listed in
PLAN.md § M13.

## 4. [DONE] Rebuild the binaries and re-run M8 against them
Result in STATUS.md.

## 5. [ ] M14 — the two-person carry (PLAN.md § M14)
Next. Server first (`CARRY_ASSIST` is a stub), then a carryable in the feel
room, then the island.

## 6. [ ] M15 — port Act 1 onto the island
Zones on the L-shaped shore, resource nodes, stations, the crab as an Npc,
the tower interior, the title flow entering a 3D world.

## Standing author items
- The playtest above. It is also M8 AC5, still open since August.
- Say whether `direction/3d-and-challenge` should merge to `main`.

---

## Previous queue (2026-07-31.3) — terminal, kept for the record

## 0. [DONE] Retry-helper audit (the 17 silent firings)
All 16 re-measured firings classified (a); converted to named awaited
conditions; zero firings afterwards. Table in the 2026-08-02 STATUS.md §9.

## 1. [DONE] Then stop

# NEXT.md — instruction queue (planning session → implementation session)

Execute top-down. Mark items terminal in place.

Queue version: 2026-12-10.3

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

## 5. [DONE] M14 — the two-person carry (PLAN.md § M14)
`tools/verify_m14.sh` 16/16, couch and online. The rules are the lead's calls
and are listed in PLAN.md for the author to overrule.

## 6. [ ] M15 — port Act 1 onto the island
Zones on the L-shaped shore, resource nodes, stations, the crab as an Npc,
the tower interior, the title flow entering a 3D world.

## 7. [BLOCKED: needs the author] What is carried, and what for
M14 is a mechanic with a test crate. Which Act 1 objects take two to carry,
and what carrying them earns, is content: the author's (CLAUDE.md, "don't
invent content"). M15 can port the existing Act 1 without it.

## Standing author items
- The playtest above. It is also M8 AC5, still open since August.
- Say whether `direction/3d-and-challenge` should merge to `main`.

---

## Previous queue (2026-07-31.3) — terminal, kept for the record

## 0. [DONE] Retry-helper audit (the 17 silent firings)
All 16 re-measured firings classified (a); converted to named awaited
conditions; zero firings afterwards. Table in the 2026-08-02 STATUS.md §9.

## 1. [DONE] Then stop

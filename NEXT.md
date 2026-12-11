# NEXT.md — instruction queue (planning session → implementation session)

Execute top-down. Mark items terminal in place.

Queue version: 2026-12-10.4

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

## 6. [DONE] M15 slice 1 — the tide matters, and Elio's sea chest
`tools/verify_m15.sh` 21/21. Story decided by the lead (CONTENT.md,
"Lead-authored content") on the author's instruction of 2026-12-10.

## 7. [DONE] What is carried, and what for
Answered by the lead: Elio's sea chest, his second lantern, the lens's price.
The author may overrule any of it.

## 8. [ ] M15 slice 2 — the rest of Act 1 on the island (PLAN.md § M15)
Order: resource nodes + wheel, stations, milestone posts, bottles, the crab,
tower interior + crank, title flow. Then port the verifiers and retire 2D.

## 9. [ ] Rebuild the binaries once slice 2 lands
The builds in `build/` predate M14 and M15.

## Standing author items
- The playtest above. It is also M8 AC5, still open since August.
- Say whether `direction/3d-and-challenge` should merge to `main`.

---

## Previous queue (2026-07-31.3) — terminal, kept for the record

## 0. [DONE] Retry-helper audit (the 17 silent firings)
All 16 re-measured firings classified (a); converted to named awaited
conditions; zero firings afterwards. Table in the 2026-08-02 STATUS.md §9.

## 1. [DONE] Then stop

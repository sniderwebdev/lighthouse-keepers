# STATUS.md — handoff, 2026-12-15

Every claim below carries its provenance, per `CLAUDE.md` § "STATUS.md
provenance":

- **`[VERIFIED 2026-12-10]`** — re-proven by a run this session.
- **`[CARRIED]`** — inherited from the 2026-08-02 STATUS and NOT re-proven.
  A carried claim is a lead, not a fact.

Toolchain: Godot 4.6.3.stable.official, Nakama 3.21.1, Docker Compose,
Blender 4.5.16 LTS (headless). `[VERIFIED 2026-12-10]`

- **The look is hand-painted (2026-12-14/15) — DESIGN.md §6 is v4.** The
  author on the faceted build: "this looks so silly … Things don't match
  visually, the ground is completely mismatched". Shown two directions he
  chose A (stay 3D, one hand-painted storybook picture), asked for three
  iterations with scale as his worry, then: "Yes adopt it and continue".
  - What changed: one baked painted ground; 18 generated painted models
    (cottage, tower, jetty, oil store, crate, driftwood, kelp, rock, fence,
    sea chest, skiff, slipway, wreck, hearth, bed, stove, workbench, tide
    pool) by recipe under `art/generated/painted_*/`; painted textures from
    `art/painted/`; an ink line on everything (screen pass); a painted sea;
    paper vignette; buildings resized to the keepers; a closer camera
    (10.5 m, pulling back to 27 m).
  - It is the default. `LK_LOOK=flat` is the old look, kept only as a way back.
  - How it is wired: the painted models are **stand-ins fitted at run time**
    over the old scripted parts (`godot/game3d/painted_look.gd`), which stay
    hidden so the game's show/hide logic is untouched. Folding them into the
    scenes is owed (DESIGN §6b).
  - Rebuild proof `[VERIFIED 2026-12-15]`: textures rebuilt from
    `art/painted/` are byte-identical; all 18 models rebuilt from their
    recipes at identical sizes.
  - **Regression with the look on `[VERIFIED 2026-12-15]`:** art check 6/6;
    M0 9, M1 10, M2 16, M3 15, M4 20, M5 13, M6 24, M7 18, M9 19, M10 14,
    drop-in 13, M12 15, M13 18, M14 16, M15 21, M15-act1 26, Act 1 in 3D 15,
    M16 43, storm night 25, M17 26, M18 18 — all 0 failures on their last
    run. M1 and M2 failed first and were fixed (below). **M8 not run at the
    time of this entry; see §3.**
  - M1: the first camera (far limit 20 m) lost a keeper off screen at 36 m
    apart. A real fault; the far limit is back to 27 m.
  - M2: two timing waits in `verify_m2.sh` were fixed sleeps that the
    slower-loading painted island outran (the client was stopped, or sent a
    tide change, before it was reporting). They now wait for the client's
    first reading. The assertions are unchanged; per the provenance rule the
    two checks were re-run after the edit and pass.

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
- **M14 — the two-person carry — is built**, server and client. 16/16, couch
  and online. A mechanic with a test crate in the feel room; what Act 1's
  keepers carry and why is content, and is the author's.
- **M15 slice 1 is built: the island's tide matters, and there is a reason to
  cross it together.** The author's second instruction mid-session: the lead
  may "create and decide a true story". So the carry has a story now — Elio's
  sea chest, left on the west sandbar because one pair of hands could not get
  it further; inside, his second lantern, which becomes keeper B's light. It is
  written in `CONTENT.md` under "Lead-authored content"; none of the author's
  text was edited and the [PERSONAL] final card is still unwritten. 21/21.
- **M15 slice 2 is built (2026-12-11): everything the 2D rooms had is in 3D.**
  The author's instruction: "recreate everything from 2d into 3d and show me".
  Three rooms now — the island, and an inside for the tower and the cottage —
  joined by doors. All 13 gathering spots, the three bottles, the crab, the
  glimmer, the board, bed, crank, stove, bench and the five restorations exist
  in 3D and go through the same server commands. `verify_m15_act1.sh` 26/26.
  The title screen now enters the 3D island. The 2D rooms still exist and the
  M0–M10 verifiers still run against them.
- **M16 slice 1 is built (2026-12-11): the weather.** The author's instruction:
  "I want the environment to play a major role in this game … really
  realistic, especially the waves in the ocean smashing against the shore …
  rain, fog, all kinds of different weather types." DESIGN.md is v3.1 (§2
  weather, §6a "the environment is the realistic thing"); CLAUDE.md's rendering
  law says the same. The server owns which weather it is (`clear`, `mist`,
  `rain`, `gale`), rolled every half cycle; the client draws a new sea
  (shore-following breakers, swash, foam, refraction), rain, mist, spray, a wet
  line, lightning, and plays rain, surf and thunder. `verify_m16.sh` 28/28
  `[VERIFIED 2026-12-11]`. **Weather changes nothing a keeper can do yet** —
  that is M16 slice 2, four proposals in PLAN.md awaiting the author.
- **Regression after M16 `[VERIFIED 2026-12-11]`:** M0 9, M1 10, M2 16, M3 15,
  M4 20, M5 13, M6 24, M7 18, M9 19, drop-in 13, M12 15, M13 17, M14 16, M15 21,
  M10 14, M15-act1 26, M16 28 — all 0 failures on their last run (M10's
  manifest check can only pass once the manifest is committed; it was re-run
  after the commit). **M8 was not run**; the
  binaries in `build/` predate M14, M15 and M16.
- **M16 slice 4 is built (2026-12-11): the storm night.** Author: "Yes build
  the storm night and continue". Opcode 13 `STORM`; the flame, the oil and
  who holds a can are the server's. `verify_m16_storm.sh` 25/25
  `[VERIFIED 2026-12-11]`. Full regression after it, same day: M0 9, M1 10,
  M2 16, M3 15, M4 20, M5 13, M6 24, M7 18, M9 19, drop-in 13, M12 15, M13 17,
  M14 16, M15 21, M15-act1 26, M16 38 — 0 failures; M10 13/14 during the run
  (manifest not yet committed), re-run after the commit: 14/14.
  **Changed from the approved design, by the lead:** the approved text had
  one keeper inside at the crank and one fetching wood from the tower door.
  Couch keepers share a screen and go through doors together, so the night
  was moved OUTDOORS: an oil pump at the tower's foot and an oil store by the
  cottage. Judgments to check: every number is a guess (a harness that never
  fumbles keeps the flame above 0.8, so it may be too easy); nothing on
  screen announces the storm except the lamp guttering and the prompts (a
  banner would be new UI and needs a mock); the bell rope does nothing yet.
  M8 NOT run; binaries predate M14–M16.
- **Binaries rebuilt (2026-12-11) and M8 re-run against them: 15/16**
  `[VERIFIED 2026-12-11]`. The one failure is the gate that is meant to fail:
  no human playtest is logged. These binaries include M14–M16, the storm
  night and art pass 1. Pickups are now drawn at 1.4x (`PICKUP_SCALE`, a
  look value); M3 15/15 after it.
- **Graphics audit, pass 3 — the keepers (2026-12-11, lead).** Larger
  eyes, cheeks, a nose, coat buttons (a separate un-inked `face` mesh under
  `body`, so the ink stays on the silhouette), mittens with thumb and cuff,
  keeper A's red scarf. Judged from one in-engine close crop. After it:
  check_art 6/6, M12 15, M14 16, M15-act1 26, storm 25 — 0 failures
  `[VERIFIED 2026-12-11]`; nothing else re-run. Not done: walk is still
  swinging limbs; A's hat brim shades the face from this camera.
- **Gameplay audit, the beach (2026-12-11, lead).** Three fixes from
  walking the gathering loop by harness: (1) `KeeperCamera3D.FAR_SIZE`
  21 -> 27 so a sandbar run keeps both keepers in frame — **a feel value
  changed on the lead's judgment from captures, not from a playtest; flagged
  per the testing law, revert-clean**; (2) button prompts hold their screen
  size as the camera backs off, and sit above a pickup instead of across
  it; (3) a damp-sand band (#565070/#4d4560, already on the ramps) between
  wet and dry sand. Island rebuilt. After all three: check_art 6/6, M3 15,
  M12 15, M13 17, M14 16, M15 21, M15-act1 26, M16 38, storm 25, Act 1
  playthrough 15 — 0 failures `[VERIFIED 2026-12-11]`. Other 2D suites and
  M8 not re-run; binaries predate all of it. Withdrawn from the list
  below: "ask keeper b" is the author's own mock text; the tower pointer
  is left for a playtest to judge.
- **Gameplay audit, first minute (2026-12-11, lead).** Walked arrival →
  crab → tower → board on a fresh world by harness and judged it from four
  captures (`.m16-evidence/np_sheet.png`, not in the repo). Fixed: the
  dialogue box's portrait slot was an empty square; it now shows the
  speaker's own model (`NpcDef.portrait_model`, a viewport with its own
  world and no Light3D). M6 24/24 and M15-act1 26/26 after it
  `[VERIFIED 2026-12-11]`; nothing else re-run. Open, not fixed: nothing but
  the crab's first lines points a new player at the tower door; the board
  is a small panel on the tower wall; the board's "ask keeper b" line is
  unexplained; the camera can leave one keeper off screen when they split.
- **Sand colour decided by the author (2026-12-11): warm taupe**, #857a7c
  shade / #ad9f97 pale, over the lead's pick (cool mauve). Added to the
  locked palette as a "dry sand" ramp (DESIGN §6, `lk.SAND_DRY`,
  `check_art.py`), sand above the tide line only; mottle thinned. Island
  rebuilt. After it: check_art 6/6, M13 17, M14 16, M15 21, M15-act1 26,
  M16 38, storm 25, Act 1 playthrough 15 — 0 failures `[VERIFIED 2026-12-11]`.
  2D suites, M12 and M8 not re-run; **binaries predate the new sand.** The
  "sand colour is with the author" note below is superseded.
- **Graphics audit, pass 2 (2026-12-11, lead).** Interiors no longer sit on
  a flat card: unlit dark ground under each room fades from #33265a to the
  background within a few metres (`Interior3D._build_surround`; not a light).
  M15-act1 26/26 after it `[VERIFIED 2026-12-11]`; nothing else re-run. A
  subtle change, judged from one screenshot of the tower. **Sand colour is
  with the author:** two candidates rendered in engine
  (`.m16-evidence/sand_proposal.png`, not in the repo) — A cool mauve
  #74688a/#9a8ea8 (lead's pick), B warm taupe #857a7c/#ad9f97. Neither is
  in the palette or the committed island.
- **Graphics audit, pass 1 (2026-12-11, lead).** Six locations captured in
  engine and ranked by eye: the beach was worst, then the pickups, then the
  interiors' empty surround; the keepers read at play distance. Done: the
  island ground is now half-metre facets with mottled sand, ripple bands,
  two wrack lines, stone groups, more pools and marram grass; driftwood is
  bleached and larger. After it: art check 6/6, M13 17, M15 21, M15-act1 26,
  storm 25, 0 failures `[VERIFIED 2026-12-11]`; other suites NOT re-run.
  Judgment: better, not transformed — the locked ground ramp keeps sand dark
  purple; a paler sand needs a new ramp colour, which is the author's call.
  Not done: other pickups, interiors' surround, keeper faces and hands.
- **Act 1 has been played start to finish in 3D on one world
  (2026-12-11).** `tools/verify_act1_3d.sh`, 15/15 `[VERIFIED 2026-12-11]`:
  no story flag set by hand and no item granted; only the tide and weather
  are moved by debug RPC. Arrival, all five milestones, both crab favours,
  all three letters, the sea chest, two patch kits, the oil and the relight,
  across three tide cycles. It found one bug, fixed: a quick tap that closed
  a panel could reopen the thing under it (the latch in both keepers now
  also waits out "just pressed"). The 2D `keeper.gd` got the same fix and
  the 2D suites were NOT re-run after it. The harness walks axis-first and
  gets stuck on the sea chest and the cottage where a person would not;
  those were route fixes, not game changes.
- **Story audit (2026-12-11, lead).** Lead-authored text only: two log
  entries cut from four sentences to the log's three; the crab gains two
  idle lines (`idle_noticed`: chest home, storm held). The log and crab files
  were edited AFTER M5/M6 ran in the regression above; M6 re-run after the
  commit: 24/24. M5 was not re-run after that edit.
- **M16 slice 2 is built (2026-12-11): weather with teeth.** The author's
  reply to the slice 1 report was "I like it all", read by the lead as a yes to
  the look and to all four proposals. Built: a gale takes two metres more beach
  (server `floodLine`, mirrored on the island); rain refills the pools and a
  gale that has ended restocks driftwood, kelp, brass and glass; the log gets
  `weather:gale`. Mist has no rule — the fog itself is the limit. The storm
  night is DESIGNED in PLAN.md § M16 slice 4 and NOT built; it waits on the
  author. `verify_m16.sh` 38/38; M2 16, M3 15, M6 24, M9 19, M14 16, M15 21,
  M15-act1 26 re-run after the server change, 0 failures
  `[VERIFIED 2026-12-11]`. M0, M1, M4, M5, M7, M10, drop-in, M12, M13 were NOT
  re-run after slice 2 and are `[CARRIED]` from earlier the same day.
  Judgments to check: the surge is 2 m (3 m left the yard's spawn 0.6 m from
  the water at high tide); a keeper in the surge band is caught under the
  sandbar's rule because the server still cannot see positions; whether mist
  alone makes one keeper guide the other is unproven — it is a feel question.
- **Three things failed once and passed on re-run, unchanged** — recorded
  because a pass that needed a second go is not the same as a pass: M9 "the
  world really was at high water" (the built app did not come live in 45 s);
  M15-act1 "gathering" (the walk took over 16 s in a run that started right
  after M9/M10; 9 s alone and on re-run); and M15-act1 "three warm lights
  outside", which was a real race in the TEST (it read the light count before
  the island printed it, and the heavier sea lost the race) — the test now
  waits for the line. Its intent is unchanged.
- **A GPU hang was found and fixed.** A full-screen transparent sheet that
  received the sun's shadow timed the GPU out on this Mac (3 of 3 runs,
  bisected). `shadows_disabled` on the sheet; the sun softens by blur, not by
  angular distance. 0 losses in 4 full gales afterwards and in the verifier's.
  It is in CLAUDE.md so it is not rediscovered.
- **Weather judgments to check (lead's, by eye from `.m16-evidence/*.png`):**
  the two-register look (faceted models, realistic sea and air); a gale's waves
  wash over the pier deck (the server still treats the deck as dry); the swash
  in a gale runs past the server's flood line by a few metres, so a keeper can
  be ankle-deep and not "caught"; rain darkens scenery materials at run time
  and restores them on exit; weather odds 46/20/24/10.
- **Weather gaps:** frame rate measured once (55–60 fps, vsynced, in a gale at
  1280x720 on this Mac) and on no other machine; no wind on grass or coats; no
  rain on windows from inside; mist shows faint straight streaks in one
  screenshot, cause unknown; the 2D rooms and `feel3d` have no weather art
  pass; all three new sounds are synthesised placeholders.
- **M15 slice 3 — the 2D rooms are retired. The game is 3D only.**
  `[VERIFIED 2026-12-11]` Deleted: the 2D beach, tower, test room and feel
  room, and the 2D keeper, camera, halo, station, pickup, bottle, bed, crank,
  doorway, crab, shore-zone and marker scripts (55 files). `--scene=beach` and
  `--scene=tower` are kept as aliases for the 3D island and tower so the older
  verifiers' launch lines still mean something; `feel` is the 3D feel room;
  `room` is gone. The 2D sprite generators and placeholder sprites were left in
  place (the UI still uses item icons). Binaries rebuilt after the deletion.
  **Full run after the deletion: art check 6/6 and all twenty suites — 356
  checks passed and 4 failed.** One is M8's human-playtest gate, which is meant
  to fail. M9 (2 checks, they measured the deleted 2D halo) and M10 (1 check,
  the asset manifest was uncommitted) were fixed and re-run alone: M9 19/19,
  M10 14/14. Counting those re-runs: 359 pass, 1 fails.
- **Checks reinterpreted for the port — each is an edited test, and each was
  re-run after the edit** (the author should read these; revert-clean):
  - *M1*: movement measured in metres from the 3D trace; the camera leg runs
    on the island, because the feel room is too small to make the camera back
    off; "zoom range" is now "frames close together and backs off".
  - *M2*: "the sky moves in distinct steps" became "the sky changes with the
    tide: at least five distinct skies from LOW to HIGH". DESIGN v3 made the
    sky continuous. Sandbar/yard positions are in metres.
  - *M5 AC3*: "warm colours only on lit things", once read from the 2D scene
    file, now reads which warm lights the running tower reports before and
    after the hearth is lit.
  - *M8 AC4*: "move a prop and the harness still finds it" moves the driftwood
    on the island and the workbench in the cottage (scene files are copied
    aside and restored afterwards; both were confirmed restored).
  - *M9 AC3*: "keepers are lifted out of the ambient tint" and "the halo is
    lit" measured a 2D sprite trick. In 3D a keeper is lit, not tinted, so the
    checks now read the lantern: it must be lit at high water and at least 0.5
    brighter than its dimmest value that run (measured 1.72 against 0.25).
  - *M4, M10*: fixed sleeps replaced by waiting for the harness to finish its
    route. *M5, drop-in*: log names. No guard was deleted.
- **A harness bug found by the port:** after walking through a door it kept
  interact held and arrived at stations already pressing it. Fixed.
- **M16 slice 3 — weather polish, part done (2026-12-12).** Grass bends with
  the wind; scarf tails stream downwind; rain runs down the cottage window
  from indoors; the lit lamp's beam shows in mist and rain. All four read the
  weather and write nothing; none is a light. `[VERIFIED 2026-12-12]`: art
  check 6/6; M16 42/42 (4 new checks: grass takes the wind; the glass is dry
  when fair, wet in a gale, and is not a light); M9 19, M12 15, M13 17, M14 16,
  M15-act1 26, storm 25. The other suites and M8 were NOT re-run, and the
  binaries in `build/` predate this. Judged by the lead from
  `.m16-evidence/q_*.png`: grass and keeper B's scarf visibly differ between
  calm and gale; keeper A's scarf tail hangs in front and could not be judged
  at gameplay distance. Owed: tower window pane, coats, cloud shadow.
- **Keeper walk, art pass 4 (2026-12-12).** The gait eases in and out; feet
  lift on the forward swing; the body shifts over the standing foot and the
  shoulders turn against the hips; a standing keeper breathes; a carrying
  keeper leans back; keeper A's brim is shorter in front and tipped up. These
  are how the walk is DRAWN (`GAIT_EASE`, `FOOT_LIFT`, `WADDLE`, `TWIST`,
  `BREATH` in `keeper3d.gd`) — lead's values, by eye, revert-clean; no speed
  or timing that play depends on changed. `[VERIFIED 2026-12-12]`: art check
  6/6; M1 10, M12 15, M14 16, M15-act1 26, act1_3d 15, storm 25. Judged from
  stills only (`.m16-evidence/w_walk.png`), which cannot show motion.
- **One GPU timeout, unexplained (2026-12-12).** One capture lost the GPU
  (`VK_TIMEOUT`) about two seconds after launch, in clear weather with the
  lamp dark. Eight launches straight after (calm and gale alternating) lost
  none, and no suite run today lost one: roughly 1 in 25 launches. Cause not
  found. `.m16-evidence/w_6.0.log`.
- **Audit close-out (2026-12-12).** The tower's window takes rain once the
  glass milestone has glazed it (boards have no glass). The east beach was
  captured and is not bare — the beach pass had already dressed it — so it is
  unchanged; `tm_isle_east` is a new harness marker there. Binaries rebuilt
  AFTER the weather polish, the walk and this. `[VERIFIED 2026-12-12]`: art
  check 6/6; M16 43/43 (one new check: the tower's pane); M13 17; M15-act1 26;
  M5 13; M8 15/16 against the new binaries, the one failure being the human
  playtest gate. Suites not named here were last run 2026-12-11 or earlier
  today and not after this change. Open, and content not art: every gathering
  spot is west of the pier or in the yard; the east beach has none.
- **A GPU hang was introduced on 2026-12-12 and fixed the same day.** The
  morning's grass shader (commit `0b58249`, pushed) lost the GPU
  intermittently. Bisected by 45-second windowed soaks: shader on 2/12; on
  with no grass shadows 1/14; a custom shader with no vertex function 2/14;
  shader off 0/14 and 0/16. So: any custom opaque shader on the grass, 5 of
  40, against 0 of 30 without. Why Metal objects is NOT known. Fix: no shader —
  the island exports one `blade` and 899 positions (`island.json`), and
  `WeatherRig` plants a `MultiMesh` and leans each blade from code. Soak with
  the fix: **0 of 30** (a third in a gale). The rule is in CLAUDE.md. Commits
  `0b58249`..`12f2873` and the binaries built from them carry the hang.
- **The east beach has things to gather (author: "add gathering spots to the
  east beach", 2026-12-12).** Four nodes, server table and scene together:
  `driftwood_05` and `kelp_03` (mid beach, 1 each, every cycle),
  `fish_stub_02` (a second pool, LOW only, 1, every cycle), `brass_scrap_02`
  (far end, LOW only, 1, every THIRD cycle). Lead's numbers; the brass is slow
  on purpose so the lens does not get cheap — it still shortens the solo road
  to the lens, which is a pacing change the author should know about. A
  harness keeper gathered all four at LOW. 17 gathering spots now.
  `[VERIFIED 2026-12-12]` after both changes, binaries rebuilt first: art
  check 6/6; M16 43, M13 17, M15-act1 26 (now counts 17 spots), M3 15, M14 16,
  act1_3d 15, storm 25, M12 15; M8 15/16 against the new binaries (the one
  failure is the human-playtest gate). M0–M2, M4–M7, M9, M10, drop-in and M15
  slice 1 were NOT re-run after these changes. No macOS crash report for Godot
  after 13:13 on 2026-12-12 (each GPU loss leaves one in
  `~/Library/Logs/DiagnosticReports`; the author saw them as "quit
  unexpectedly" dialogs).
- **Act 2's shape is approved (author, 2026-12-12: "Yes to all, you draft the
  pages").** `design/ACT2_OUTLINE.md` holds the reasoning; the decisions are in
  DESIGN §7, CONTENT ("Act 2 — the wreck pages") and PLAN ("ACT 2 LADDER",
  M17–M22). The three wreck pages are the lead's DRAFT in CONTENT.md, awaiting
  the author's edit, and are not in the build. Nothing of Act 2 is built except
  the wreck's first-pass model.
- **The old wreck is in the world (2026-12-12, lead's call).** CONTENT canon
  put a wreck past the shoal and nothing stood there. `wreck.glb` (first
  pass, scenery, no ink) stands on the shoal off the west sandbar; the shoal
  light moved onto its deckhouse. So that it can be seen, the camera now leads
  up to 7 m out to sea when the keepers are near the west shore
  (`lookout_reach`/`lookout_from` on the island) — a CAMERA change on the
  lead's judgment from captures, revert-clean, for the author to check.
  `[VERIFIED 2026-12-12]`: art check 6/6; M1 10, M13 17, M14 16, M15 21,
  M15-act1 26, act1_3d 15. Other suites not re-run after it; binaries predate
  it. Known: the wreck is one flat colour and its bow reads as a pyramid; the
  wider view shows a faint ruled line in the sea near x=0; she is not in view
  from anywhere at high water.
- **M17, the boat on the water, is built (2026-12-12).** New: `BOAT` opcode
  14 (both files), `BOATS` table and pure `boatAt/boatCanBoard/boatCanLand` in
  `match_handler.ts`; `WorldState.boats`, `EventBus.boat_changed`;
  `game3d/boat3d.gd`; a seat for the keeper (`Keeper3D.aboard`); models
  `skiff` and `sea_room` from script; scene `sea3d`; `TestMarker3D.radius`.
  `[VERIFIED 2026-12-12]` `tools/verify_m17.sh` 26/26: two aboard out and back
  and ashore (couch); the world remembers where she lies; alone is possible
  and slower (7.1 s vs 4.7 s to the same mark); the light goes forward with
  whoever holds one and no Light3D is added; she strikes a rock at low water,
  passes over it at high, grounds short of the sand; a crew that leaves the
  session at sea leaves her there; online, A's machine rows and B's is shown
  her at the same mark. Judged from three captures only.
  Regression after it, same day: art check 6/6; M0 9, M1 10, M12 15, M13 17,
  M14 16, M15-act1 26, act1_3d 15, storm 25, drop-in 13. M2–M7, M9, M10, M15
  slice 1, M16 and the built-binary check (M8) NOT re-run; binaries predate
  the boat and the wreck.
  Not proven: how rowing FEELS — every number is a guess. Known: rocks are
  visible without the lantern (PLAN M17 note); keepers stand in the boat, they
  do not sit or pull; a remote boat's heading is inferred from her travel; two
  keepers sent to one unfaced marker by `go_both` oscillate (harness quirk,
  worked round in the verifier, not fixed); the island has no boat yet.
- **M18, Elio's slip and the boat chain, is built (2026-12-12).** See PLAN
  "ACT 2 LADDER" for what changed. `[VERIFIED 2026-12-12]`
  `tools/verify_m18.sh` 18/18: before the lamp is lit the keel is locked even
  with a full basket and there is no boat to take; five steps seal in order
  and the hull changes each time; one keeper takes her down alone (11.8 s) and
  two do it faster (7.7 s); set on the slip's foot she is launched, lies at
  the pier, can be boarded, and the world remembers; online, B's machine
  shows the keel A laid. Look judged from one sheet of four captures.
  Regression after it, same day: art check 6/6; M0 9, M1 10, M5 13, M7 18,
  M13 17, M14 16, M15 21, M15-act1 26, act1_3d 15, storm 25, M17 26. M2–M4,
  M6, M9, M10, M16, drop-in and the built-binary check (M8) NOT re-run;
  binaries predate the wreck, the boat and the slip.
  Lead's judgments to check: the board is reused for a second list; costs use
  existing items only and the launch is at LOW water (both depart from the
  outline — CONTENT.md says how); the content text is lead-authored.
  Known: the slip sits at the east edge of the screen and reads as a first
  pass; after sealing a step the board keeps focus on the sealed card (as it
  always has); there is nowhere to row from the island yet.
- **Generated models (DESIGN §6b, author 2026-12-12).** The crab and the
  wreck are now generated (FLUX concept → Meshy model), used as delivered.
  Recipes in `art/generated/`; `art/blender/generated.py` stands them in the
  game; `tools/build_models.sh` runs it after the scripted build; the service
  client is `tools/gen/` (keys read from the author's file, never stored).
  `[VERIFIED 2026-12-12]` after a full rebuild: art check 6/6, M13 17, 3D Act 1
  suite 26, act1_3d 15, M16 43, M18 18. Others NOT re-run. Look judged from
  in-engine captures of both on the island; the shoal light was moved to the
  new deckhouse window by eye.
  Known: the generated crab is one piece — it bobs and sways, the claw wave is
  gone. The wreck stands 7.8 m tall and throws a long shadow over the west
  sandbar at dusk.
- **The keepers are generated, rigged and animated (2026-12-12).** Each is
  Meshy's file as delivered: mesh, skeleton and five clips (idle, walk, carry,
  sit, pick up). `keeper3d.gd` picks the clip from what the keeper is doing,
  draws the ink line as a second pass on the skinned mesh, and hangs a scripted
  `lantern.glb` from the hand bone. The scripted keeper builders are retired.
  `[VERIFIED 2026-12-12]` art check 6/6; M0 9, M1 10, M5 13, M9 19, M12 15,
  M13 18, M14 16, M15 21, 3D Act 1 suite 26, act1_3d 15, M16 43, storm 25,
  M17 26, M18 18, drop-in 13. NOT re-run: M2–M4, M6, M7, M10, M8; binaries
  predate all generated models.
  Reinterpreted (M13): "ink outline on the characters" now reads the crab's
  line from its model file and the keepers' from the running game's log.
  Lead's guesses, unproven by play: clip speeds (walk matched to 1.25 m/s),
  the 0.8 s pick-up, the outline width. Judged from gameplay-distance captures
  and one recorded clip only.
  Lost for now: the scarf tail in the wind; any rowing, cranking or pumping
  motion (not in the service's library — they stand or sit while doing these).
- `PLAN.md` has the V3 ladder (M12–M16). `NEXT.md` is queue 2026-12-11.1,
  written by the lead in this session at the author's instruction.

## 2. Git state `[VERIFIED 2026-12-15]`

- **Branch:** `direction/3d-and-challenge`, pushed to `origin`.
- **`main` is unchanged at `5db62d2`.** Merging is the author's call.

## 3. Milestone position

Every row below was re-run 2026-12-11 against the 3D-only game (see §1, M15
slice 3). The M9 and M10 rows are from their re-run after a test fix.

| Milestone | State | Provenance |
|---|---|---|
| M0 — Boot & backbone | **DONE** — 9/9 | `[VERIFIED 2026-12-11]` |
| M1 — Keepers exist and move | **DONE** — 10/10 | `[VERIFIED 2026-12-11]` |
| M2 — The tide is real | **DONE** — 16/16 | `[VERIFIED 2026-12-11]` |
| M3 — Gather → shared inventory | **DONE** — 15/15 | `[VERIFIED 2026-12-11]` |
| M4 — Craft & cook | **DONE** — 20/20 | `[VERIFIED 2026-12-11]` |
| M5 — Restoration milestones | **DONE** — 13/13 | `[VERIFIED 2026-12-11]` |
| M6 — Story & the crab | **DONE** — 24/24 | `[VERIFIED 2026-12-11]` |
| M7 — The lamp | **DONE** — 18/18 | `[VERIFIED 2026-12-11]` |
| M8 — Playtest build & feel tuning | 15/16 against binaries rebuilt 2026-12-11 after the 2D rooms were deleted — AC5 gated on the author | `[VERIFIED 2026-12-11]` |
| M9 — Slice debt | **DONE** — 19/19 | `[VERIFIED 2026-12-11]` |
| M10 — Sound & sight | **DONE** — 14/14 after a verifier fix — see §4 | `[VERIFIED 2026-12-11]` |
| Couch drop-in | 13/13 | `[VERIFIED 2026-12-11]` |
| **M12 — The 3D feel room** | **15/15 machine checks; AC8 owed** | `[VERIFIED 2026-12-11]` |
| **M13 — The island (first slice)** | **17/17**; remainder of M13 listed in PLAN.md | `[VERIFIED 2026-12-11]` |
| **M14 — The two-person carry** | **16/16** | `[VERIFIED 2026-12-11]` |
| **M15 — Act 1 on the island, slice 1** | **21/21** | `[VERIFIED 2026-12-11]` |
| **M15 slice 2 — everything in 3D, interiors** | **26/26** | `[VERIFIED 2026-12-11]` |
| **M15 slice 3 — 2D retired; Act 1 start to finish in 3D** | **15/15** (`verify_act1_3d.sh`) | `[VERIFIED 2026-12-11]` |
| **M16 — weather (slices 1–2)** | **38/38** | `[VERIFIED 2026-12-11]` |
| **M16 slice 4 — storm night** | **25/25** | `[VERIFIED 2026-12-11]` |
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

- **Painted tower board, stairs (broken and mended) and the four hull stages
  on the slip (2026-12-15)** — seven more generated models, each shown and
  hidden by the part it stands under. After them: art check 6/6, M13 18,
  M5 13, M18 18, M15-act1 26, Act 1 in 3D 15, all 0 failures
  `[VERIFIED 2026-12-15]`. Other suites not re-run after this change; the
  binaries in `build/` are from `20d0a33` and predate it (M8 15/16 against
  those, the failure being the human-playtest gate `[VERIFIED 2026-12-15]`).
- **The 3 s stall on entering the island is fixed (2026-12-15).** The painted
  models and textures are requested on worker threads as the game starts
  (`PaintedLook.warm()`), and collected when the island is dressed: 3099 ms
  without, 8 ms with, same machine, headless (`[look] island painted in N ms`
  is logged every run). After it: M0 9, M1 10, M2 16, M5 13, M7 18, drop-in 13,
  M13 18, M14 16, M15-act1 26, Act 1 in 3D 15, M16 43, M18 18, all 0 failures
  `[VERIFIED 2026-12-15]`. Not measured in a built binary.
- **Painted crank in the tower, a second pier section, plain slip sections
  (2026-12-15).** After them: art check 6/6, M13 18, M5 13, M17 26, M18 18,
  M15-act1 26, Act 1 in 3D 15, all 0 failures `[VERIFIED 2026-12-15]`.
  `painted_table` is built and not yet placed anywhere.
- **The camera frames the whole tower (2026-12-15).** When BOTH keepers are
  within about 13 m of the tower the frame backs off (10.5 → 15.5 m) and leans
  north past the room's edge, so the lamp room is in the picture. The first
  version leaned for one keeper and M13 caught it losing the other (473 of
  5766 rows off-frame); fixed. After the fix: M1 10, M13 18, M14 16; before
  it, with the lean already in: M12 15, M15 21, storm night 25, M15-act1 26,
  Act 1 in 3D 15 — all 0 failures `[VERIFIED 2026-12-15]`. A by-eye value.
- **The beach's decorative tide pools are painted (2026-12-15).** The island
  build exports where they are (`island.json` "pools"); the game stands a
  painted pool at each. After it: art check 6/6, M3 15, M13 18, M14 16,
  M15 21, M15-act1 26, Act 1 in 3D 15, M16 43, all 0 failures
  `[VERIFIED 2026-12-15]`.
- **A flake in `verify_m13.sh`, not fixed:** its world codes come from the
  last four digits of the clock, so they repeat every 2 h 47 min, and worlds
  persist. One run today got a world an earlier run had lit the lamp in and
  failed two lamp checks; the re-run passed 18/18 with no change.
- **The sea test room and the feel room are painted (2026-12-15)** — painted
  sand and turf (new `sand_painted`, `turf_painted` textures), painted wood
  and stone, the painted skiff, the painted sea, the ink line. Rougher than
  the island: their grass is still cones and the feel room's crates are old
  boxes with paint on. After it: art check 6/6, M9 19, M12 15, M13 18, M14 16,
  M17 26, drop-in 13, all 0 failures `[VERIFIED 2026-12-15]`.
- **Binaries rebuilt from `363b0e4` (2026-12-15)**, both platforms,
  `tools/build.sh` exit 0. M10 14/14; M8 15/16 against them, the one failure
  being "at least one playtest is logged" — the human gate
  `[VERIFIED 2026-12-15]`. `build/` now carries the painted look and
  everything above.
- **M19 slice 1 — crossing the shoal — is built (2026-12-15).** See PLAN.md
  M19 for what it is and what it is not yet. `verify_m19.sh` 26/26. After
  it: art check 6/6, M0 9, M13 18, M14 16, M15 21, M17 26, M18 18, Act 1 in
  3D 15, storm night 25, drop-in 13, all 0 failures `[VERIFIED 2026-12-15]`.
  M17 and M18 first failed four checks because a log line they read had
  gained a word; the line was put back as it was (the place is on a second
  line) and neither verifier was edited. Then, also after M19: M1 10, M2 16,
  M3 15, M4 20, M5 13, M6 24, M7 18, M9 19, M10 14, M12 15, M15-act1 26,
  M16 43, all 0 failures — so every suite has passed since M19
  `[VERIFIED 2026-12-15]`. Binaries rebuilt from `ea4bfea` (exit 0, both
  platforms); M8 15/16 against them, the failure being the human-playtest
  gate `[VERIFIED 2026-12-15]`.
- **Painted look, known faults (2026-12-15):** the tower's central lamp frame
  is an old shape with paint on; `painted_table` is built and unplaced; the painted models are still
  run-time stand-ins, not folded into the scenes; scale and camera distance
  are the lead's by-eye values, not a playtest's.

- **No human has played the 3D room.** Everything about how it feels and
  whether it looks good enough is unproven. M12 AC8 and M8 AC5 are the same
  evening.
- **Binaries were rebuilt (`tools/build.sh` exit 0, both platforms)** and M8
  re-run against the fresh macOS build: 15/16. The built app also opens
  `island3d` headless and reports its lights. The build predates one two-line
  debug change (trace flush); nothing a player sees. `[VERIFIED 2026-12-10]`
- **The binaries contain neither M14 nor M15.** `build.sh` ran before the
  carry was written, and M14 changed the server protocol (`CARRY_ASSIST` gained `hold`)
  and the client. The August-era and today's builds both still talk to the
  server correctly for everything except carrying. Rebuild before handing a
  binary to anyone.
- **M13's "no story on the island" check was reinterpreted** (Testing law). It
  forbade any story id in the island scene; M15 put Act 1 there deliberately.
  It now checks what it was defending: no story definitions or text in the
  scene, and no dialogue/board/reader event from merely walking about.
- **The stove and workbench moved indoors**, into the cottage. In 2D they stood
  in the yard. The bed stayed in the tower, as in 2D.
- **The lamp works, the lens and the crank are on the tower's ground floor**,
  as the 2D room had them, not in a lamp room at the top.
- **Indoors, a keeper's lantern goes out when the room's own fires would make
  a fourth warm light.** With hearth and lamp both lit, only one lantern shows.
- **Decorative driftwood, kelp and one crate were removed from the island** so
  that what lies on the sand is what can be gathered. One rock was moved off
  the walking line to the west bar.
- **The title screen enters the 3D island; flag-started sessions still default
  to the 2D beach**, because the M0–M10 verifiers depend on that default.
- **Story was decided by the lead** (sea chest, second lantern, the lens's
  price as a shortcut). Every word of it is the author's to cut. The reward —
  3 brass scrap + 2 glass shards — is exactly `restore_lens`'s cost, chosen so
  the carry is a shortcut and Act 1 stays completable alone.
- **Keeper B now starts with no light** and earns one. Earlier today B had a
  lantern from the start (the lead's call, flagged then); the story replaced
  that. In the feel room B is therefore unlit — nothing there grants the flag.
- **A fumbled carry on the island now costs the attempt**: left on sand the
  tide covers, or carried when it catches you, the chest returns to where it
  lay. The feel room's crate keeps the gentle rule (that room has no shore the
  server knows about).
- **The server now knows one piece of geometry**: how far inland a point on
  the island is (`ROOM_INLAND`), mirrored from the terrain script.
  `verify_m15.sh` compares the two (worst disagreement 0.005 m).
- **On the island the sea is the wall.** There are no barriers: a keeper who
  walks onto covered sand is caught and set down at the cottage, again each
  time they try. Each catch is still the server's decision.
- **The server now trusts a relayed pose for one thing**: whether a keeper is
  near a carryable, and where the midpoint of two holders is. Poses were
  "presentation only" until now. Nothing is gained by lying about one except
  moving a crate, but it is a change in what the server believes and the
  comment in `match_handler.ts` says so.
- **Carry rules are the lead's calls** (PLAN.md § M14): set down anywhere,
  3.4 m tether, 0.6× speed, never reset. The speed is a new feel value chosen
  without a playtest. `DESIGN.md` §5 says a failed attempt "costs the
  attempt"; as built, a fumbled carry costs only the walk back to it — the
  gentlest reading. Tide taking back a thing left on the sandbar is not built.
- **The feel-room crank cannot fire in normal play**: the server arms
  `relight_lamp` only when `lamp_ready` is set, and the room has no story. The
  verifier arms it with `debug_set_flag`. True of the 2D room too. `[VERIFIED
  2026-12-10]`
- **The look is better and not finished.** The island reads as a place at dusk
  and at night. Still plain: sand is one mauve field, the keepers have dot
  eyes and ball hands, walking is swinging limbs, the tower is cropped by the
  camera when you stand near it, and nothing has an interior. No resource
  nodes, stations or NPC behaviour exist in 3D.
- **Nobody and nothing has played Act 1 start to finish in 3D.** Each piece is
  proven separately; the whole chain in one 3D session is slice 3.
- **Two versions of the game exist side by side.** The 2D rooms and their
  scripts are still in the repo and still what M0–M10 verify.
- **The 3D look is uneven.** Gatherables are small and dark against the sand,
  the east beach is bare, interiors float in a dark void, the cottage's side
  walls are plain slabs, the broken stairs read as floating planks.
- **3D is not yet in the title flow**: `feel3d` is reachable only by
  `--scene=feel3d`.
- Only the feel room is 3D. Beach and tower are still the 2D programmer-art
  rooms. `[CARRIED]` for everything else in the 2026-08-02 STATUS §§ on
  content, audio placeholders and the UI mock gate.

## 6. How to play it

```
docker compose up -d
/Applications/Godot.app/Contents/MacOS/Godot --path godot -- --couch --world=PLAY01
```

Pad 1 / WASD is keeper A; pressing anything on pad 2 / the arrow keys drops in
keeper B. The tide runs its real 8-minute cycle: walk out on the wet sand and
watch the water come up it.

## 7. Queue

`NEXT.md` 2026-12-11.1: items 9 (retire 2D) and 10 (rebuild binaries) are
DONE. Item 2 (the human playtest) is the author's. Item 11 (art pass) is part
done — keeper faces and mittens, larger pickups, interior surrounds, the
author's sand — and still owes a carry pose, a walk that is more than swinging
limbs, and the bare east beach. Then M16 slice 3 (wind, rain on windows, the
beam in mist).

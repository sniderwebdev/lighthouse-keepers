# The Lighthouse Keepers — Design Doc v3 (3D, and it asks something of you)

> Two keepers restore a lighthouse on a lonely coast, tend the lamp, and read the
> story the sea washes in. A two-player game where the tide sets the rhythm, the
> work takes both of you, and the light only shines when you both reach for it.

**v3 (author, 2026-12-10) changes two things and only two.** The game is now a
real 3D world rather than 2D pixel art (§6, rewritten), and it is now allowed to
be *challenging* — through coordination and the tide, never through loss (§1
pillar 1, §5). Changes from v2 are marked **[v3]**. Everything else stands.

v2 superseded v1. It aligns four things that were developed separately:
the vision, the core loop, the co-op architecture, and the pixel-art direction
(locked from concept v2). Changes from v1 are marked **[NEW]** or **[CHANGED]**.

---

## 1. Vision & pillars

**Vision:** a shared evening ritual for two people. Sessions are 30–60 minutes.
Every session should end with one warm, visible thing you made together.

**Pillars** (every feature must serve at least one; anything serving none is cut):

1. **[v3] Demanding, never cruel.** The game asks real things of two people —
   timing a run against the water, carrying what one cannot, holding a light
   steady while the other works. A failed attempt costs the attempt. It never
   costs progress, inventory already banked, or anything you would grieve.
2. **Better together.** Core moments are designed for two; the climax requires both.
3. **Restoration with purpose.** You're bringing the *light* back, not just decorating.
4. **Rhythm, not threat.** The tide is a clock. Stakes come from timing, not danger.
5. **Story in fragments.** The mystery arrives in pieces, at the players' pace.

**[NEW] The one-warm-thing rule.** Content is paced so that a typical evening
session completes exactly one meaningful beat: a milestone, a story chapter, or an
NPC stage. This is the anti-"8-hours-and-done" mechanism *and* the anti-burnout
mechanism — the game is a ritual, not a binge.

---

## 2. The tide — clock, stakes, and content delivery

The tide cycle: `LOW → MID → HIGH → MID → LOW`, ~8 real minutes per full cycle,
with occasional `STORM` cycles. Authoritative on the server (see §8).

**[NEW] The sky IS the tide clock.** Locked from the art spec: the sky palette
shifts through the dusk ramp with the tide phase. LOW tide = golden dusk (widest
world, warmest light — go explore). HIGH tide = deep night blue (world closes in,
tower glows — go home and make things). Players read the time of tide from the
color of the sky at a glance, no UI needed. Mechanics and art direction are now
the same system.

**[v3.1 — author, 2026-12-11] The weather is the tide's other half.** "I want
the environment to play a major role in this game." The tide says how much
evening is left; the weather says what kind of evening it is. Four kinds —
`clear`, `mist`, `rain`, `gale` — owned by the server exactly as the tide is, so
two screens never disagree about whether it is raining. The server rolls it
every half cycle (at low water and at high water): calm is the usual state so
weather is an event, bad weather is always followed by fair, a new world's
first evening is fair, and the first gale waits. How it looks and sounds is
§6a.

**What the weather does to play** (author-approved 2026-12-11, "I like it
all"). Each is filed under one of pillar 1's three sources of challenge:

- *Mist is a two-person job.* You see about ten metres. A lit lamp, or a
  keeper holding a lantern, is the mark the other walks home by.
- *A gale is tide pressure.* The sea reaches two metres further up the sand at
  mid and high water. Anything left in that reach goes back to the sea; a
  keeper standing in it is caught.
- *Bad weather pays.* Rain fills the tide pools at once. When a gale has blown
  out, the driftwood, kelp, brass and glass are all back on the sand.
- *The storm night* (built 2026-12-11; PLAN.md § M16 slice 4). Once the lamp
  is lit, a gale on high water with both keepers present makes the flame
  drop. One works the oil pump at the tower's foot; the other runs cans from
  the store by the cottage. The lamp itself is the only meter. Lose and the
  lamp is dark until relit — nothing else. Hold it and the sea leaves the
  wreck's bell rope on the bar. It all happens outdoors, because on the
  couch two keepers cannot be on opposite sides of a door.

Zone gating is concentric from the tower:

| Phase | Sky          | Accessible                       | You're probably...            |
|-------|--------------|----------------------------------|-------------------------------|
| LOW   | golden dusk  | far sandbar, sea cave, tide pools| foraging, salvaging, exploring|
| MID   | violet       | mid-beach, yard                  | hauling home, last grabs      |
| HIGH  | deep night   | tower + yard only                | crafting, cooking, restoring, reading |
| STORM | slate + rain | tower only                       | sheltering; story beats; flotsam surge after |

Getting caught by the water: gentle fail — you wade home wet, a little slow for a
minute, keeping everything you carried. (Pillar 1. Never loss.)

**Tide as content delivery:** every cycle rolls on data-driven spawn tables —
flotsam, salvage, creatures, and message-bottles. Expanding the game = adding rows.

---

## 3. The loop, at three scales

**Micro (minutes):** spot → gather → basket fills → haul it home before the water
rises. Verbs: walk, gather, carry, place, talk, read.

**Meso (one session / a few cycles):** LOW-tide expedition → HIGH-tide making →
complete one warm thing (milestone / chapter / NPC stage) → the keeper's log writes
itself (see below) → stop at a natural rest point.

**Macro (weeks):** restoration acts. Act 1 ends with relighting the lamp together
(the MVP climax). Act 2 opens the sea (the boat). Act 3 is storm season and the
resolution of the mystery.

**[NEW] The keeper's log.** At session end, the game auto-writes a short illustrated
journal entry of what you two did ("We fixed the stairs. A crab watched.").
It's the re-onboarding tool ("where were we?"), the pacing marker, and — because
it accumulates — it becomes a keepsake of the whole playthrough. Cheap to build
(template + flags), high sentimental yield. This is a gift, after all.

---

## 4. Progression — five parallel axes **[CHANGED]**

v1 listed expansion ideas; v2 commits to the structure that fixes Winter Burrow's
"linear and short" problem. Five axes advance in parallel, so something is always
in reach:

1. **Restoration** — the tower and grounds, room by room, visibly transforming.
   The spine. Milestone-driven, resource-costed.
2. **Story** — the previous keeper's trail: bottles, logbook pages, wreck salvage.
   Chapter-gated by flags + tide cycles (can't binge it; it *washes in*).
3. **Neighbors** — NPC arcs in stages (hermit crab first; gull, seal, lighthouse
   moth later). Each stage: a small ask → a story reveal → a recipe or ability.
4. **Capability** — tools that extend *reach*, not power: waders (stay out into
   MID), a better basket (carry more), a storm lantern (enter the sea cave), rope
   (climb the cliff path), eventually the boat. Capability gates zones; zones gate
   resources; resources gate milestones. This is the interlock.
5. **The catalogue** — a salvage-and-specimen shelf in the tower. Collection loop
   for the long tail; purely optional, endlessly expandable.

Rule of thumb for pacing: any given session should advance 1 axis visibly and 1–2
axes incidentally.

---

## 5. Co-op design

- **Shared persistent world**: one lighthouse, one inventory, one set of flags.
  Either keeper can play; the world is consistent. Tide advances only when at
  least one keeper is present (configurable; default: it waits for you).
- **Two-keeper texture, not two-keeper chores.** Tandem moments are *invitations*:
  two-person carries for heavy salvage, one-rows-one-lights boat trips (Act 2),
  one-cooks-one-reads-aloud evenings. Solo play always remains viable for
  everything except the gates below.
- **[v3] Where the challenge comes from.** Three sources, approved 2026-12-10,
  and no others without asking:
  1. *Two-person jobs* — heavy salvage that takes both keepers to carry
     (`CARRY_ASSIST`), one holding the lantern while the other works.
  2. *Tide pressure* — runs to the far sandbar with a real clock and real route
     choices. Misjudge it and you lose the run, not the evening.
  3. *Storm nights* — a set piece where the two of you keep the lamp lit
     together (the `STORM` phase, reserved since v1).
  **LEAD'S CALL, flagged for the author:** the Act 1 milestone chain stays
  completable by one keeper, as v2 promised. Two-person jobs guard the *better*
  hauls and the shortcuts, not the only road. Specific numbers (carry speed,
  windows, storm length) are feel values and are set by logged playtests.
- **Co-op gates are reserved for climaxes only**: relighting the lamp (Act 1),
  raising the wreck bell (Act 2), the finale (Act 3). Both players must act
  together; the moment is the reward. Never gate routine progress on both being
  online.
- Threat model is two married people: single authority, last-write-wins, no
  anti-cheat.

---

## 6. Art direction spec **[v4 — the hand-painted look; author, 2026-12-15; replaces the faceted low-poly spec]**

Reference captures: `design/lookdev/painted/` (in-engine, from the three
iterations the author steered). The author's complaint about v3, verbatim:
"this looks so silly … Things don't match visually, the ground is completely
mismatched as not cohesive." The target he named is the hand-drawn storybook
look of cozy survival games; the answer he chose is to stay 3D and make every
surface belong to one picture. He adopted it on 2026-12-15 ("Yes adopt it").

**The look, in one line:** a small hand-painted storybook world in 3D — soft
chunky forms, brushy painted surfaces, one ink line around everything, lit by
real light.

**One picture, not three styles.** v3 failed because the ground, the scenery
and the characters were three different registers in one frame. The test for
any new thing is now: put it in a capture beside the cottage and a keeper. If
it is the odd one out, it is not done.

**Ground:** one continuous painted surface (`ground_painted.jpg`, baked by
`art/painted/bake_ground.py` from four painted tiles). Grass, dry sand, wet
sand and rock blend softly into each other along the same shore function the
terrain and the tide use; the bank, the worn path and the wrack lines are
painted in. No facets, no patchwork.

**Buildings, props, furniture, characters:** generated in one painted style
(§6b) — rounded, chunky, with painted stone, wood and slate detail. Anything
still modelled by script (the terrain, the interior shells, small pebbles,
game-state parts such as the stairs and the hull on the slip) wears the
painted wood or painted stone texture, never a flat colour.

**The ink line is on everything.** A dark line (#1f1b29-ish, drawn as a
screen pass from depth and surface direction) runs round every form — the
storybook's drawn edge. v3 kept the line for characters only; that rule is
retired. Characters keep their own heavier outline on top, so "someone" still
reads first.

**Scale is set by the keepers.** A keeper fits through every door with about a
quarter of their height to spare; a crate is waist-high; a fence is hip-high;
a bed is a bed. A model that breaks this is resized, not excused.

**Sea:** painted too — flat bands of teal with drawn foam lines along the
shore and on the crests. It still moves, shoals, breaks and rises with the
tide exactly as §6a describes; what changed is how it is drawn, not what it
does.

**The page:** a soft vignette and paper grain over the picture.

### 6a. The weather behaves like the real thing **[v3.1 — author, 2026-12-11; drawing revised by v4]**

"I want it to look really realistic, especially the waves in the ocean smashing
against the shore … rain, fog, all kinds of different weather types. These need
to feel extremely immersive."

So the sea, the sky, the air and the weather **behave** like the real thing —
a small hand-made place with real weather happening to it. Under v4 they are
*drawn* in the same painted hand as everything else (flat water bands, drawn
foam); the behaviour below is unchanged.

- **The sea** shoals: open swell dies over the shallows and stands up again as
  breakers that travel inland along the shore's own shape, run up the sand as
  swash, and drain. Foam is born on a crest and breaks into streaks behind it.
  You see the bed through moving water; the sand it has just left is dark and
  shines.
- **Rain** falls, slants with the wind, lands on whatever is really there, and
  rings the sea. It is lit like everything else, so it is silver under the
  moon and gold inside a lantern's reach. The ground goes dark while it lasts
  and dries slowly after.
- **Mist** lies on the island with a top the tower stands out of, moves with
  the wind, thins around a keeper, and is lit by the lights inside it.
- **A gale** is all of it at once, with spray where a crest meets a rock or
  the pier, and lightning: the sky's own light, briefly, from everywhere.
- **Every weather is heard**, outdoors and — through the roof — indoors.

The rules that do not bend for it: every weather pattern is made by noise, in
code; the palette still supplies every colour the sea and sky start from; the weather adds **no light** (three warm lights, still); and it is
presentation only — the tide's real reach is still the server's line.

### 6b. Generated models **[v3.2 — author, 2026-12-12; widened by v4]**

Some shapes are beyond what a modelling script draws well: living things, and
things with a history (a wreck, a bell, a chest). Those may be **generated** —
a concept image drawn by an image service, turned into a model by a 3D
service — and used **as delivered, texture and all**. The author chose this
from an in-engine line-up of scripted against generated ("whatever you
recommend on all"); the lead's recommendation was: generated, as delivered,
starting with the crab and the wreck, keepers once one is shown walking.

What this changes, and only for generated models:
- "No photo textures" does not apply to them: their colour is the image the
  service painted. The *concept* is still asked for in the palette's colours
  and in the faceted, flat-colour style, so they sit in the same world.
- "Every model comes from a script" becomes "every model comes from a recorded
  recipe": `art/generated/<name>/` holds the concept image, the exact prompts
  and settings (`recipe.json`) and the file the service returned, unedited;
  `art/blender/generated.py` is the one script that stands it in the game.

**Widened by v4 (2026-12-15):** buildings, props and furniture are generated
too, all from one shared style line in the concept prompt (soft rounded chunky
forms, hand-painted brushy textures, muted earthy storybook palette) so they
match each other. The painted textures (ground tiles, wood, stone, grass
tuft) are generated images as well; their prompts and sources live in
`art/painted/src/`, and the scripts beside them are the only way they reach
the game.

What it does not change: the warm/cool law; three warm lights; the terrain and
anything that decides collision or the tide stay scripted; sea, sky and
weather stay shaders. A generated model is never hand-edited — change the
recipe.

**How a generated prop stands in the game today (and what is owed):** each
`painted_<name>.glb` stands in, at run time, for the scripted model whose
place and footprint it takes (`PaintedLook`, `island_3d.gd`). That kept every
gameplay position, collision and test marker where it was while the look
changed. Folding the painted models into the scenes themselves and deleting
the scripted geometry they cover is owed work, not done.

**Camera:** fixed top-down 3/4, orthographic, looking north. No player camera
control. Under v4 the camera sits closer: a keeper is roughly 12–14% of screen
height when the two are together (frame 10.5 m tall), and it pulls back to
27 m when they separate (20 m lost a keeper off screen; M1). A feel value set from captures, not yet from a
playtest.

**Palette (the ramps — under v4 the key for light, sea, sky, UI and concept prompts; painted textures are not held to exact hexes):**

| Ramp | Steps |
|------|-------|
| Dusk sky (= tide clock) | #191536 → #241d47 → #33265a → #47336d → #61437e → #82558a → #ab6a85 → #d98d78 → #f2ae80 |
| Sea | #244b58 → #2c5d6b → #35707c → #3f818b (glints #f2b285 warm / #d8ecdf moon) |
| Warm story accents | #f6c752, #f2c14e, #ffd97a, #fff3c4 (lantern core) |
| Keeper reds | #c0473b, #c14a3d (scarf, stripes, mittens) |
| Structure neutrals | #ece2d0 (tower white), #3a3340, #453c4a |
| Rock/ground | #1f1b29, #322c3d, #3a3347, highlights #4d4560, #565070 |
| Dry sand | #857a7c (shade), #ad9f97 — sand above the tide line only (author, 2026-12-11) |
| Life greens | #2f4a38, #3d5f4c |
| Creature corals | #d2603f, #cf6f57, #e88a6a |

Lights, the sea, the sky, the UI and every remaining flat material take their
colour from a ramp. Painted textures and generated models are asked for in
these colours' family (muted, earthy, cool world / warm people) but are images,
so no exact-hex check applies to them. The 2D UI art is still checked.

**The warm/cool law (unchanged, and now physical):** cool ramps belong to the
world; warm ramps belong to people, story, and safety. Every **light source** in
the game is warm and means something. The eye finds "the human thing" by finding
the warmth — at night, literally, because the keepers' lantern and the lit
windows are the only things casting it.

**Light tells the story (unchanged):** at most three meaningful warm light
sources per scene (the beam = duty, the lantern = you, the window = them), plus
the sky. The sky is one cool-to-golden directional light and never competes.

**The sky is still the tide clock:** sun/moon colour and angle, ambient colour
and the sea's tint are all driven from the dusk ramp by tide `t`. LOW = golden
dusk, long shadows. HIGH = deep night, moonlight, the tower glowing. The tide
itself is now visible too — a water plane that actually rises over the sand.

**Silhouette-first characters (unchanged):** the two keepers are told apart by
shape — A: sou'wester brim, yellow coat, lantern arm. B: hair bun, scarf tail,
red coat. (Customization at new-game: she picks hers first.)

**Asset pipeline:** every model and texture is rebuilt by `tools/build_models.sh`
and the two scripts in `art/painted/` from sources in the repo — a Blender
script (`art/blender/`), or a recorded recipe (`art/generated/<name>/`,
`art/painted/src/`). Nothing is a hand-saved file.

**Retired by v4:** faceted flat-shaded models, flat palette-colour materials on scenery, the outline on characters only, the far camera. **Retired by v3:** the 4px pixel grid, the dither law, "no rotation on sprites",
sprite sheets and frame grids. The five UI mocks are NOT retired — UI stays flat,
hard-edged and on-palette exactly as `design/UI_BRIEF.md` says.

---

## 7. Content plan — MVP and acts **[CHANGED]**

**MVP = Act 1: "The Light."** Target: ~5 evening sessions for a couple (roughly
one milestone per session, per the one-warm-thing rule).

- Spaces: tower interior (2 floors + lamp room), yard, one tide-governed beach
  with tide pools and a sandbar.
- Session 1 — arrive; clear the hearth; first fire. (Tutorializes the loop.)
- Session 2 — fix the stairs; meet the hermit crab (stage 1); first bottle.
- Session 3 — repair the lamp-room glass; crab stage 2; second bottle; first
  capability tool (basket).
- Session 4 — restore the lens & gears; the logbook found; third bottle points at
  the wreck (Act 2 hook).
- Session 5 — oil, wick, and **relight the lamp together** (co-op gate). The beam
  sweeps the water. Closing beat written to her.
- Systems shipped: tide clock, gather/craft/place, milestones, bottles, one NPC
  arc, keeper's log, shared persistence.

**Act 2: "The Wreck"** — the boat (build it together), the offshore wreck, the
previous keeper's story deepens, gull + seal arcs, catalogue shelf opens.

*Shape, approved by the author 2026-12-12 (reasoning in
`design/ACT2_OUTLINE.md`):* Act 2 finds out **where** Elio went and **who**
answered him, and does not bring anyone home. The keepers rebuild the boat he
left on the slip, learn the one channel through the shoal, and reach the wreck
(*Petrel*) at low water: a camp, two bedrolls, his holed boat, and the pages of
Maren, the salvor who signalled the lighthouse for nine winters. The two of
them went north on the only current there is. The act ends on its co-op gate:
the keepers raise the *Petrel*'s bell, hang it at the tower and ring it
together at dusk, and are answered. Crossing is one-rows-one-lights; **one
keeper may cross alone in fair daylight**, night and mist take two, a gale
closes the sea. Grounding costs the trip, never the cargo. Challenge stays
within pillar 1's three sources.

**Act 3: "The Storm"** — storm season, the cliff path, the mystery resolves, the
finale co-op gate. Post-game: the catalogue, seasonal flotsam, beautification.

---

## 8. Architecture alignment **[CHANGED]**

The scaffold stands; the loop maps onto it as follows.

**Verb → opcode map** (client `Command` ↔ server `match_handler.ts`):

| Player verb | Opcode | Status |
|---|---|---|
| gather | GATHER (1) | scaffolded |
| craft / cook | CRAFT (2) | scaffolded (cooking = recipes with station "stove") |
| place / decorate | PLACE (3) | scaffolded |
| advance restoration | ADVANCE_STEP (4) | scaffolded |
| read bottle / logbook | READ_BOTTLE (5) | scaffolded |
| co-op gate (lamp etc.) | LIGHT_LAMP (6) → generalize to TANDEM(id) | **[CHANGED]** rename: one opcode, `gate_id` payload, reused for all three act climaxes |
| two-person carry | CARRY_ASSIST (7) | **[NEW]** Act-1-optional; both send matching intent on same object |
| session end | LOG_SESSION (8) | **[NEW]** server assembles the keeper's-log entry from the diff history of the session |

**Server owns:** tide clock, spawn-table rolls, all validation, world persistence
(Nakama storage), the keeper's-log assembly. **Client owns:** rendering the sky
from tide state (the palette ramp lookup is literally the tide UI), prediction-free
mirroring via `WorldState`, all cosmetic reactions on `EventBus`.

**Data-driven content (unchanged, now load-bearing):** ItemDef, RecipeDef,
MilestoneDef, BottleDef, NpcDef as `.tres`, mirrored authoritatively server-side.
Acts 2–3 and all five progression axes are new resource files + spawn rows + a
handful of new opcodes at most.

---

## 9. Alignment check — pillars × systems

A quick audit that everything above serves the pillars:

- *Demanding, never cruel* **[v3]**: the tide and the two-person jobs ask for
  skill; wet-not-dead tide fail; no durability/hunger death spirals; no lost
  progress; silent rejects on invalid commands.
- *Better together*: co-op gates at climaxes only; tandem invitations; the second
  silhouette in the window from the very first concept frame.
- *Restoration with purpose*: every milestone chain terminates in a light-related
  function (fire → lamp → beam → boat lantern → storm light).
- *Rhythm, not threat*: sky = tide = clock; sessions end at HIGH tide by design —
  the world itself suggests bedtime.
- *Story in fragments*: bottles are tide-gated so the mystery cannot be binged;
  the log makes every session part of the story you two are writing back.

## 10. The gift layer (unchanged, still the point)

Name the keepers after yourselves; she customizes first. Base the coast on a real
place. Hide notes she'll recognize in the bottles. Write the ending to her. The
keeper's log is the second gift: at the end, it's a book of your evenings together.

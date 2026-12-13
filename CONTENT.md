# CONTENT.md — authored content, Act 1

Author-approved text for every TODO_CONTENT stub, plus the Step-0 design
decisions. For Claude Code: fill each stub from its section below VERBATIM
(these words are final; do not edit, expand, or "improve" them). Lines marked
[SWAP ...] or [PERSONAL ...] are author-private slots: keep the bracketed
default text as placeholder ONLY if the author has not replaced it, and list
any unreplaced slots at the end of your session report.

## Decisions (close these open questions)

- Chowder recipe inputs: 1 fish + 2 kelp. (Unblocks the un-craftable stub.)
- Fish source: tide pools at LOW tide (existing stub is now canon for Act 1).
  "Fishing as an activity" goes on the M11/Act 2 candidate list, not built now.
- Radial mock extra recipe names: FILLER, ignore — with one adoption:
  NEW RECIPE `kelp_tea`: 2 kelp, station stove, no unlock flag. Add ItemDef +
  RecipeDef + server table row.
- Keeper's log voice: neutral-warm "we", 1–3 sentences per entry.
- M4 open question (radial extras): answered above. Close it.

## Story canon (for consistency; do not surface as text)

Elio, the previous keeper, kept the light alone for nine years. Third winter:
something past the shoal, at the old wreck, answered his beam — three flashes,
a pause, three. It speaks only at low tide. He rowed out to answer it and did
not come back. Act 2–3 direction (not yet built): what answered was a person
with a salvaged ship's lantern; Elio is alive; found-alive warm reunion.
The crab witnessed his departure: two lights on the water, one going, one
holding still. The crab knows more than he says.

## Bottles (BottleDef text, in spawn order)

### bottle_1 — "washes in near arrival"
To whoever keeps the light next — if there's anyone. If this is just the sea
reading my mail again, fine. Wouldn't be the first time.

But if you're real — if you're standing in my tower right now — then listen,
because I don't know how many of these will make it to you.

The stove sulks. Feed it small and talk to it, I mean it, it listens. The tide
lies at mid-water — looks patient, isn't. There's a crab down by the pools who
acts like he owns the place. He does. Let him.

Kelp tea before bed. Two cups. Always two, even when I only needed the one.

There's more I should say — why I'm not there saying it — but my hands are
shaking and the tide won't wait for a longer letter.

Light the lamp. Please. Whatever else you fix, fix that.

— Elio

### bottle_2 — mid-restoration
You found the first one. Or you didn't, and I'm talking to the water again. I
do that more than I'd like to admit now.

Here's the part I've never told a living soul. Nine years I kept this light
alone. You send that beam out every night over the black, and nothing —
nothing — ever sends anything back. A light no one answers is just a fire.
You can live with that. You tell yourself you can.

Third winter. Out past the shoal, where the old wreck lies. Something answered.

Three flashes. A pause, long as a held breath. Three more. I counted the
seconds like you count between lightning and thunder — to know how far away a
thing is. Nine seconds. Close enough to row to. Far enough to doubt.

It only speaks on the low tide. I've charted every place it speaks from. Every
chart points at the wreck.

Watch the water past the shoal tonight. Just once. Somebody besides me has to
see it. Somebody has to tell me I'm not —

Just watch.

— E.

### bottle_3 — found with the logbook, pre-relight (Act 2 hook)
Last one. The boat's packed. Tide turns in an hour and I'm going to be on it.

I know how this looks. A man alone too long, rowing out at dusk after a light
in the water. Maybe that's all this is. But I've been answered, friend. Do you
know what that's worth, after nine years of nothing? I can't unhear it. I
won't.

The lamp is yours now. It was never really mine anyway — a light belongs to
whoever it brings home. The lens wants oil. The crank sticks unless two hands
turn it. It always wanted two hands. I only ever had the one pair.

Keep it lit for each other. That's the whole trick of it. Everything else is
weather.

If no one ever reads these — then the sea heard me, and that'll have to do.

But if you're real, and you ever come looking — start at the wreck.

Something out there is answering. It's my turn to answer back.

— Elio. Keeper. Retired, as of the next tide.

### Implementation note (bottles)
bottle_2 references watching the water past the shoal at low tide: add a small
LOW-tide glimmer past the shoal (three slow pulses, pause, three) visible after
bottle_2 is read. Fold into M9 arrival/shore pass. Cheap, pays off the letter.

## The Crab (NpcDef dialogue; voice: ancient deadpan, lines stay short)

### first_meeting
- "New keepers."
- "The tower leaks. The stairs are down. The lamp is dark."
- "You'll want to be stubborn. The last one was."

### name_exchange (one-time, early idle slot)
- "A name. No."
- "Names are for things the sea hasn't decided about."
- "It decided about me a long time ago."

### stage_1_ask (unlock: clear_hearth)
- "You lit the fire. The smoke is crooked. It'll do."
- "Bring me a smooth stone from the pools. Low tide."
- "Why is my business."

### stage_1_delivery (grants: patch_kit recipe)
- "Hm. Round enough."
- "Elio patched the hull cracks with kelp and shavings. I watched him ruin
  four batches before it took. You'll ruin fewer. There are two of you to
  argue about it."

### stage_2_ask (unlock: fix_stairs)
- "The stairs hold. I heard you both on them. The tower likes the sound."
- "It forgot what two sets of feet sound like."
- "Bring me a fish. Small one. The pools owe me."

### stage_2_delivery (grants: chowder recipe; the breadcrumb)
- "Keep it. I don't eat them anymore. I wanted to see if you'd bring it."
- "Elio made chowder when the nights got long. One bowl. He'd talk to the
  steam."
- "The night he rowed out, I was on the rocks."
- "There were two lights on the water. His, going."
- "And the other one. Holding still. Like it was waiting."
- "…Make the chowder. Two bowls. That's the whole recipe, really."

### idle (rotate)
- "The tide is early. It's never early. It's me who's late."
- "I liked the quiet. I like this better. Don't tell the quiet."
- "The lamp watches you work. Towers gossip. Ask any barnacle."
- "Elio counted seconds at the window. I count tides. Mine keep coming back."
- "You two argue like gulls. The good kind of arguing. Keep it."

### idle_after_lamp_lit
- "So. The light's back. …The water noticed. That's all I'll say."

## Keeper's log (templates)

System: one HIGHLIGHT by priority (tandem/lamp > milestone > bottle > crab
stage > first craft > caught-by-tide > gathering) + 0–2 FLAVOR + occasional
CLOSER (~every 3rd entry). {items} = "driftwood and kelp" lists. SOLO variants
when one keeper played.

### highlights.milestones
- clear_hearth: "We cleared the hearth and coaxed a fire from it. The tower is
  warm for the first time in years."
- fix_stairs: "The stairs hold again. We tested every step twice, then raced
  up them once."
- repair_glass: "New glass in the lamp room. The dusk comes through it clean."
- restore_lens: "The lens turns. All that brass, waiting all this time to
  shine."
- relight_lamp: "Tonight we lit the lamp — both hands on the crank, the way it
  wants. The beam went out over the water, and we watched it go, and neither
  of us said anything for a while."

### highlights.story
- bottle_read: "A bottle came in on the tide. Elio's hand again. We read it
  twice."
- bottle_read_alt: "The sea brought another letter. We are starting to know
  the man who wrote them."
- crab_stage_1: "The crab asked us for something today. We suspect it was a
  test."
- crab_stage_2: "The crab talked about Elio tonight. Two lights on the water,
  he said. He wouldn't say more."
- caught_by_tide: "The tide caught {keeper} on the sandbar. Wet boots, wounded
  pride, nothing worse."
- caught_by_tide_SOLO: "The tide caught me out. I know better. It knows I know
  better."

### flavor
- gather: "Gathered {items} off the low tide."
- gather_alt: "The pools were generous today: {items}."
- first_chowder: "Chowder night. One bowl each — the crab insists that's the
  whole recipe."
- kelp_tea: "Two cups of kelp tea before the tide turned. Elio was right about
  the second cup."
- first_patch_kit: "Patched what needed patching. Elio ruined four batches
  learning this. We ruined {count}."
- craft_generic: "Made {item}. The workbench is starting to feel like ours."

### closers
- "The tower creaked all evening. Approvingly, we think."
- "The crab watched from the rocks. He denies it."
- "Sea calm. Lamp waiting. Us too."
- "A good day's keeping."
- closer_SOLO: "Kept the light alone tonight. It missed the other set of feet.
  So did I."

## Milestone board descriptions (MilestoneDef display text)

- clear_hearth: "Ash and old nests. Under them, a hearth that remembers how."
- fix_stairs: "Eleven steps, four of them liars. The lamp room is worth the
  climb."
- repair_glass: "Salt wind through broken panes. The lamp deserves better
  weather."
- restore_lens: "A lens is just glass that learned to reach. This one has
  forgotten. Remind it."
- relight_lamp: "Oil. Wick. Two hands on the crank. It was always meant to be
  two."

## Closing beat (after the tandem relight; paced lines over the beam)

The lamp takes.

The beam goes out over the water — past the pools, past the shoal, past the
old wreck — and for the first time in nine years, this coast answers the dark.

Somewhere out there, a man who was answered once is watching the horizon.
Tonight it answers again.

A light kept by one is a vigil.
A light kept by two is a home.

The tide will be back in the morning.
So will you.

[FINAL CARD — after a beat of black:]
[PERSONAL — the author's line to her. Do not write this. If unfilled, ship the
in-fiction text only and end after "So will you."]

## Author checklist (the [SWAP]/[PERSONAL] slots)

Status as shipped (2026-07-30):

1. bottle_1 — homely instruction — **FILLED** ("Kelp tea before bed. Two cups…")
2. bottle_2 — private counting/signal reference — **FILLED** ("Nine seconds.
   Close enough to row to. Far enough to doubt.")
3. bottle_3 — blessing line — **FILLED** ("Keep it lit for each other…")
4. log kelp_tea — tea ritual line — **FILLED** ("Elio was right about the second
   cup.")
5. closing final card — HER LINE — **INTENTIONALLY OMITTED.** No default exists
   and none was invented. The relight beat ends on "So will you." When this is
   written, it goes in `godot/ui/relight_beat.gd` after `CLOSING_TEXT`;
   `verify_m7.sh` asserts that nothing stands in for it until then.

All four [SWAP] slots now carry authored text rather than markers. Nothing in
`godot/content/` contains a "[SWAP" string.

---

## Lead-authored content (2026-12-10)

Written by the implementation lead after the author's instruction of
2026-12-10 ("you should be able to create and decide a true story"). Everything
ABOVE this line is the author's and is untouched. Everything below is offered
in the same voice and is the author's to cut or rewrite. The [PERSONAL] final
card is still nobody's to write but the author's.

### The sea chest (the first two-person carry — DESIGN §5)

Canon: the night he left, Elio packed two things — the boat, and a sea chest he
meant to take with him. He got the chest as far as the low-water sand on the
west bar and no further. It is the same sentence as the crank: "It always
wanted two hands. I only ever had the one pair." It has sat there a year,
half-buried, uncovered at every low tide and drowned at every high one.

What is in it: the things a man who kept two of everything could not bring
himself to use alone. His second lantern, never lit. And the brass and glass he
had been putting by for the lens.

Rules as built (`sea_chest` in `match_handler.ts`):
- It lies on the west sandbar: reachable at LOW water only.
- An end each, or it does not move. Carried to the cottage door, it is home.
- Left on sand the tide is about to cover, the sea takes it back to where it
  lay. It costs the attempt. It never costs the chest.
- Home, it grants: the second lantern (keeper B carries a light from then on),
  and 3 brass scrap + 2 glass shards — exactly the lens's price, so the two of
  you can skip that gathering. A shortcut, not a gate: the lens can still be
  paid for the slow way, alone (DESIGN §5, lead's call).

#### Prompts
- unheld: "Take an end"
- one holder, to the other keeper: "Take the other end"
- one holder, to that keeper: "Let go — it takes two"
- carried: "Set it down"

#### Keeper's log — highlights.story
- sea_chest_home: "We carried Elio's sea chest up from the sandbar, an end
  each, the only way it moves. Inside: brass, glass, and a second lantern,
  never lit. He kept two of everything, and now there are two of us to use
  them."

#### The Crab — idle_after_chest_home (one line, for the M15 port)
- "That chest sat on the bar a year. One pair of hands got it that far. I
  watched him try. …I am glad it was not me who had to say so."

### The weather (lead-authored, 2026-12-11 — DESIGN §2, PLAN M16)

Rules the author approved ("I like it all", 2026-12-11): mist shortens sight; a
gale takes two metres more beach; rain fills the tide pools; a gale leaves the
sand full of driftwood, kelp, brass and glass once it has blown out.

Log line, written once for an evening a gale blew through (`weather:gale`):

> A gale came through. We sat it out by the fire and listened to it try the
> door. When it had blown itself out, the sand was full of what it had dropped.

### The storm night (lead-authored, 2026-12-11 — DESIGN §5, PLAN M16 slice 4)

Canon: Elio kept the lamp oil in a lean-to by the cottage, well away from the
lamp, and pumped it up the tower by hand. In a storm the lamp drinks it.

Prompts: "Take a can of oil" · "Your hands are full" · "Pour the oil" ·
"Work the pump". On any other evening the two read "Elio's oil store" and
"The lamp's oil pump".

Item: **Bell Rope** (`bell_rope`) — off the wreck's bell; what the sea leaves
on the bar after a storm that was held. It does nothing yet: Act 2 uses it.

Log line for a storm that was held (`storm:held`):

> The storm came for the lamp: one of us on the pump, one running oil across
> the yard in the dark, the beam the only way to tell where home was. It held.
> In the morning the sea had left something on the bar.

Log line for a storm that was lost (`storm:lost`):

> The storm took the flame tonight. It did not take anything else. We sat with
> the dark a while, then went up and put our hands on the crank again.

### Act 2 — the wreck pages (lead's DRAFT for the author's edit, 2026-12-12)

The author approved the Act 2 shape and asked the lead to draft these ("you
draft the pages"). They are drafts: the author edits or replaces them before
they go in the build. Nothing here is in the game yet.

Canon added by the approved outline (`design/ACT2_OUTLINE.md`):
- The wreck is the *Petrel*, a coaster. What answered Elio was **Maren**, a
  salvor who came for the *Petrel*'s bronze bell and lost her boat on the same
  shoal. Her signal — three, a pause, three — was the *Petrel*'s own.
- Elio rowed out on a falling tide and holed his boat under the wreck's bow.
  One boat between them, the wreck's skiff, and the set past the shoal runs
  north and does not give a small boat back. They went north.
- The bell is in the hold. Its rope is what the sea leaves on the bar after a
  held storm. Rung at the tower by both keepers, it is answered.

Voice: Maren is plain and dry where Elio is not. She counts things. She does
not explain how she feels; it shows in what she bothers to write down. Pages
are found one per visit, like the bottles: they wash in, they cannot be binged.

#### wreck_page_1 — the deckhouse, first time aboard

*Petrel*, coaster, on the shoal. I did not put her here. I came for her bell.

Bronze, forty pounds, her name cast in it. A bell like that buys a winter. I
had a boat, a grapnel and a good forecast. I still have the grapnel.

So. For whoever counts after me. Water: rain off the deckhouse roof, when it
rains. Food: the pools at low water — limpets, and a fish if I am quick.
Driftwood dries on the stove pipe in two days. The stove is a paint tin. It
draws.

There is a lighthouse inshore. It is lit, so it is kept. I have the ship's
signal lantern and I know one signal, hers: three, wait, three. Every low
water, when the deck is dry enough to stand on, I show it.

The beam comes over me every nine seconds and goes on.

— M.

#### wreck_page_2 — the deckhouse, second time aboard

Second winter. I have stopped being angry with him. A keeper looks at ships
and at weather. Nobody looks at a wreck. That is what a wreck is.

Third winter. He has seen it. I know because the beam did a thing it has never
done: it stopped. Held on me the length of a breath, and went on. Next low
water, the same.

That was six winters ago.

I thought, he will come at slack water in the morning, like a sensible man. He
did not come. He watched. Six years he has held that beam on me one breath a
night, and I have shown three, wait, three, and neither of us has stopped, and
I could not tell you which is the more stubborn.

I have wintered with worse company than a light that waits.

— M.

#### wreck_page_3 — the deckhouse, third time aboard (two hands)

He came at dusk on a falling tide, which no sensible man does, and put his
boat on the rocks under my bow with a plank stove in. Nine years making up his
mind and he could not wait for morning.

He says his name is Elio. He says a great deal. I had forgotten how much room
a voice takes up.

One boat between us now, the *Petrel*'s skiff, and the set past the shoal runs
north and does not give a small boat back. We have talked it round for two
days. North, then — the next light up the coast — and home when a boat can be
had.

*[in another hand]*

If you're reading this you came looking, and you found the lamp dark, or you
lit it. I hope you lit it.

We can't see the island from where we're going. But the *Petrel*'s bell
carries nine miles on a still night — Maren swears to it, and she doesn't
swear to much. It's down in the hold. The rope went years back; the sea has it,
and the sea gives things back when it's ready.

Hang it at the tower and ring it at dusk. It's a two-hand bell. Everything out
here is. We'll hear it, and we'll answer.

— E. & M.

#### Notes for the author on these drafts
- Page 2 has Elio stopping the beam on her for a breath each night. That is
  new: nothing in the bottles says he did. It fits "Close enough to row to.
  Far enough to doubt." Cut it if he would not have.
- "Every nine seconds" is the lamp's real turn in the game, and the same nine
  Elio counted in bottle_2. If that echo is unwanted, change one of them.
- Page 3 is the only place the two voices meet. The closing instruction is
  what the Act 2 climax rests on.

### Act 2 — Elio's slip and the boat (lead-authored, 2026-12-12; PLAN M18)

In the game. The author's to cut or rewrite, like everything below the line.

Canon: east of the tower, under nine years of marram, is the slip Elio
launched from, and on it the ribs of the boat he did not take. His plans are
still nailed to a post beside it. The lit lamp is what opens it: until then
the plans can be read and nothing can be begun.

The five steps (a second list on the same board; every cost is something Act 1
already taught the keepers to find or make — no new items):

| Step | Costs | Board line |
|---|---|---|
| Lay the Keel | 8 driftwood | Nine years under the marram and the old ribs still know their shape. They want a spine. |
| Plank Her | 6 driftwood, 2 brass scrap | Board over board, brass through both. She starts to look like something that floats. |
| Pitch the Seams | 2 lamp oil, 2 kelp | Kelp ash and lamp oil, hot. It smells like every harbour there ever was. |
| Shape the Oars | 4 driftwood, 1 patch kit | Two of them. He kept two of everything. |
| Fit the Bow Bracket | 1 brass scrap, 1 glass shard | A hook for a lantern, out over the water. Somebody has to see the rocks first. |

The launch: built, she is taken down the slip and set on the last of the sand
at low water; the tide floats her and she lies at the pier end. An end each
is the quick way. One keeper alone can do it, on the rollers, at about half
the pace — routine progress never needs both (DESIGN §5).

Prompts: "Read Elio's plans" · "Take her down the slip" · "Take the other end"
· "Set it down" · "Take the oars" · "Sit in the bow" · "Step ashore".

Board header: "ACT TWO · THE BOAT".

Keeper's log:
- boat_keel: "We found Elio's slip under the marram, and the ribs of the boat
  he did not take. Tonight she has a keel again."
- boat_planking: "Planked her. We keep walking round her to look."
- boat_pitch: "Pitched the seams. Our hands will smell of it for a week."
- boat_oars: "Two oars, shaped and matched. We argued about which was the
  good one."
- boat_bracket: "The lantern bracket is on her bow. She is a boat. All she
  wants now is the water."
- the launch: "We took her down the slip and set her on the last of the sand.
  The tide came in and lifted her off as if it had been waiting."

Departures from the approved outline, for the author to overrule: the outline
had heavy timber, planks and pitch as their own items, and the launch at high
water. Built: existing items only, and a launch at LOW water (the foot of the
slip is under the sea at any other time, and a keeper standing there is
caught by it).

### Story audit, 2026-12-11 (lead)

Read in play order against the author's rules above. Changes, all to
lead-authored text only:

- The sea chest and held-storm log entries ran to four sentences; the log's
  rule is 1–3. Both are now three.
- The crab had nothing to say about the chest or a storm. Two lines join his
  idle rotation once they have happened (`idle_noticed` on his NpcDef):
  - after the chest is home: the `idle_after_chest_home` line written for M15
    (above), which had never been wired into the game.
  - after a storm is held: "I have watched that lamp go out in less wind.
    …There were two of you. That is the only difference. It is all of it."

Nothing in the author's text was changed, and nothing in it conflicts with
the chest, the oil store or the bell rope.

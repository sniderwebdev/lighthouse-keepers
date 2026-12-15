// match_handler.ts — the authoritative shared world.
//
// This is where co-op "truth" lives. The match holds the canonical world state,
// advances the tide on a fixed tick, validates every incoming command, applies
// it, persists to storage, and broadcasts diffs back to both keepers.
//
// Build with the Nakama TypeScript runtime (tsc -> build/index.js, loaded by the
// server). Register in main.ts via initializer.registerMatch("lighthouse", {...}).
//
// Keep OP_* and the payload shapes IN SYNC with godot/game/command.gd.
//
// NOTE ON STATE: everything mutable lives in the per-match `state` object that
// Nakama threads through every handler. Module-level globals are shared by ALL
// matches in the process, so two world codes would silently trample each other.

const OP = {
  GATHER: 1,
  CRAFT: 2,
  PLACE: 3,
  ADVANCE_STEP: 4,
  READ_BOTTLE: 5,
  TANDEM: 6,       // co-op gate: { gate_id } — fires when BOTH slots submit in window
  CARRY_ASSIST: 7, // two-person carry: { object_id, hold, slot }
  LOG_SESSION: 8,  // request session log entry assembly
  CAUGHT: 9,       // { slot, zone } — "the water reached me". Validated, not trusted.
  TALK: 10,        // { npc_id, slot } — advance an NPC's stage if its conditions hold
  CLAIM: 11,       // { slot } — a second player on this connection joins mid-session

  STORM: 13,       // storm night: { slot, act: "can" | "pour" | "pump" }

  BOAT: 14,        // the boat: { boat_id, slot, seat: "oars" | "bow" | "ashore" }

  // The shoal crossing (M19): { slot, boat_id, zone } — the rower takes the
  // boat through a passage into another place. Planned as opcode 9, which
  // 9/10/11 had been spent on by then. Next free opcode is 15.
  ENTER_ZONE: 12,

  // Not commands. Where a keeper APPEARS to be is presentation, not authoritative
  // shared state (PLAN.md M1): never validated against the world, never persisted,
  // never merged into WorldState. Relayed only.
  POSE: 20,        // client -> server: { slot, x, y, f, t, r }
  POSE_ECHO: 120,  // server -> clients: { poses: { slot: {x,y,f,t,r} } }

  STATE_DIFF: 100, // server -> client
};

// Keeper slots: the two identities of the world. Connections CLAIM slots —
// one each online, both for couch play. All gameplay logic keys off slots.
type Slot = "keeper_a" | "keeper_b";
const SLOTS: Slot[] = ["keeper_a", "keeper_b"];
const TANDEM_WINDOW_MS = 10000;

// The loop is the only place incoming messages are drained, so it also caps how
// fast poses can be relayed. Clients send position at 10Hz (PLAN.md M1), so the
// loop has to run at least that often or the mirror stutters at 2Hz.
const TICK_RATE = 10;                // loops per second
const SECONDS_PER_CYCLE = 480;       // full LOW->...->LOW
const PHASES = ["LOW", "MID", "HIGH", "MID"]; // STORM injected occasionally

const STORAGE_WORLDS = "worlds";

// A world with nobody in it eventually stops existing, and is rebuilt from
// storage on the next join. Without this, every match ever created lives forever
// — including the ones discarded when two keepers race to create the same world.
// Generous, because a freshly created match is empty until its creator joins.
const IDLE_TERMINATE_TICKS = TICK_RATE * 120;   // two minutes

// Which phases each shore zone is walkable in, concentric from the tower
// (DESIGN.md §2). LOW opens everything; each step in gives one zone back to the
// sea. This table is authoritative — the client mirrors it to place barriers,
// but only this copy decides whether a keeper was really caught.
const ZONE_PHASES: { [zone: string]: string[] } = {
  sandbar: ["LOW"],
  mid_beach: ["LOW", "MID"],
  yard: ["LOW", "MID", "HIGH"],
  tower: ["LOW", "MID", "HIGH", "STORM"],
};

// Caught by the water: you wade home wet and walk slow for a bit. You lose
// nothing — not inventory, not progress, not time you cared about. Cozy, not
// cruel (DESIGN.md §1, pillar 1).
const SLOW_WALK_MS = 20000;

// A session ends when the world has been empty this long. The log is written
// then — one entry for the evening, not one per departure.
const SESSION_END_TICKS = TICK_RATE * 60;   // one minute

// The bottles. Story arrives on the tide and cannot be binged (DESIGN §2, §9):
// a row is eligible only once its cycle has come round and whatever it waits on
// has happened. The letters themselves are the author's to write.
interface BottleDef {
  chapter: number;
  requires_flag: string;
  min_tide_cycle: number;
  weight: number;
  sets_flag: string;
}
const BOTTLES: { [id: string]: BottleDef } = {
  bottle_01: { chapter: 1, requires_flag: "", min_tide_cycle: 0, weight: 1, sets_flag: "read_bottle_01" },
  bottle_02: {
    chapter: 2, requires_flag: "read_bottle_01", min_tide_cycle: 1, weight: 1,
    sets_flag: "read_bottle_02",
  },
  bottle_03: {
    chapter: 3, requires_flag: "read_bottle_02", min_tide_cycle: 2, weight: 1,
    sets_flag: "read_bottle_03",
  },
};

// The neighbours. Each stage is a small ask, a reveal, and something you can now
// do (DESIGN §4, axis 3) — here, the stage that teaches you a recipe.
interface NpcStage {
  requires_flag: string;
  grants_flag: string;
  /// An item this stage wants handed over. The stage does not advance until it
  /// is in the shared basket, and handing it over spends it — "bring me a
  /// smooth stone" is not rhetorical.
  needs_item?: string;
}
// The co-op gates. Reserved for climaxes only (DESIGN §5): never for routine
// progress, because gating the ordinary on both of you being online is how a
// game about two people becomes a game about scheduling.
interface GateDef {
  requires_flag: string;   // what must already be true for the gate to be armed
  grants_flag: string;
}
const GATES: { [id: string]: GateDef } = {
  // Act one's climax. The lamp has to be fuelled first — funding the relight is
  // what ADVANCE_STEP does; lighting it is what the two of you do.
  relight_lamp: { requires_flag: "lamp_ready", grants_flag: "lamp_lit" },
};

// ---- THE STORM NIGHT (DESIGN §5 source 3, PLAN.md M16 slice 4) -----------------
//
// A gale that arrives at high water, once the lamp is lit and both keepers are
// here, is a storm night. The lamp drinks its oil and the flame drops. One
// keeper works the pump at the tower's foot; it only lifts while there is oil
// in the filler, and the other carries that oil, a can at a time, from the
// store by the cottage — across the yard, in the dark, a stride from the
// surge. Held to the end, the sea leaves something no other night does. Lost,
// the lamp is dark until the two of them relight it. Nothing is ever taken.
//
// Everything here is OUTDOORS on purpose: on the couch both keepers share one
// screen and go through doors together, so a job with one inside and one
// outside could not be played by the people this game is for.
//
// Every number is a FEEL value and a guess until a logged playtest says so.
const STORM_SECONDS = 90;         // how long the storm asks it of you
const STORM_FALL_SECONDS = 45;    // a full flame, left alone, is out in this long
const STORM_RISE_SECONDS = 30;    // an empty flame, pumped with oil, is full in this long
const STORM_CAN_SECONDS = 5;      // how long one can keeps the pump lifting
const STORM_OIL_CAP_SECONDS = 10; // the filler holds two cans
const STORM_STROKE_MS = 2500;     // one stroke of the pump keeps it working this long
const STORM_EVERY_CYCLES = 3;     // at most one evening in three
const STORM_CHANCE = 0.35;        // when one is due, how likely this high water brings it
const STORM_REACH = 2.6;          // metres from a station that counts as at it
const STORM_ROOM = "island3d";
// Mirrors the StormStation3D nodes in godot/scenes/island_3d.tscn.
const STORM_PUMP = { x: 49.6, z: 7.6 };
const STORM_STORE = { x: 34.0, z: 7.0 };
const STORM_HELD_FLAG = "storm_held";

interface Storm {
  ends: number;                          // wall-clock ms
  flame: number;                         // 0..1
  oil: number;                           // seconds of lift in the filler
  strokes: { [slot: string]: number };   // slot -> ms of their last stroke
  cans: { [slot: string]: boolean };     // slot -> carrying a can
  sent: number;                          // ms of the last broadcast
}

/// Pure: one step of the flame. It rises only while somebody is pumping AND
/// there is oil to lift; otherwise it falls.
function stormStep(flame: number, oil: number, pumping: boolean, dt: number): { flame: number; oil: number } {
  if (pumping && oil > 0) {
    return { flame: Math.min(1, flame + dt / STORM_RISE_SECONDS), oil: Math.max(0, oil - dt) };
  }
  return { flame: Math.max(0, flame - dt / STORM_FALL_SECONDS), oil: oil };
}

// ---- THE BOAT (DESIGN §7 Act 2, PLAN.md M17) ---------------------------------
//
// One rows, one sits in the bow with the light. The server owns WHO is aboard
// and in which seat, and where the boat lies when nobody is at the oars. While
// somebody rows, the boat is wherever the rower's pose says it is — the same
// trust the carry gives a pose, for the same reason: being somewhere buys
// nothing a command would not grant. How fast she goes and what she strikes
// are feel, and live on the client (like walk speed).
interface BoatDef {
  room: string;
  home: [number, number];        // where she lies in a world that has never moved her
  reach: number;                 // how near you must stand to step aboard
  landings: [number, number][];  // where you may step ashore
  landing_radius: number;        // how near a landing the boat must lie
  requires_flag?: string;        // she is not in the water until the world has this
  // Ways out of a place by water, keyed by the place she is in: row to within
  // `radius` of `at` and she may pass to `to`, arriving at `arrive`.
  passages?: { [from: string]: BoatPassage };
  away_landings?: { [room: string]: [number, number][] };   // landings in places other than `room`
}
interface BoatPassage { to: string; at: [number, number]; radius: number; arrive: [number, number] }
interface BoatRest { x: number; z: number; r?: string }       // r: the place she lies in, if not her home
interface BoatCrew { oars?: Slot; bow?: Slot }

const BOATS: { [id: string]: BoatDef } = {
  // The test sea's skiff (story-free, like the feel room). Elio's boat joins
  // this table when the slip is built (M18).
  skiff: { room: "sea3d", home: [39.8, 16.0], reach: 3.6, landings: [[43.0, 16.0]], landing_radius: 3.6 },
  // The boat the keepers build on Elio's slip (M18). Launched, she lies off
  // the island's pier head.
  elios_boat: {
    room: "island3d", home: [28.4, 38.2], reach: 3.6, landings: [[30.5, 37.4]], landing_radius: 3.8,
    requires_flag: "boat_launched",
    passages: {
      island3d: { to: "shoal3d", at: [28.4, 39.0], radius: 4.5, arrive: [88.0, 20.0] },
      shoal3d: { to: "island3d", at: [93.0, 20.0], radius: 6.0, arrive: [28.4, 38.2] },
    },
  },
};

/// Pure: which place a boat is in.
function boatRoomOf(def: BoatDef, rest: BoatRest): string {
  return rest.r || def.room;
}

/// Pure: may this crew take the boat through a passage now? "" if so, else why
/// not. The author's rule (2026-12-12): one keeper may cross alone in fair
/// daylight; night and mist take two; a gale closes the sea.
function passageRefusal(crew: BoatCrew, phase: string, weather: string): string {
  if (weather === "gale") return "gale";
  const two = !!crew.oars && !!crew.bow;
  if (weather === "mist" && !two) return "mist";
  if (phase === "HIGH" && !two) return "night";
  return "";
}

/// Pure: where the boat is right now — under the rower, or where she was left.
function boatAt(rest: BoatRest, rower: Pose | undefined, def: BoatDef): BoatRest {
  const room = boatRoomOf(def, rest);
  if (rower && rower.r === room) return { x: rower.x, z: rower.y, r: room };
  return { x: rest.x, z: rest.z, r: room };
}

/// Pure: may a keeper standing at `pose` step aboard a boat lying at `at`?
function boatCanBoard(def: BoatDef, pose: Pose | undefined, at: BoatRest): boolean {
  if (!pose || pose.r !== boatRoomOf(def, at)) return false;
  return planeDist(pose.x, pose.y, at.x, at.z) <= def.reach;
}

/// Pure: is a boat lying at `at` close enough to a landing to step off?
function boatCanLand(def: BoatDef, at: BoatRest): boolean {
  const room = boatRoomOf(def, at);
  const landings = room === def.room ? def.landings : ((def.away_landings || {})[room] || []);
  for (let i = 0; i < landings.length; i++) {
    if (planeDist(at.x, at.z, landings[i][0], landings[i][1]) <= def.landing_radius) return true;
  }
  return false;
}

/// Pure: which seat a slot holds, if any.
function boatSeatOf(crew: BoatCrew, slot: Slot): string {
  return crew.oars === slot ? "oars" : crew.bow === slot ? "bow" : "";
}

// ---- THE TWO-PERSON CARRY (DESIGN §5, PLAN.md M14) ---------------------------
//
// Some things are too heavy for one keeper. Each takes an end; while both hold,
// it goes where the two of them go; whoever lets go sets it down. Pull too far
// apart and it is set down for you. It is never lost and never reset: a fumbled
// carry costs the walk, not the thing (demanding, never cruel).
//
// The server owns who is holding and where the thing rests. It reads the poses
// it already relays — the one place a pose is trusted for more than drawing —
// and only to answer "are you near it" and "where is the middle of you two".
interface CarryDef {
  room: string;             // poses from any other room cannot touch it
  home: [number, number];   // where it rests in a world that has never moved it
  reach: number;            // how near you must stand to take an end
  tether: number;           // further apart than this and it is set down
  socket: [number, number]; // where it is wanted
  socket_radius: number;
  grants_flag: string;      // set when it is set down on the socket
  grants_items?: { [item: string]: number };   // and what was inside it
  requires_flag?: string;   // it cannot be taken up until the world has this
  solo?: boolean;           // one keeper can move it alone (the client makes that slow)
  floats?: boolean;         // the tide does not take it back: it is a boat
}

// How far inland a point is, in metres from the low-water line, per room. The
// tide covers everything below 11 m at MID and below 22 m at HIGH. This is the
// one piece of geometry the server knows, and it knows it for one reason: to
// say whether a thing left on the sand is about to be under water. Mirrors
// isle_u() in art/blender/build_models.py — change them together.
const ROOM_INLAND: { [room: string]: (x: number, z: number) => number } = {
  island3d: function (x: number, z: number): number {
    const a = 36.0 - z + 2.0 * Math.sin(x * 0.17);
    const b = x - 6.0 + 1.5 * Math.sin(z * 0.23);
    const k = 3.0;
    const m = Math.min(a, b);
    return m - k * Math.log(Math.exp(-(a - m) / k) + Math.exp(-(b - m) / k));
  },
};
const FLOOD_LINE: { [phase: string]: number } = { LOW: -1000, MID: 11, HIGH: 22, STORM: 22 };

// WEATHER WITH TEETH (DESIGN.md §2, approved by the author 2026-12-11).
// A gale drives the sea further up the sand than the tide alone would: this
// many metres more, at MID and at HIGH. Low water is still low water. Mirrored
// by SURGE in godot/scenes/island_3d.gd — change them together. Feel value.
const WEATHER_SURGE: { [kind: string]: number } = { clear: 0, mist: 0, rain: 0, gale: 2 };
// Rain fills the pools: these come back the moment it starts, whatever cycle
// they were taken on.
const RAIN_FILLS: string[] = ["fish_stub", "smooth_stone"];
// What a gale throws up the beach, there for the taking once it has blown out.
const GALE_FLOTSAM: string[] = ["driftwood", "kelp", "brass_scrap", "glass_shard"];

/// Pure: how far inland the water reaches, for this tide under this weather.
function floodLine(phase: string, weather: string): number {
  const line = FLOOD_LINE[phase];
  if (line === undefined) return -1000;
  return line <= 0 ? line : line + (WEATHER_SURGE[weather] || 0);
}

/// Pure: is a thing resting here under water at this phase?
function carryFlooded(def: CarryDef, rest: CarryRest, phase: string, weather: string): boolean {
  const inland = ROOM_INLAND[def.room];
  if (!inland || rest.placed || def.floats) return false;
  return inland(rest.x, rest.z) < floodLine(phase, weather);
}
const CARRYABLES: { [id: string]: CarryDef } = {
  // A fixture for the story-free feel room: a heavy crate, and a mark to set it
  // on. TODO_CONTENT: what Act 1's keepers actually carry, and what carrying it
  // earns them, is the author's to decide.
  feel_crate: {
    room: "feel3d", home: [34.5, 12.5], reach: 2.0, tether: 3.4,
    socket: [44.0, 16.0], socket_radius: 1.0, grants_flag: "feel_crate_placed",
  },
  // Elio's sea chest (CONTENT.md, "Lead-authored content"). It lies on the west
  // sandbar where one pair of hands had to leave it; home is the cottage door.
  // Inside: his second lantern, and the lens's price in brass and glass.
  sea_chest: {
    room: "island3d", home: [12.0, 17.0], reach: 2.0, tether: 3.4,
    socket: [36.8, 9.4], socket_radius: 1.3, grants_flag: "second_lantern",
    grants_items: { brass_scrap: 3, glass_shard: 2 },
  },
  // The boat on Elio's slip (DESIGN §7 Act 2, PLAN M18), once she is built.
  // An end each down the slip; or one keeper alone, on the rollers, slowly —
  // routine progress never needs both (DESIGN §5). Set on the foot of the
  // slip, the next tide floats her: she is launched, and lies at the pier.
  elios_boat: {
    room: "island3d", home: [60.5, 11.0], reach: 3.2, tether: 5.6,
    socket: [60.5, 28.0], socket_radius: 1.6, grants_flag: "boat_launched",
    requires_flag: "boat_ready", solo: true, floats: true,
  },
};

interface CarryRest { x: number; z: number; placed: boolean; }

function planeDist(ax: number, az: number, bx: number, bz: number): number {
  const dx = ax - bx;
  const dz = az - bz;
  return Math.sqrt(dx * dx + dz * dz);
}

/// Pure: may a keeper standing at `pose` take an end of a thing resting at `at`?
function carryCanReach(def: CarryDef, pose: Pose | undefined, at: CarryRest): boolean {
  if (!pose || pose.r !== def.room) return false;
  return planeDist(pose.x, pose.y, at.x, at.z) <= def.reach;
}

/// Pure: are two holders still close enough to be carrying one object?
function carryTogether(def: CarryDef, a: Pose | undefined, b: Pose | undefined): boolean {
  if (!a || !b || a.r !== def.room || b.r !== def.room) return false;
  return planeDist(a.x, a.y, b.x, b.y) <= def.tether;
}

const CARRY_SOLO_AHEAD = 1.4;   // mirrors Carryable3D.SOLO_AHEAD

/// Pure: where a thing one keeper moved alone ends up when they let it rest.
function carrySetDownOne(def: CarryDef, a: Pose): CarryRest {
  // It goes ahead of them, a stride and a half: that is where it comes to rest.
  const turn = (a.f & 7) * Math.PI / 4;
  const x = a.x + Math.cos(turn) * CARRY_SOLO_AHEAD;
  const z = a.y - Math.sin(turn) * CARRY_SOLO_AHEAD;
  if (planeDist(x, z, def.socket[0], def.socket[1]) <= def.socket_radius) {
    return { x: def.socket[0], z: def.socket[1], placed: true };
  }
  return { x: x, z: z, placed: false };
}

/// Pure: where a thing ends up when set down between two keepers.
function carrySetDown(def: CarryDef, a: Pose, b: Pose): CarryRest {
  const x = (a.x + b.x) / 2;
  const z = (a.y + b.y) / 2;
  if (planeDist(x, z, def.socket[0], def.socket[1]) <= def.socket_radius) {
    return { x: def.socket[0], z: def.socket[1], placed: true };
  }
  return { x: x, z: z, placed: false };
}

// The crab in full (CONTENT.md): meet him, then two ask/deliver pairs. Each
// pair is a small errand that ends in a recipe, so the neighbour axis and the
// crafting axis advance together (DESIGN §4).
//
// The asks gate on restoration flags and the deliveries gate on the item, so
// the order is: clear_hearth -> he asks for a stone -> you bring it and he
// teaches patch_kit -> patch_kit lets you fix_stairs -> he asks for a fish ->
// you bring it and he teaches chowder.
const NPCS: { [id: string]: NpcStage[] } = {
  hermit_crab: [
    { requires_flag: "", grants_flag: "crab_met" },
    { requires_flag: "hearth_lit", grants_flag: "crab_asked_stone" },
    {
      requires_flag: "crab_asked_stone", grants_flag: "crab_taught_patch_kit",
      needs_item: "smooth_stone",
    },
    { requires_flag: "stairs_fixed", grants_flag: "crab_asked_fish" },
    {
      requires_flag: "crab_asked_fish", grants_flag: "crab_taught_chowder",
      needs_item: "fish_stub",
    },
  ],
};

// The spawn table. Every resource node in the world: what it gives, how much,
// which zone it sits in, and how many tide cycles until the sea brings it back.
// Authoritative — the scene places matching ids but has no say in the yields.
// Expanding the game is adding rows here (DESIGN.md §2, "tide as content
// delivery"), not writing code.
interface NodeDef {
  item: string;
  yield: number;
  zone: string;
  respawn_cycles: number;
  /// The sea has not brought this until the flag is true.
  requires_flag?: string;
}

/// A node the sea does not restock. Expressed as a respawn interval longer than
/// any world will live rather than as a special case, so `nodeIsReady` stays one
/// line of arithmetic with no "unless" in it.
const NEVER_RESPAWNS = 1000000;
const NODES: { [id: string]: NodeDef } = {
  // What a held storm leaves on the bar: the bell rope off the wreck (Act 2's
  // first thread). Once, ever.
  bell_rope_01: { item: "bell_rope", yield: 1, zone: "sandbar", respawn_cycles: NEVER_RESPAWNS, requires_flag: STORM_HELD_FLAG },
  driftwood_01: { item: "driftwood", yield: 3, zone: "sandbar", respawn_cycles: 1 },
  driftwood_02: { item: "driftwood", yield: 1, zone: "mid_beach", respawn_cycles: 1 },
  driftwood_03: { item: "driftwood", yield: 1, zone: "mid_beach", respawn_cycles: 1 },
  driftwood_04: { item: "driftwood", yield: 2, zone: "yard", respawn_cycles: 2 },
  kelp_01: { item: "kelp", yield: 2, zone: "sandbar", respawn_cycles: 1 },
  kelp_02: { item: "kelp", yield: 1, zone: "mid_beach", respawn_cycles: 1 },
  brass_scrap_01: { item: "brass_scrap", yield: 1, zone: "sandbar", respawn_cycles: 2 },
  glass_shard_01: { item: "glass_shard", yield: 1, zone: "sandbar", respawn_cycles: 2 },
  glass_shard_02: { item: "glass_shard", yield: 1, zone: "mid_beach", respawn_cycles: 2 },
  // CANON (CONTENT.md): fish come from the tide pools at LOW tide. Fishing as an
  // activity is an Act 2 candidate, deliberately not built now.
  fish_stub_01: { item: "fish_stub", yield: 2, zone: "sandbar", respawn_cycles: 1 },
  // "Bring me a smooth stone from the pools. Low tide." — the crab, CONTENT.md.
  smooth_stone_01: { item: "smooth_stone", yield: 1, zone: "sandbar", respawn_cycles: 1 },

  // THE EAST BEACH (lead, 2026-12-12; author: "add gathering spots to the east
  // beach"). Half the island had nothing on it. Commons where the tide leaves
  // them at MID, and at LOW a second pool and one piece of brass at the far
  // end — slow to come back (3 cycles), so the long walk is worth making
  // without the lens getting cheap. TUNING NOTE: yields and cycles are the
  // author's to change.
  driftwood_05: { item: "driftwood", yield: 1, zone: "mid_beach", respawn_cycles: 1 },
  kelp_03: { item: "kelp", yield: 1, zone: "mid_beach", respawn_cycles: 1 },
  fish_stub_02: { item: "fish_stub", yield: 1, zone: "sandbar", respawn_cycles: 1 },
  brass_scrap_02: { item: "brass_scrap", yield: 1, zone: "sandbar", respawn_cycles: 3 },

  // THE ARRIVAL (PLAN.md M9). What's left of the city life, washed in with you.
  // They sit in the yard, which is walkable in every phase but STORM, so the
  // first thing a new keeper can do does not depend on the tide being kind.
  //
  // Ordinary materials, deliberately: the crates are a first handhold, not a
  // separate economy. Between them they yield 3 driftwood against clear_hearth's
  // cost of 4 — enough that the beach is a short walk rather than a long one,
  // not so much that the first gathering loop is skipped. TUNING NOTE: those two
  // numbers are the whole feel of the opening minute and are the author's to
  // change; nothing else depends on them.
  arrival_crate_01: { item: "driftwood", yield: 2, zone: "yard", respawn_cycles: NEVER_RESPAWNS },
  arrival_crate_02: { item: "driftwood", yield: 1, zone: "yard", respawn_cycles: NEVER_RESPAWNS },
};

interface TideState {
  phase: string;
  t: number;
  cycle: number;
  storm: boolean;
  // How long a full cycle takes. Lives in the world rather than in a constant
  // because it is a FEEL value, and feel is tuned by playing (CLAUDE.md Testing
  // law). SECONDS_PER_CYCLE is the committed default; this is what is in force.
  cycle_seconds: number;
}

// THE WEATHER (DESIGN.md §2a). The sea and the sky are the game's other
// character, and like the tide they are the server's: two screens must never
// disagree about whether it is raining. The server owns WHICH weather and for
// how long; how it looks and sounds is the client's business entirely.
interface WeatherState {
  kind: string;     // one of WEATHER_KINDS
  since: number;    // tide.cycle * 2 + (0 | 1): the half-cycle it blew in on
}
const WEATHER_KINDS = ["clear", "mist", "rain", "gale"];
// Out of 100, rolled every half cycle (at low water and at high water). Calm is
// the usual state so that weather is an event. Feel values: tune by playtest.
const WEATHER_WEIGHTS: { [k: string]: number } = { clear: 46, mist: 20, rain: 24, gale: 10 };
// A new world's first evening is always fair, and the first gale waits a while.
const WEATHER_FAIR_HALVES = 2;
const WEATHER_GALE_AFTER_HALVES = 4;

// The PERSISTED world. Presence is deliberately not in here: it is a property of
// who is connected right now, and a stale `presence` read back from storage
// would make the tide advance with nobody watching.
interface WorldState {
  version: number;
  tide: TideState;
  weather: WeatherState;
  flags: { [k: string]: boolean };
  inventory: { [k: string]: number };
  milestones: { [k: string]: string };  // "todo" | "in_progress" | "done"
  // node id -> which tide cycle it was taken on. A node not in here is ready.
  // Persisted: a world you come back to should remember what you already picked
  // up, and the sea should have restocked it while you were away.
  nodes: { [id: string]: number };
  // bottle id -> "washed_up" | "read". Absent means the sea has not brought it.
  bottles: { [id: string]: string };
  // npc id -> how many stages of theirs you have had.
  npcs: { [id: string]: number };
  // carryable id -> where it rests. Absent means it has never been moved.
  carry: { [id: string]: CarryRest };
  // boat id -> where she was last left. Absent (in old worlds, the whole
  // table) means she has never been moved.
  boats?: { [id: string]: BoatRest };
  // Storm nights: the cycle the last one came on (or the lamp was lit), and
  // how many have been held. Absent until the lamp has been lit.
  storm?: { last: number; held: number };
  // The keeper's log, oldest first. A keepsake, so it is never pruned.
  log: LogEntry[];
  updated_at: number;
}

interface LogEntry {
  day: number;
  written_by: string;
  cycle: number;
  // Event ids, not prose. The templates that turn these into sentences are the
  // author's to write; inventing them here would put words in her book.
  lines: string[];
}

interface MatchState {
  world: WorldState;
  worldId: string;
  // Dev: the weather was pinned by debug_set_weather; skip the natural roll.
  weatherHeld: boolean;
  // The storm night in progress, if there is one. Runtime only: a world that
  // went to sleep mid-storm wakes to find it has passed.
  storm: Storm | null;
  // slot -> is somebody driving it right now (runtime only, never persisted)
  presence: { [slot: string]: boolean };
  // CONNECTION (sessionId) -> slots it has claimed. 1 online, 2 for couch.
  // Keyed by session, not user: two instances on one PC may share a user id.
  claims: { [sessionId: string]: Slot[] };
  // slots requested in matchJoinAttempt — metadata is only available there,
  // so it is parked here until matchJoin can consume it.
  pending: { [sessionId: string]: Slot[] };
  // tandem gate bookkeeping: gate_id -> slot -> timestamp of intent
  tandem: { [gateId: string]: { [slot: string]: number } };
  // carryable id -> who has an end of it right now. Runtime only: a world that
  // went to sleep mid-carry wakes with the thing on the ground.
  holding: { [id: string]: Slot[] };
  // boat id -> who is in which seat. Runtime only: a world that went to sleep
  // with a crew aboard wakes with the boat where the rower's pose last put her.
  crews: { [id: string]: BoatCrew };
  // latest presentation pose per slot. Runtime only — poses are never
  // persisted and never enter the world state.
  poses: { [slot: string]: Pose };
  // slot -> wall-clock ms at which the slow walk ends. Runtime only: being wet
  // is a thing that is happening, not a thing the world remembers.
  caught: { [slot: string]: number };
  // What has happened since this world last woke up. The log is assembled from
  // this, then it is cleared: an evening's entry is about that evening.
  sessionEvents: string[];
  sessionLogged: boolean;
  dirty: boolean;
  ticksSinceSave: number;
  idleTicks: number;
}

interface Pose {
  x: number;
  y: number;
  f: number;   // facing, 0-7
  t: number;   // SENDER's clock in ms, relayed untouched
  r: string;   // which room they are standing in
}

// Server-side recipe table. Mirror of the .tres content under
// godot/content/recipes/ — the SERVER copy is authoritative and the client's is
// only there to draw the wheel and grey out what it already knows will be
// refused. Values are PLAN.md's, verbatim.
//
// `chowder` costs 1 fish + 2 kelp (CONTENT.md) and stays gated on
// `crab_taught_chowder`: the crab hands it over, and the handing over is the
// point of the scene.
interface RecipeDef {
  inputs: { [k: string]: number };
  out: string;
  n: number;
  station: string;      // "" = anywhere
  unlock_flag: string;  // "" = known from the start
}
const RECIPES: { [id: string]: RecipeDef } = {
  patch_kit: {
    inputs: { driftwood: 3, kelp: 1 }, out: "patch_kit", n: 1,
    station: "workbench", unlock_flag: "crab_taught_patch_kit",
  },
  lamp_oil: {
    inputs: { kelp: 2, fish_stub: 1 }, out: "lamp_oil", n: 1,
    station: "workbench", unlock_flag: "",
  },
  chowder: {
    inputs: { fish_stub: 1, kelp: 2 }, out: "chowder", n: 1,
    station: "stove", unlock_flag: "crab_taught_chowder",
  },
  // Adopted from the radial mock (CONTENT.md): the one name on it that was
  // real. Ungated on purpose — it is the small comforting thing you can always
  // make, and the letters lean on it.
  kelp_tea: {
    inputs: { kelp: 2 }, out: "kelp_tea", n: 1,
    station: "stove", unlock_flag: "",
  },
};
// The restoration chain. Costs and order are PLAN.md's, verbatim; this table
// mirrors the .tres under godot/content/milestones/ and is the copy that counts.
//
// Order is enforced by `requires` rather than by position: a step is fundable
// only once the step before it has set its flag, so no amount of resources buys
// you the lens before the glass.
interface MilestoneDef {
  cost: { [k: string]: number };
  requires: string;   // "" = the first step
  grants: string;     // flag set when it is sealed
}
const MILESTONES: { [id: string]: MilestoneDef } = {
  clear_hearth: { cost: { driftwood: 4 }, requires: "", grants: "hearth_lit" },
  fix_stairs: {
    cost: { driftwood: 6, patch_kit: 1 }, requires: "hearth_lit", grants: "stairs_fixed",
  },
  repair_glass: {
    cost: { glass_shard: 3, patch_kit: 1 }, requires: "stairs_fixed", grants: "glass_repaired",
  },
  restore_lens: {
    cost: { brass_scrap: 3, glass_shard: 2 }, requires: "glass_repaired", grants: "lens_restored",
  },
  // Funding the relight is not lighting it. This grants `lamp_ready`; `lamp_lit`
  // belongs to the tandem gate in M7, because the climax is the two of you
  // reaching for it together and a purchase cannot stand in for that.
  relight_lamp: {
    cost: { lamp_oil: 2 }, requires: "lens_restored", grants: "lamp_ready",
  },
  // ---- Act 2: the boat on Elio's slip (PLAN M18; CONTENT.md, lead-authored).
  // A second chain, opened by the lit lamp. Every cost is something Act 1
  // already taught the keepers to find or make: no new items.
  boat_keel: { cost: { driftwood: 8 }, requires: "lamp_lit", grants: "boat_keel_laid" },
  boat_planking: { cost: { driftwood: 6, brass_scrap: 2 }, requires: "boat_keel_laid", grants: "boat_planked" },
  boat_pitch: { cost: { lamp_oil: 2, kelp: 2 }, requires: "boat_planked", grants: "boat_pitched" },
  boat_oars: { cost: { driftwood: 4, patch_kit: 1 }, requires: "boat_pitched", grants: "boat_oared" },
  boat_bracket: { cost: { brass_scrap: 1, glass_shard: 1 }, requires: "boat_oared", grants: "boat_ready" },
};

const matchInit: nkruntime.MatchInitFunction = (ctx, logger, nk, params) => {
  const worldId = String(params["world_id"] || "default").toUpperCase();
  const world = loadWorld(nk, worldId);
  const state: MatchState = {
    world: world,
    worldId: worldId,
    presence: { keeper_a: false, keeper_b: false },
    claims: {},
    pending: {},
    tandem: {},
    storm: null,
    holding: {},
    crews: {},
    poses: {},
    caught: {},
    sessionEvents: [],
    sessionLogged: false,
    dirty: false,
    weatherHeld: false,
    ticksSinceSave: 0,
    idleTicks: 0,
  };
  logger.info("lighthouse match init for world %s", worldId);
  // The label must be JSON so main.ts can find this world again with the
  // query `+label.world:CODE`.
  return {
    state: state,
    tickRate: TICK_RATE,
    label: JSON.stringify({ world: worldId }),
  };
};

const matchJoinAttempt: nkruntime.MatchJoinAttemptFunction = (
  ctx, logger, nk, dispatcher, tick, state, presence, metadata,
) => {
  const s = state as MatchState;
  // metadata.slots: "keeper_a" | "keeper_b" | "both". Reject if requested
  // slot(s) are already claimed by a DIFFERENT connection.
  const wanted = parseSlots(metadata ? (metadata as any).slots : null);
  if (!wanted.length) {
    return { state: s, accept: false, rejectMessage: "No keeper slot requested." };
  }
  for (let i = 0; i < wanted.length; i++) {
    const owner = slotOwner(s, wanted[i]);
    if (owner && owner !== presence.sessionId) {
      return { state: s, accept: false, rejectMessage: wanted[i] + " is already taken." };
    }
  }
  s.pending[presence.sessionId] = wanted;
  return { state: s, accept: true };
};

function parseSlots(v: any): Slot[] {
  if (v === "both") return ["keeper_a", "keeper_b"];
  if (v === "keeper_a" || v === "keeper_b") return [v];
  return [];
}

function carryRest(w: WorldState, id: string): CarryRest {
  const def = CARRYABLES[id];
  return w.carry[id] || { x: def.home[0], z: def.home[1], placed: false };
}

function boatRest(w: WorldState, id: string): BoatRest {
  const def = BOATS[id];
  return (w.boats && w.boats[id]) || { x: def.home[0], z: def.home[1] };
}

/// What a client needs to draw one boat: where she lies and who is aboard.
function boatState(s: MatchState, id: string): { [k: string]: any } {
  const crew = s.crews[id] || {};
  const at = boatAt(boatRest(s.world, id), crew.oars ? s.poses[crew.oars] : undefined, BOATS[id]);
  return { x: at.x, z: at.z, r: at.r || BOATS[id].room, oars: crew.oars || "", bow: crew.bow || "" };
}

function boatStates(s: MatchState): { [id: string]: any } {
  const out: { [id: string]: any } = {};
  for (const id in BOATS) out[id] = boatState(s, id);
  return out;
}

function broadcastBoat(dispatcher: nkruntime.MatchDispatcher, s: MatchState, id: string): void {
  const out: { [id: string]: any } = {};
  out[id] = boatState(s, id);
  broadcast(dispatcher, { boats: out });
}

/// A slot leaves its seat. If it was at the oars, the boat stays where its
/// pose last had her — written down BEFORE the seat is cleared.
function boatVacate(
  s: MatchState, id: string, slot: Slot, dispatcher: nkruntime.MatchDispatcher, logger: nkruntime.Logger, why: string,
): void {
  const crew = s.crews[id];
  if (!crew) return;
  const seat = boatSeatOf(crew, slot);
  if (seat === "") return;
  if (seat === "oars") {
    const at = boatAt(boatRest(s.world, id), s.poses[slot], BOATS[id]);
    if (!s.world.boats) s.world.boats = {};
    s.world.boats[id] = { x: at.x, z: at.z, r: at.r };
    s.dirty = true;
    delete crew.oars;
  } else {
    delete crew.bow;
  }
  // Never lost (DESIGN §5): a boat left empty somewhere she cannot be walked
  // to comes home on the tide, and is at her berth when they next look.
  const left = boatRest(s.world, id);
  if (!crew.oars && !crew.bow && boatRoomOf(BOATS[id], left) !== BOATS[id].room && !boatCanLand(BOATS[id], left)) {
    delete s.world.boats![id];
    s.dirty = true;
    logger.info("boat %s: left empty at sea, came home on the tide in %s", id, s.worldId);
  }
  logger.info("boat %s: %s left the %s (%s) in %s", id, slot, seat, why, s.worldId);
  broadcastBoat(dispatcher, s, id);
}

/// What a client needs to draw one carryable: where it rests and who holds it.
function carryState(s: MatchState, id: string): { [k: string]: any } {
  const rest = carryRest(s.world, id);
  return {
    x: rest.x, z: rest.z, placed: rest.placed, held: (s.holding[id] || []).slice(),
    solo: CARRYABLES[id].solo === true,
  };
}

function carryStates(s: MatchState): { [id: string]: any } {
  const out: { [id: string]: any } = {};
  for (const id in CARRYABLES) out[id] = carryState(s, id);
  return out;
}

function broadcastCarry(dispatcher: nkruntime.MatchDispatcher, s: MatchState, id: string): void {
  const out: { [id: string]: any } = {};
  out[id] = carryState(s, id);
  broadcast(dispatcher, { carry: out });
}

/// Everybody lets go. If two were carrying it, it comes down between them —
/// and if that is on its socket, that is the job done.
function carryRelease(
  s: MatchState, id: string, dispatcher: nkruntime.MatchDispatcher, logger: nkruntime.Logger, why: string,
): void {
  const def = CARRYABLES[id];
  const holders = s.holding[id] || [];
  const alone = def.solo === true && holders.length === 1;
  if (holders.length === 2 || alone) {
    const a = s.poses[holders[0]];
    const b = alone ? a : s.poses[holders[1]];
    if (a && b) {
      const rest = alone ? carrySetDownOne(def, a) : carrySetDown(def, a, b);
      s.world.carry[id] = rest;
      s.dirty = true;
      logger.info("carry %s set down at %s,%s (%s) in %s", id, rest.x.toFixed(2), rest.z.toFixed(2), why, s.worldId);
      if (carryFlooded(def, rest, s.world.tide.phase, s.world.weather.kind)) {
        // Set down in the water: the sea has it before it settles.
        delete s.world.carry[id];
        logger.info("carry %s taken back by the tide in %s", id, s.worldId);
      }
      if (rest.placed && !s.world.flags[def.grants_flag]) {
        s.world.flags[def.grants_flag] = true;
        note(s, "carry:" + id);
        const fdiff: { [k: string]: boolean } = {};
        fdiff[def.grants_flag] = true;
        const pdiff: { [k: string]: any } = { flags: fdiff };
        if (def.grants_items) {
          for (const item in def.grants_items) grant(s, item, def.grants_items[item]);
          pdiff.inventory = changedInv(s.world, def.grants_items);
        }
        broadcast(dispatcher, pdiff);
        logger.info("carry %s placed (%s) in %s", id, def.grants_flag, s.worldId);
      }
    }
  }
  delete s.holding[id];
  broadcastCarry(dispatcher, s, id);
}

/// The tide turned. Anything left lying where the water now is goes back to
/// where it lay before anyone moved it. It costs the attempt, never the thing.
function carryTide(s: MatchState, dispatcher: nkruntime.MatchDispatcher, logger?: nkruntime.Logger): void {
  for (const id in CARRYABLES) {
    const def = CARRYABLES[id];
    if (!s.world.carry[id]) continue;                       // never moved: already home
    if ((s.holding[id] || []).length === 2) continue;       // in hands: the keepers are the ones at risk
    if (!carryFlooded(def, s.world.carry[id], s.world.tide.phase, s.world.weather.kind)) continue;
    delete s.world.carry[id];
    delete s.holding[id];
    s.dirty = true;
    broadcastCarry(dispatcher, s, id);
    if (logger) logger.info("carry %s taken back by the tide in %s", id, s.worldId);
  }
}

/// Called whenever a holder moves or leaves: is this carry still a carry?
function carryCheck(
  s: MatchState, slot: Slot, dispatcher: nkruntime.MatchDispatcher, logger: nkruntime.Logger,
): void {
  for (const id in s.holding) {
    const holders = s.holding[id];
    if (holders.indexOf(slot) < 0) continue;
    const def = CARRYABLES[id];
    if (holders.length === 2) {
      if (!carryTogether(def, s.poses[holders[0]], s.poses[holders[1]])) {
        carryRelease(s, id, dispatcher, logger, "pulled apart");
      }
    } else if (def.solo) {
      // Alone on the rollers: it goes where they go, so they cannot walk off it.
    } else if (!carryCanReach(def, s.poses[slot], carryRest(s.world, id))) {
      // One keeper with an end of it, walking off: they have let go.
      delete s.holding[id];
      broadcastCarry(dispatcher, s, id);
    }
  }
}

function slotOwner(s: MatchState, slot: Slot): string | null {
  for (const sid in s.claims) {
    if (s.claims[sid].indexOf(slot) >= 0) return sid;
  }
  return null;
}

const matchJoin: nkruntime.MatchJoinFunction = (ctx, logger, nk, dispatcher, tick, state, presences) => {
  const s = state as MatchState;
  for (let i = 0; i < presences.length; i++) {
    const p = presences[i];
    const wanted = s.pending[p.sessionId] || [];
    delete s.pending[p.sessionId];

    // Re-check availability: another connection may have claimed a slot between
    // this connection's join attempt and its join.
    const granted: Slot[] = [];
    for (let j = 0; j < wanted.length; j++) {
      const owner = slotOwner(s, wanted[j]);
      if (!owner || owner === p.sessionId) granted.push(wanted[j]);
    }
    s.claims[p.sessionId] = granted;
    for (let j = 0; j < granted.length; j++) s.presence[granted[j]] = true;
    logger.info("session %s claimed [%s] in world %s", p.sessionId, granted.join(","), s.worldId);

    // Snapshot + this connection's own slot grant, sent only to the joiner.
    dispatcher.broadcastMessage(
      OP.STATE_DIFF,
      JSON.stringify({
        tide: s.world.tide,
        weather: s.world.weather,
        flags: s.world.flags,
        inventory: s.world.inventory,
        milestones: s.world.milestones,
        nodes: nodeStates(s),
        bottles: s.world.bottles,
        npcs: s.world.npcs,
        carry: carryStates(s),
        boats: boatStates(s),
        log: s.world.log,
        presence: s.presence,
        caught: remainingCaught(s),
        storm: stormState(s),
        you: { slots: granted, world: s.worldId },
      }),
      [p],
    );
  }
  broadcast(dispatcher, { presence: s.presence });
  return { state: s };
};

const matchLeave: nkruntime.MatchLeaveFunction = (ctx, logger, nk, dispatcher, tick, state, presences) => {
  const s = state as MatchState;
  for (let i = 0; i < presences.length; i++) {
    const p = presences[i];
    const held = s.claims[p.sessionId] || [];
    for (let j = 0; j < held.length; j++) {
      s.presence[held[j]] = false;
      // Anything they had an end of comes down where it is, before their pose
      // (which says where that is) is forgotten.
      for (const cid in s.holding) {
        if (s.holding[cid].indexOf(held[j]) >= 0) carryRelease(s, cid, dispatcher, logger, held[j] + " left");
      }
      for (const bid in s.crews) boatVacate(s, bid, held[j], dispatcher, logger, "left the session");
      // Drop the pose too, or the departed keeper leaves a ghost standing there.
      delete s.poses[held[j]];
      delete s.caught[held[j]];
    }
    delete s.claims[p.sessionId];
    delete s.pending[p.sessionId];
  }
  broadcast(dispatcher, { presence: s.presence });
  saveWorld(nk, s.worldId, s.world);
  s.dirty = false;
  return { state: s };
};

const matchLoop: nkruntime.MatchLoopFunction = (ctx, logger, nk, dispatcher, tick, state, messages) => {
  const s = state as MatchState;

  // 0) an empty world eventually closes. Returning null terminates the match;
  // the next join_world rebuilds it from storage, unchanged.
  if (anyonePresent(s)) {
    s.idleTicks = 0;
  } else {
    s.idleTicks += 1;
    // Both keepers gone a minute: the evening is over, so it gets written down
    // while the match is still alive to broadcast and persist it.
    if (s.idleTicks === SESSION_END_TICKS) {
      writeLogEntry(s, dispatcher, "keeper_a");
    }
    if (s.idleTicks >= IDLE_TERMINATE_TICKS) {
      saveWorld(nk, s.worldId, s.world);
      logger.info("world %s idle, closing", s.worldId);
      return null;
    }
  }

  // 1) advance the tide ONLY when at least one keeper is present (design choice).
  if (anyonePresent(s)) advanceTide(s, dispatcher, logger);

  // 1b) release anyone who has finished wading home.
  expireCaught(s, dispatcher);

  // 1c) the storm night, if there is one.
  stormTick(s, dispatcher, logger);

  // 2) process incoming commands authoritatively.
  for (let i = 0; i < messages.length; i++) {
    const msg = messages[i];
    let data: any = {};
    if (msg.data) {
      try {
        data = JSON.parse(nk.binaryToString(msg.data));
      } catch (e) {
        logger.warn("undecodable command payload on op %d", msg.opCode);
        continue;
      }
    }
    handleCommand(s, msg.opCode, data, msg.sender, dispatcher, logger);
  }

  // 3) periodic persistence.
  if (s.dirty) {
    s.ticksSinceSave += 1;
    if (s.ticksSinceSave >= TICK_RATE * 10) {
      saveWorld(nk, s.worldId, s.world);
      s.dirty = false;
      s.ticksSinceSave = 0;
    }
  }
  return { state: s };
};

const matchTerminate: nkruntime.MatchTerminateFunction = (ctx, logger, nk, dispatcher, tick, state) => {
  const s = state as MatchState;
  saveWorld(nk, s.worldId, s.world);
  return { state: s };
};

/// Match signals are the only way into a running match from an RPC. The single
/// signal understood is the dev tide jump — see rpcDebugSetTide in main.ts,
/// which is registered only when the runtime is explicitly in dev mode.
const matchSignal: nkruntime.MatchSignalFunction = (ctx, logger, nk, d, tick, state, data) => {
  const s = state as MatchState;
  let req: any = {};
  try {
    req = JSON.parse(data || "{}");
  } catch (e) {
    return { state: s, data: JSON.stringify({ ok: false, error: "bad signal payload" }) };
  }
  // Dev only, like set_tide: the cycle length is a feel value and this is how a
  // playtest turns it without an editor.
  // Dev only. Verifiers that exercise a MECHANIC should not have to play the
  // story that unlocks it: M4 tests the crafting wheel, and the wheel does not
  // care which recipe taught it. Sets one story flag, nothing else.
  if (req.op === "set_flag") {
    const flag = String(req.flag || "");
    if (!/^[a-z0-9_]{3,40}$/.test(flag)) {
      return { state: s, data: JSON.stringify({ ok: false, error: "bad flag name" }) };
    }
    s.world.flags[flag] = req.value !== false;
    s.dirty = true;
    broadcast(d, { flags: s.world.flags });
    logger.warn("DEV: flag %s of %s set to %s", flag, s.worldId, String(s.world.flags[flag]));
    return { state: s, data: JSON.stringify({ ok: true, flag: flag }) };
  }
  if (req.op === "grant") {
    const item = String(req.item || "");
    const n = Math.floor(Number(req.n) || 0);
    if (!/^[a-z0-9_]{3,40}$/.test(item) || n < 1 || n > 99) {
      return { state: s, data: JSON.stringify({ ok: false, error: "bad item or count" }) };
    }
    grant(s, item, n);
    s.dirty = true;
    const what: { [k: string]: number } = {};
    what[item] = n;
    broadcast(d, { inventory: changedInv(s.world, what) });
    logger.warn("DEV: granted %d %s in %s", n, item, s.worldId);
    return { state: s, data: JSON.stringify({ ok: true, item: item, n: n }) };
  }
  if (req.op === "set_cycle_seconds") {
    const secs = Number(req.seconds);
    if (!isFinite(secs) || secs < 10 || secs > 7200) {
      return { state: s, data: JSON.stringify({ ok: false, error: "seconds out of range" }) };
    }
    s.world.tide.cycle_seconds = secs;
    s.dirty = true;
    broadcast(d, { tide: tideDiff(s.world.tide) });
    logger.warn("DEV: cycle length of %s set to %ds", s.worldId, secs);
    return { state: s, data: JSON.stringify({ ok: true, cycle_seconds: secs }) };
  }
  if (req.op === "set_weather") {
    const kind = String(req.kind || "");
    if (WEATHER_KINDS.indexOf(kind) < 0) {
      return { state: s, data: JSON.stringify({ ok: false, error: "unknown weather" }) };
    }
    // `hold` pins it: the natural roll is skipped until a later set_weather.
    const was = s.world.weather.kind;
    s.world.weather = { kind: kind, since: weatherHalf(s.world.tide) };
    s.weatherHeld = req.hold !== false;
    s.dirty = true;
    broadcast(d, { weather: s.world.weather });
    weatherTurned(s, was, kind, d, logger);
    logger.warn("DEV: weather of %s set to %s", s.worldId, kind);
    return { state: s, data: JSON.stringify({ ok: true, kind: kind }) };
  }
  if (req.op !== "set_tide") {
    return { state: s, data: JSON.stringify({ ok: false, error: "unknown signal" }) };
  }

  const t = Number(req.t);
  if (!isFinite(t) || t < 0 || t >= 1) {
    return { state: s, data: JSON.stringify({ ok: false, error: "t must be 0..1" }) };
  }
  s.world.tide.t = t;
  s.world.tide.phase = PHASES[Math.floor(t * PHASES.length) % PHASES.length];
  if (req.cycle !== undefined && isFinite(Number(req.cycle))) {
    s.world.tide.cycle = Math.floor(Number(req.cycle));
    // Jumping the cycle has to run the rolls, or the shore stays bare and no
    // letter ever arrives until the next natural rollover eight minutes later.
    rollSpawns(s, d);
    rollBottles(s, d, logger);
  }
  s.dirty = true;
  broadcast(d, { tide: tideDiff(s.world.tide) });
  carryTide(s, d, logger);
  logger.warn("DEV: tide of world %s jumped to t=%f (%s)", s.worldId, t, s.world.tide.phase);
  return { state: s, data: JSON.stringify({ ok: true, phase: s.world.tide.phase, t: t }) };
};

// --- command handling (the validation layer) ---

function handleCommand(
  s: MatchState, op: number, data: any, sender: nkruntime.Presence,
  dispatcher: nkruntime.MatchDispatcher, logger: nkruntime.Logger,
) {
  const w = s.world;
  const sessionId = sender.sessionId;
  switch (op) {
    // A second player joins a connection that is already in the match — couch
    // drop-in. Claiming a slot is a real state change (it flips presence, and
    // presence gates the tide and every tandem gate), so it is a command that
    // the match validates, not something a client may assume about itself.
    case OP.CLAIM: {
      const slot = data.slot;
      if (SLOTS.indexOf(slot) < 0) {
        logger.warn("claim of unknown slot %s refused", String(slot));
        break;
      }
      const owner = slotOwner(s, slot);
      if (owner && owner !== sessionId) {
        // Someone else is that keeper. Nothing to say to the asker beyond the
        // presence they already have: the slot is simply not on offer.
        logger.info("claim of %s refused, held by %s", slot, owner);
        break;
      }
      const held = s.claims[sessionId] || [];
      if (held.indexOf(slot) >= 0) break;   // already ours; a no-op, not an error
      held.push(slot);
      s.claims[sessionId] = held;
      s.presence[slot] = true;
      logger.info("session %s claimed %s mid-session in world %s", sessionId, slot, s.worldId);
      // The grant goes only to the claimer (it is per-connection), the presence
      // to everyone — same split as matchJoin.
      dispatcher.broadcastMessage(
        OP.STATE_DIFF,
        JSON.stringify({ presence: s.presence, you: { slots: held, world: s.worldId } }),
        [sender],
      );
      broadcast(dispatcher, { presence: s.presence });
      break;
    }
    case OP.GATHER: {
      const nodeId = String(data.node_id || "");
      const def = NODES[nodeId];
      if (!def) return;                       // no such node; silent reject = cozy
      if (!nodeIsReady(w, nodeId, def)) return;

      // Taken in the SAME tick it is granted. That single ordering is the whole
      // of the idempotency: a second GATHER for this node — whether from a
      // mashed button, a duplicated packet, or the other keeper reaching for it
      // at the same moment — finds it already taken and grants nothing.
      w.nodes[nodeId] = w.tide.cycle;
      grant(s, def.item, def.yield);
      s.dirty = true;

      const inv: { [k: string]: number } = {};
      inv[def.item] = w.inventory[def.item] || 0;
      const nodeDiff: { [k: string]: boolean } = {};
      nodeDiff[nodeId] = false;
      broadcast(dispatcher, { inventory: inv, nodes: nodeDiff });
      break;
    }
    case OP.CRAFT: {
      const r = RECIPES[String(data.recipe_id || "")];
      if (!r) return;                                       // silent reject = cozy
      // You must be at the right bench. The client only offers what the station
      // makes, but the client is not what decides.
      if (r.station !== "" && r.station !== String(data.station || "")) return;
      if (r.unlock_flag !== "" && !w.flags[r.unlock_flag]) return;
      if (!afford(w, r.inputs)) return;

      // Inputs and output move together, in one pass, announced in ONE diff.
      // A client can never observe a frame where the driftwood is gone and the
      // patch kit has not arrived.
      for (const k in r.inputs) grant(s, k, -r.inputs[k]);
      grant(s, r.out, r.n);
      const touchedCraft: { [k: string]: number } = {};
      for (const k in r.inputs) touchedCraft[k] = 0;
      touchedCraft[r.out] = 0;
      s.dirty = true;
      broadcast(dispatcher, { inventory: changedInv(w, touchedCraft) });
      logger.info("crafted %s at the %s in %s", data.recipe_id, r.station || "hands", s.worldId);
      break;
    }
    case OP.ADVANCE_STEP: {
      const id = String(data.milestone_id || "");
      const step = MILESTONES[id];
      if (!step) return;                                  // silent reject = cozy
      if (w.milestones[id] === "done") return;            // already sealed
      // The chain, enforced here and nowhere else that matters. A client with a
      // full basket and a doctored request still cannot skip a step.
      if (step.requires !== "" && !w.flags[step.requires]) return;
      if (!afford(w, step.cost)) return;

      for (const k in step.cost) grant(s, k, -step.cost[k]);
      w.milestones[id] = "done";
      w.flags[step.grants] = true;
      s.dirty = true;
      // Cost, status and flag in ONE diff: the tower lights up at the same
      // moment the driftwood leaves the basket, on both screens.
      const done: { [k: string]: string } = {};
      done[id] = "done";
      const flagged: { [k: string]: boolean } = {};
      flagged[step.grants] = true;
      broadcast(dispatcher, {
        inventory: changedInv(w, step.cost), milestones: done, flags: flagged,
      });
      note(s, "milestone:" + id);
      logger.info("sealed milestone %s (%s) in %s", id, step.grants, s.worldId);
      break;
    }
    case OP.READ_BOTTLE: {
      const id = String(data.bottle_id || "");
      const bottle = BOTTLES[id];
      if (!bottle) return;
      // Only a bottle the sea actually brought, and only once. Whoever opens it
      // opens it for the world — the other keeper reads the same letter, not a
      // second copy of it.
      if (w.bottles[id] !== "washed_up") return;
      w.bottles[id] = "read";
      w.flags[bottle.sets_flag] = true;
      s.dirty = true;
      note(s, "bottle:" + id);
      const fdiff: { [k: string]: boolean } = {};
      fdiff[bottle.sets_flag] = true;
      const bdiff: { [k: string]: string } = {};
      bdiff[id] = "read";
      broadcast(dispatcher, { flags: fdiff, bottles: bdiff });
      logger.info("bottle %s was read in %s", id, s.worldId);
      break;
    }
    case OP.TALK: {
      const npcId = String(data.npc_id || "");
      const stages = NPCS[npcId];
      if (!stages) return;
      const reached = w.npcs[npcId] || 0;
      if (reached >= stages.length) return;          // nothing further to say yet
      const stage = stages[reached];
      // A stage that is waiting on something simply does not advance; the NPC
      // still talks, they just have nothing new.
      if (stage.requires_flag !== "" && !w.flags[stage.requires_flag]) return;
      // An errand stage wants the thing in hand. Not having it is not an error
      // — he simply asks again next time you come down.
      const wanted = stage.needs_item || "";
      if (wanted !== "" && (w.inventory[wanted] || 0) < 1) {
        logger.info("%s stage %d still waiting on %s in %s", npcId, reached, wanted, s.worldId);
        return;
      }
      w.npcs[npcId] = reached + 1;
      w.flags[stage.grants_flag] = true;
      s.dirty = true;
      note(s, "npc:" + npcId + ":" + (reached + 1));
      const tflags: { [k: string]: boolean } = {};
      tflags[stage.grants_flag] = true;
      const tnpc: { [k: string]: number } = {};
      tnpc[npcId] = reached + 1;
      const tdiff: { [k: string]: any } = { flags: tflags, npcs: tnpc };
      if (wanted !== "") {
        // Handing it over spends it. "Bring me a stone" is not rhetorical.
        const spent: { [k: string]: number } = {};
        spent[wanted] = 1;
        grant(s, wanted, -1);
        tdiff.inventory = changedInv(w, spent);
      }
      broadcast(dispatcher, tdiff);
      logger.info("%s reached stage %d (%s) in %s", npcId, reached + 1, stage.grants_flag, s.worldId);
      break;
    }
    case OP.TANDEM: {
      // CO-OP GATE: fires when BOTH slots submit the same gate within the
      // window — regardless of whether that's two connections (online) or one
      // connection driving both pads (couch). Couch payload carries `slot`;
      // online derives it from the connection's single claim.
      const gateId: string = String(data.gate_id || "");
      const gate = GATES[gateId];
      if (!gate) return;
      if (w.flags[gate.grants_flag]) return;                 // already done
      // Armed only when the world is ready for it. Reaching for a lamp with no
      // oil in it is not a moment, it is a mistake waiting to be explained.
      if (gate.requires_flag !== "" && !w.flags[gate.requires_flag]) return;
      const slot = resolveSlot(s, sessionId, data.slot);
      if (!slot) return;
      const now = Date.now();
      if (!s.tandem[gateId]) s.tandem[gateId] = {};
      const votes = s.tandem[gateId];
      votes[slot] = now;
      const live: Slot[] = [];
      const waiting: Slot[] = [];
      for (let i = 0; i < SLOTS.length; i++) {
        const sl = SLOTS[i];
        if (votes[sl] && now - votes[sl] <= TANDEM_WINDOW_MS) live.push(sl);
        else waiting.push(sl);
      }
      broadcast(dispatcher, { tandem: { gate_id: gateId, waiting: waiting } });
      if (live.length === 2) {
        w.flags[gate.grants_flag] = true;
        s.dirty = true;
        delete s.tandem[gateId];
        note(s, "gate:" + gateId);
        if (gate.grants_flag === "lamp_lit") {
          w.storm = { last: w.tide.cycle, held: w.storm ? w.storm.held : 0 };
        }
        const gdiff: { [k: string]: boolean } = {};
        gdiff[gate.grants_flag] = true;
        broadcast(dispatcher, { flags: gdiff });
        logger.info("tandem gate %s fired (%s) in %s", gateId, gate.grants_flag, s.worldId);
      }
      break;
    }
    case OP.STORM: {
      // One of the three things a keeper does on a storm night. The server
      // holds the flame, the oil and who has a can; it checks the keeper is
      // standing where the thing is (their pose — trusted for this, as it is
      // for the carry) and nothing else about them.
      const st = s.storm;
      if (!st) return;
      const slot = resolveSlot(s, sessionId, data.slot);
      if (!slot) return;
      const pose = s.poses[slot];
      if (!pose || pose.r !== STORM_ROOM) return;
      const act = String(data.act || "");
      const now = Date.now();
      const at = act === "can" ? STORM_STORE : STORM_PUMP;
      if (planeDist(pose.x, pose.y, at.x, at.z) > STORM_REACH) return;
      if (act === "can") {
        if (st.cans[slot]) return;
        st.cans[slot] = true;
      } else if (act === "pour") {
        if (!st.cans[slot]) return;
        st.cans[slot] = false;
        st.oil = Math.min(STORM_OIL_CAP_SECONDS, st.oil + STORM_CAN_SECONDS);
      } else if (act === "pump") {
        if (st.cans[slot]) return;           // hands full
        st.strokes[slot] = now;
      } else {
        return;
      }
      st.sent = 0;                           // say so on the next tick
      logger.debug("storm: %s %s (oil %s) in %s", slot, act, st.oil.toFixed(1), s.worldId);
      break;
    }
    case OP.CARRY_ASSIST: {
      // Take an end, or let go of it. Lifting needs BOTH slots (keeper-slot
      // law: two connections or one couch, same path).
      const objId: string = String(data.object_id || "");
      const def = CARRYABLES[objId];
      if (!def) return;
      const slot = resolveSlot(s, sessionId, data.slot);
      if (!slot) return;
      const holders = s.holding[objId] || [];
      const has = holders.indexOf(slot) >= 0;
      if (data.hold === true) {
        const rest = carryRest(w, objId);
        if (rest.placed || has) return;                         // done, or already holding
        if (def.requires_flag && !w.flags[def.requires_flag]) return;   // not built yet
        if (!carryCanReach(def, s.poses[slot], rest)) return;   // not standing at it
        holders.push(slot);
        s.holding[objId] = holders;
        broadcastCarry(dispatcher, s, objId);
        if (holders.length === 2) logger.info("carry %s lifted in %s", objId, s.worldId);
      } else {
        if (!has) return;
        if (holders.length === 2 || def.solo) {
          carryRelease(s, objId, dispatcher, logger, slot + " let go");
        } else {
          delete s.holding[objId];
          broadcastCarry(dispatcher, s, objId);
        }
      }
      break;
    }
    case OP.BOAT: {
      // Step aboard into a seat, or step ashore. Validated against the pose
      // (near her to board; she is near a landing to leave), never trusted
      // for anything else.
      const boatId: string = String(data.boat_id || "");
      const def = BOATS[boatId];
      if (!def) return;
      const slot = resolveSlot(s, sessionId, data.slot);
      if (!slot) return;
      const seat = String(data.seat || "");
      const crew = s.crews[boatId] || {};
      const mine = boatSeatOf(crew, slot);
      const at = boatAt(boatRest(w, boatId), crew.oars ? s.poses[crew.oars] : undefined, def);
      if (seat === "ashore") {
        if (mine === "") return;
        if (!boatCanLand(def, at)) return;                    // nowhere to step off to
        boatVacate(s, boatId, slot, dispatcher, logger, "stepped ashore");
      } else if (seat === "oars" || seat === "bow") {
        if (crew[seat]) return;                               // somebody is sitting there
        if (def.requires_flag && !w.flags[def.requires_flag]) return;   // still on the slip
        if (mine === "") {
          for (const other in s.crews) if (boatSeatOf(s.crews[other], slot) !== "") return;
          if (!boatCanBoard(def, s.poses[slot], at)) return;  // not standing at her
        } else if (!(mine === "bow" && seat === "oars")) {
          return;                                             // the only move aboard: bow to empty oars
        }
        if (mine === "bow") delete crew.bow;
        // At the oars, your pose IS the boat's place. Until your client says
        // otherwise, that is where she already lies — not where you stood.
        if (seat === "oars" && s.poses[slot]) { s.poses[slot].x = at.x; s.poses[slot].y = at.z; }
        crew[seat] = slot;
        s.crews[boatId] = crew;
        logger.info("boat %s: %s took the %s in %s", boatId, slot, seat, s.worldId);
        broadcastBoat(dispatcher, s, boatId);
      }
      break;
    }
    case OP.ENTER_ZONE: {
      // The rower takes the boat through a passage. Validated: you are at her
      // oars, she lies at a passage out of where she is, and the sea is open
      // to this crew (passageRefusal).
      const boatId: string = String(data.boat_id || "");
      const def = BOATS[boatId];
      if (!def || !def.passages) return;
      const slot = resolveSlot(s, sessionId, data.slot);
      if (!slot) return;
      const crew = s.crews[boatId] || {};
      if (crew.oars !== slot) return;                         // only the one rowing takes her through
      const at = boatAt(boatRest(w, boatId), s.poses[slot], def);
      const from = boatRoomOf(def, at);
      const pass = def.passages[from];
      if (!pass || pass.to !== String(data.zone || "")) return;
      if (planeDist(at.x, at.z, pass.at[0], pass.at[1]) > pass.radius) return;
      const why = passageRefusal(crew, w.tide.phase, w.weather.kind);
      if (why !== "") {
        logger.info("boat %s: passage %s -> %s refused (%s) in %s", boatId, from, pass.to, why, s.worldId);
        return;
      }
      if (!w.boats) w.boats = {};
      w.boats[boatId] = { x: pass.arrive[0], z: pass.arrive[1], r: pass.to };
      const aboard: Slot[] = [];
      if (crew.oars) aboard.push(crew.oars);
      if (crew.bow) aboard.push(crew.bow);
      for (let i = 0; i < aboard.length; i++) {
        const p = s.poses[aboard[i]];
        if (p) { p.x = pass.arrive[0]; p.y = pass.arrive[1]; p.r = pass.to; }
      }
      s.dirty = true;
      logger.info("boat %s: %s took her %s -> %s (crew %d) in %s", boatId, slot, from, pass.to, aboard.length, s.worldId);
      broadcastBoat(dispatcher, s, boatId);
      break;
    }
    case OP.POSE: {
      // Presentation only: validated for OWNERSHIP (you may not puppet the other
      // keeper) but never against the world. There is nothing here to cheat at —
      // position buys you nothing a command would grant.
      const slot = resolveSlot(s, sessionId, data.slot);
      if (!slot) return;
      const x = Number(data.x);
      const y = Number(data.y);
      if (!isFinite(x) || !isFinite(y)) return;
      // `t` is the sender's clock, relayed untouched — the server has no opinion
      // about it and must not restamp it, or the receiver ends up interpolating
      // against this machine's jitter instead of the sender's motion.
      const pose: Pose = {
        x: x, y: y, f: Math.floor(Number(data.f) || 0) & 7, t: Number(data.t) || 0,
        r: String(data.r || ""),
      };
      s.poses[slot] = pose;
      // Relayed one for one rather than coalesced per tick. Two 10Hz clocks
      // (the sender's timer and this loop) beat against each other, so
      // coalescing quietly drops roughly every seventh sample — which the
      // receiver then has to cover by moving at double speed.
      const out: { [slot: string]: Pose } = {};
      out[slot] = pose;
      dispatcher.broadcastMessage(OP.POSE_ECHO, JSON.stringify({ poses: out }));
      carryCheck(s, slot, dispatcher, logger);
      break;
    }
    case OP.CAUGHT: {
      // The client reports being in a zone the water has taken; the server
      // decides whether that is true. Positions are presentation and never
      // authoritative (PLAN.md M1), so the world cannot check WHERE a keeper is
      // — but it owns the tide, so it can check whether that zone is under water
      // at all, which is the part that matters. The consequence is entirely the
      // server's: both clients learn about it the same way, at the same time.
      const slot = resolveSlot(s, sessionId, data.slot);
      if (!slot) return;
      const phases = ZONE_PHASES[String(data.zone || "")];
      if (!phases) return;
      if (phases.indexOf(w.tide.phase) >= 0) return;  // dry land; nothing caught anyone
      const now = Date.now();
      if (s.caught[slot] && s.caught[slot] > now) return;  // already wading home
      s.caught[slot] = now + SLOW_WALK_MS;
      // Caught with an end of something in your hands: it comes down where you
      // stood, and if that is under water the sea takes it back.
      for (const cid in s.holding) {
        if (s.holding[cid].indexOf(slot) >= 0) carryRelease(s, cid, dispatcher, logger, slot + " caught by the tide");
      }
      // And the can of oil goes with the wave.
      if (s.storm && s.storm.cans[slot]) {
        s.storm.cans[slot] = false;
        s.storm.sent = 0;
      }
      const cdiff: { [k: string]: number } = {};
      cdiff[slot] = SLOW_WALK_MS;
      broadcast(dispatcher, { caught: cdiff });
      logger.info("%s was caught by the water on the %s", slot, data.zone);
      break;
    }
    case OP.LOG_SESSION: {
      // Turning in at the bed. The same assembly the empty-world timer runs, so
      // an evening produces one entry either way.
      writeLogEntry(s, dispatcher, resolveSlot(s, sessionId, data.slot) || "keeper_a", logger);
      break;
    }
  }
}

/// Milliseconds of slow walk each caught keeper has left, for the join snapshot.
/// A keeper arriving mid-wade should see the same thing everyone else does.
function remainingCaught(s: MatchState): { [k: string]: number } {
  const now = Date.now();
  const out: { [k: string]: number } = {};
  for (const slot in s.caught) {
    const left = s.caught[slot] - now;
    if (left > 0) out[slot] = left;
  }
  return out;
}

/// The server, not a client timer, decides when someone has dried off — so both
/// clients stop the slow walk on the same authoritative message.
function expireCaught(s: MatchState, dispatcher: nkruntime.MatchDispatcher) {
  const now = Date.now();
  const released: { [k: string]: number } = {};
  let any = false;
  for (const slot in s.caught) {
    if (s.caught[slot] <= now) {
      delete s.caught[slot];
      released[slot] = 0;
      any = true;
    }
  }
  if (any) broadcast(dispatcher, { caught: released });
}


// --- tide ---

function anyonePresent(s: MatchState): boolean {
  for (let i = 0; i < SLOTS.length; i++) {
    if (s.presence[SLOTS[i]]) return true;
  }
  return false;
}

function advanceTide(s: MatchState, dispatcher: nkruntime.MatchDispatcher, logger?: nkruntime.Logger) {
  const t = s.world.tide;
  const step = 1 / (Math.max(1, t.cycle_seconds) * TICK_RATE);
  const before = t.t;
  t.t += step;
  let rolledBottles = false;
  if (t.t >= 1) {
    t.t -= 1;
    t.cycle += 1;
    // The sea restocks the shore on cycle boundaries, never mid-cycle: the tide
    // is the only clock the world has, and content arrives on it (DESIGN §2).
    rollSpawns(s, dispatcher);
    rollBottles(s, dispatcher);
    rolledBottles = true;
  }
  // phase index from t (4 phases per cycle), with rare storm on HIGH.
  const idx = Math.floor(t.t * PHASES.length) % PHASES.length;
  const newPhase = PHASES[idx];
  if (newPhase !== t.phase) {
    t.phase = newPhase;
    s.dirty = true;
    // HUNGRY STORY does not wait for the cycle to come round (PLAN.md M9).
    //
    // Materials are the tide's to ration; story is not. A chapter whose flag has
    // just been earned but which has not washed in yet means the player did
    // everything asked of them and got told to wait — up to a full cycle, which
    // at the committed 480s is eight minutes of nothing. That is the tide acting
    // as a lock rather than as delivery, and it is the one place the clock can
    // starve the game instead of pacing it.
    //
    // Safe on every boundary because eligibility is self-limiting: each chapter
    // requires the previous one to have been READ, so at most one unread letter
    // can be on the sand at a time. rollBottles is a no-op when nothing is
    // eligible, which is the common case — this only fires when the story is
    // actually waiting.
    if (!rolledBottles) {
      rollBottles(s, dispatcher);
    }
    broadcast(dispatcher, { tide: tideDiff(t) });
    if (newPhase === "LOW" || newPhase === "HIGH") rollWeather(s, dispatcher, logger);
    carryTide(s, dispatcher, logger);
  } else if (Math.floor(before * 20) !== Math.floor(t.t * 20)) {
    // lightweight progress ticks for smooth client interpolation
    broadcast(dispatcher, { tide: tideDiff(t) });
  }
}

/// Which half-cycle the tide is in: even at low water's half, odd at high's.
function weatherHalf(t: TideState): number {
  return t.cycle * 2 + (t.t >= 0.5 ? 1 : 0);
}

/// Pure: what blows in next, given what is here and a roll in [0,1).
/// Bad weather does not follow itself — after rain, mist or a gale the next
/// half is fair — so a session is never one long storm.
function nextWeather(current: string, half: number, roll: number): string {
  if (half < WEATHER_FAIR_HALVES) return "clear";
  if (current !== "clear") return "clear";
  let total = 0;
  const pool: string[] = [];
  for (let i = 0; i < WEATHER_KINDS.length; i++) {
    const k = WEATHER_KINDS[i];
    if (k === "gale" && half < WEATHER_GALE_AFTER_HALVES) continue;
    pool.push(k);
    total += WEATHER_WEIGHTS[k];
  }
  let at = roll * total;
  for (let i = 0; i < pool.length; i++) {
    at -= WEATHER_WEIGHTS[pool[i]];
    if (at < 0) return pool[i];
  }
  return "clear";
}

function rollWeather(s: MatchState, dispatcher: nkruntime.MatchDispatcher, logger?: nkruntime.Logger) {
  if (s.weatherHeld) return;
  const half = weatherHalf(s.world.tide);
  if (s.world.weather.since === half) return;
  const before = s.world.weather.kind;
  let kind = nextWeather(before, half, Math.random());
  // A storm night that is due comes in on a high water, not whenever the dice
  // happen to say gale.
  if (s.world.tide.phase === "HIGH" && stormDue(s) && Math.random() < STORM_CHANCE) kind = "gale";
  const changed = kind !== before;
  s.world.weather = { kind: kind, since: half };
  s.dirty = true;
  if (changed) {
    broadcast(dispatcher, { weather: s.world.weather });
    weatherTurned(s, before, kind, dispatcher, logger);
    if (logger) logger.info("weather of %s turned %s (half %d)", s.worldId, kind, half);
  }
}

/// What a change in the weather does to the world, beyond how it looks.
/// Rain fills the pools. A gale takes more beach while it blows — so anything
/// left lying in its reach goes back to the sea — and when it has blown out it
/// leaves the sand full of what it dropped. Bad weather costs a little and
/// pays (DESIGN.md pillar 1: demanding, never cruel).
function weatherTurned(s: MatchState, was: string, now: string, dispatcher: nkruntime.MatchDispatcher, logger?: nkruntime.Logger) {
  if (was === now) return;
  let items: string[] = [];
  if (now === "rain" || now === "gale") items = items.concat(RAIN_FILLS);
  if (was === "gale") {
    items = items.concat(GALE_FLOTSAM);
    note(s, "weather:gale");
  }
  const restocked: { [id: string]: boolean } = {};
  let any = false;
  for (const id in s.world.nodes) {
    const def = NODES[id];
    if (def && items.indexOf(def.item) >= 0) {
      delete s.world.nodes[id];
      restocked[id] = true;
      any = true;
    }
  }
  if (any) {
    s.dirty = true;
    broadcast(dispatcher, { nodes: restocked });
    if (logger) logger.info("weather %s -> %s restocked %s in %s", was, now, Object.keys(restocked).join(","), s.worldId);
  }
  carryTide(s, dispatcher, logger);
  if (now === "gale" && s.world.tide.phase === "HIGH" && stormDue(s)) stormBegin(s, dispatcher, logger);
  else if (was === "gale" && s.storm) stormEnd(s, s.storm.flame > 0 ? "held" : "lost", dispatcher, logger);
}

/// Is this world owed a storm night? The lamp must be lit (there is nothing to
/// keep alight otherwise), BOTH keepers must be here (it is a two-person job,
/// and a keeper alone is never asked for one), and the last one must be a
/// while ago.
function stormDue(s: MatchState): boolean {
  const w = s.world;
  if (s.storm || !w.flags["lamp_lit"]) return false;
  if (!s.presence["keeper_a"] || !s.presence["keeper_b"]) return false;
  return !w.storm || w.tide.cycle - w.storm.last >= STORM_EVERY_CYCLES;
}

function stormState(s: MatchState): { [k: string]: any } {
  const st = s.storm;
  if (!st) return { active: false };
  const now = Date.now();
  let pumping = "";
  for (let i = 0; i < SLOTS.length; i++) {
    if (st.strokes[SLOTS[i]] && now - st.strokes[SLOTS[i]] <= STORM_STROKE_MS) pumping = SLOTS[i];
  }
  return {
    active: true,
    flame: Math.round(st.flame * 100) / 100,
    oil: Math.round(st.oil * 10) / 10,
    cans: { keeper_a: !!st.cans["keeper_a"], keeper_b: !!st.cans["keeper_b"] },
    pumping: pumping,
    left: Math.max(0, Math.round((st.ends - now) / 1000)),
  };
}

function stormBegin(s: MatchState, dispatcher: nkruntime.MatchDispatcher, logger?: nkruntime.Logger) {
  const w = s.world;
  s.storm = { ends: Date.now() + STORM_SECONDS * 1000, flame: 1, oil: 0, strokes: {}, cans: {}, sent: 0 };
  w.storm = { last: w.tide.cycle, held: w.storm ? w.storm.held : 0 };
  s.dirty = true;
  if (logger) logger.info("storm night begins in %s (cycle %d)", s.worldId, w.tide.cycle);
}

function stormTick(s: MatchState, dispatcher: nkruntime.MatchDispatcher, logger?: nkruntime.Logger) {
  const st = s.storm;
  if (!st) return;
  const now = Date.now();
  // Somebody left. It was a job for two; it is not held against the one who stayed.
  if (!s.presence["keeper_a"] || !s.presence["keeper_b"]) { stormEnd(s, "passed", dispatcher, logger); return; }
  let pumping = false;
  for (let i = 0; i < SLOTS.length; i++) {
    if (st.strokes[SLOTS[i]] && now - st.strokes[SLOTS[i]] <= STORM_STROKE_MS) pumping = true;
  }
  const next = stormStep(st.flame, st.oil, pumping, 1 / TICK_RATE);
  st.flame = next.flame;
  st.oil = next.oil;
  if (st.flame <= 0) { stormEnd(s, "lost", dispatcher, logger); return; }
  if (now >= st.ends) { stormEnd(s, "held", dispatcher, logger); return; }
  if (now - st.sent >= 500) {
    st.sent = now;
    broadcast(dispatcher, { storm: stormState(s) });
  }
}

function stormEnd(s: MatchState, result: string, dispatcher: nkruntime.MatchDispatcher, logger?: nkruntime.Logger) {
  if (!s.storm) return;
  const w = s.world;
  s.storm = null;
  s.dirty = true;
  const diff: { [k: string]: any } = { storm: { active: false, result: result } };
  if (result === "lost") {
    // The lamp is out. It is not broken, and nothing else is touched: the oil
    // is still in it, and the crank relights it the way it always has.
    w.flags["lamp_lit"] = false;
    diff.flags = { lamp_lit: false };
    note(s, "storm:lost");
  } else if (result === "held") {
    if (w.storm) w.storm.held += 1;
    note(s, "storm:held");
    if (!w.flags[STORM_HELD_FLAG]) {
      w.flags[STORM_HELD_FLAG] = true;
      diff.flags = {};
      diff.flags[STORM_HELD_FLAG] = true;
      diff.nodes = nodeStates(s);
    }
  }
  broadcast(dispatcher, diff);
  if (logger) logger.info("storm night %s in %s", result, s.worldId);
}

function normaliseWeather(stored: any): WeatherState {
  const w = stored || {};
  const kind = WEATHER_KINDS.indexOf(String(w.kind)) >= 0 ? String(w.kind) : "clear";
  return { kind: kind, since: Math.floor(Number(w.since) || 0) };
}

function tideDiff(t: TideState) {
  return {
    phase: t.phase, t: t.t, cycle: t.cycle, storm: t.storm,
    cycle_seconds: t.cycle_seconds,
  };
}

function resolveSlot(s: MatchState, sessionId: string, explicit?: string): Slot | null {
  const claimed = s.claims[sessionId] || [];
  if (explicit === "keeper_a" || explicit === "keeper_b") {
    return claimed.indexOf(explicit) >= 0 ? explicit : null;
  }
  return claimed.length === 1 ? claimed[0] : null;
}

// --- resource nodes ---

function nodeIsReady(w: WorldState, nodeId: string, def: NodeDef): boolean {
  if (def.requires_flag && !w.flags[def.requires_flag]) return false;
  const takenOn = w.nodes[nodeId];
  if (takenOn === undefined) return true;
  return w.tide.cycle - takenOn >= def.respawn_cycles;
}

/// Ready state for every known node, for the join snapshot.
function nodeStates(s: MatchState): { [id: string]: boolean } {
  const out: { [id: string]: boolean } = {};
  for (const id in NODES) out[id] = nodeIsReady(s.world, id, NODES[id]);
  return out;
}

/// Hand back to the shore whatever has been gone long enough. Announced as a
/// diff so both clients grow their driftwood back at the same moment.
function rollSpawns(s: MatchState, dispatcher: nkruntime.MatchDispatcher) {
  const restocked: { [id: string]: boolean } = {};
  let any = false;
  for (const id in s.world.nodes) {
    const def = NODES[id];
    if (!def) {
      delete s.world.nodes[id];   // a node that no longer exists in the table
      continue;
    }
    if (nodeIsReady(s.world, id, def)) {
      delete s.world.nodes[id];
      restocked[id] = true;
      any = true;
    }
  }
  if (any) {
    s.dirty = true;
    broadcast(dispatcher, { nodes: restocked });
  }
}

// --- story: bottles, neighbours, the log ---

/// Remember that something happened tonight. The log is assembled from these.
function note(s: MatchState, event: string) {
  if (s.sessionEvents.indexOf(event) < 0) s.sessionEvents.push(event);
  s.sessionLogged = false;
}

/// One bottle at most per cycle, drawn by weight from whatever is eligible. The
/// tide is the delivery mechanism, so nothing arrives off-schedule.
function rollBottles(s: MatchState, dispatcher: nkruntime.MatchDispatcher, logger?: nkruntime.Logger) {
  const w = s.world;
  const eligible: string[] = [];
  let total = 0;
  for (const id in BOTTLES) {
    const b = BOTTLES[id];
    if (w.bottles[id]) continue;                       // already here, or read
    if (w.tide.cycle < b.min_tide_cycle) continue;
    if (b.requires_flag !== "" && !w.flags[b.requires_flag]) continue;
    eligible.push(id);
    total += b.weight;
  }
  if (logger) logger.info("tide %d brought in %d eligible bottle(s)", w.tide.cycle, eligible.length);
  if (!eligible.length) return;

  let pick = Math.random() * total;
  let chosen = eligible[0];
  for (let i = 0; i < eligible.length; i++) {
    pick -= BOTTLES[eligible[i]].weight;
    if (pick <= 0) { chosen = eligible[i]; break; }
  }
  w.bottles[chosen] = "washed_up";
  s.dirty = true;
  const diff: { [k: string]: string } = {};
  diff[chosen] = "washed_up";
  broadcast(dispatcher, { bottles: diff });
}

/// The evening, written down. Assembled from what actually happened rather than
/// from anything a client claims, and written at most once per session.
function writeLogEntry(
  s: MatchState, dispatcher: nkruntime.MatchDispatcher, by: string, logger?: nkruntime.Logger,
) {
  if (logger) {
    logger.info("log requested: logged=%s events=%d", String(s.sessionLogged), s.sessionEvents.length);
  }
  if (s.sessionLogged || !s.sessionEvents.length) return;
  const entry: LogEntry = {
    day: s.world.log.length + 1,
    written_by: by,
    cycle: s.world.tide.cycle,
    lines: s.sessionEvents.slice(),
  };
  s.world.log.push(entry);
  s.sessionEvents = [];
  s.sessionLogged = true;
  s.dirty = true;
  broadcast(dispatcher, { log: s.world.log });
}

// --- helpers ---

function grant(s: MatchState, id: string, n: number) {
  const w = s.world;
  w.inventory[id] = Math.max(0, (w.inventory[id] || 0) + n);
  s.dirty = true;
}

function afford(w: WorldState, costs: { [k: string]: number }): boolean {
  for (const k in costs) {
    if ((w.inventory[k] || 0) < costs[k]) return false;
  }
  return true;
}

function changedInv(w: WorldState, touched: { [k: string]: number }) {
  const out: { [k: string]: number } = {};
  for (const k in touched) out[k] = w.inventory[k] || 0;
  return out;
}

function broadcast(dispatcher: nkruntime.MatchDispatcher, diff: object) {
  dispatcher.broadcastMessage(OP.STATE_DIFF, JSON.stringify(diff));
}

// --- persistence (Nakama storage as the single source of truth) ---

function loadWorld(nk: nkruntime.Nakama, worldId: string): WorldState {
  const res = nk.storageRead([{ collection: STORAGE_WORLDS, key: worldId, userId: SYSTEM_USER }]);
  if (res.length && res[0].value) {
    const stored = res[0].value as any;
    return {
      version: stored.version || 1,
      tide: normaliseTide(stored.tide),
      weather: normaliseWeather(stored.weather),
      flags: stored.flags || {},
      inventory: stored.inventory || {},
      milestones: stored.milestones || {},
      nodes: stored.nodes || {},
      bottles: stored.bottles || {},
      npcs: stored.npcs || {},
      carry: stored.carry || {},
      storm: stored.storm && typeof stored.storm.last === "number"
        ? { last: stored.storm.last, held: Number(stored.storm.held) || 0 } : undefined,
      log: stored.log || [],
      updated_at: stored.updated_at || 0,
    };
  }
  return freshWorld();
}

/// THE ARRIVAL (PLAN.md M9).
///
/// A new world is not an empty one. The first session used to open on a bare
/// shore with nothing to read and nothing to pick up until the tide came round
/// — the worst possible first impression of a game whose whole premise is that
/// the tide brings you things.
///
/// So the wreckage of your own arrival is already on the beach, and Elio's
/// first letter is already waiting rather than being rolled for. Everything
/// here is state a fresh world STARTS in; nothing re-applies on later loads.
function freshWorld(): WorldState {
  return {
    version: 1,
    tide: { phase: "LOW", t: 0, cycle: 0, storm: false, cycle_seconds: SECONDS_PER_CYCLE },
    weather: { kind: "clear", since: 0 },
    flags: {},
    inventory: {},
    milestones: {},
    // Every node absent from this map is ready (see nodeIsReady), so a fresh
    // world already has its full shore — including the arrival crates — rolled
    // and waiting. Pre-rolling is the ABSENCE of state, not an entry.
    nodes: {},
    // Chapter one does not wait on the tide. bottle_01 requires no flag and no
    // cycle, so rollBottles would have produced it at the first cycle boundary
    // anyway — this just means the letter is on the sand when you arrive
    // instead of eight minutes later.
    bottles: { bottle_01: "washed_up" },
    npcs: {},
    carry: {},
    log: [],
    updated_at: Date.now(),
  };
}

/// Worlds saved before the cycle length was tunable have no cycle_seconds.
function normaliseTide(stored: any): TideState {
  const t = stored || {};
  return {
    phase: String(t.phase || "LOW"),
    t: Number(t.t) || 0,
    cycle: Math.floor(Number(t.cycle) || 0),
    storm: !!t.storm,
    cycle_seconds: Number(t.cycle_seconds) || SECONDS_PER_CYCLE,
  };
}

function saveWorld(nk: nkruntime.Nakama, worldId: string, w: WorldState) {
  w.updated_at = Date.now();
  nk.storageWrite([{
    collection: STORAGE_WORLDS, key: worldId, userId: SYSTEM_USER,
    value: w as any, permissionRead: 2, permissionWrite: 0, // server-owned
  }]);
}

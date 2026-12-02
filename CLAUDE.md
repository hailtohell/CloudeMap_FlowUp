# CloudeMap_FlowUp — notes for Claude

A WoW Forever addon (Interface 16001, the Midnight client, Lua 5.1) that shows FlowUp Forever's
guide targets on CloudeMap's seamless world map, with their areas and the way to them. Owner: Andy
(GitHub `hailtohell`). Repo: `hailtohell/CloudeMap_FlowUp`. CloudeMap itself lives in
`hailtohell/CloudeMap`; `CloudeMap_ShortestPath` is the sister plugin this one is modelled on.

## Working rules (Andy's, keep them)

- **Self-contained (most important):**
  - never touch other addons' or Blizzard's frames or functions: no hooks, no replacing
    functions, no reparenting, no SetFrameLevel or SetSize on foreign frames, no HookScript on them;
  - read public APIs, SavedVariables and other addons' frames' fields only;
  - calling a foreign frame's own OnEnter or OnLeave script to show its tooltip is fine (CloudeMap
    does this for HereBeDragons icons, `B.HbdEnter`/`B.HbdLeave` in Bridge.lua, and moves the
    tooltip onto its own pin).
- **No extra runners:** no permanent OnUpdate or tickers of our own. Work on events and callbacks
  (CloudeMap's `OnRedraw`, game events). A frame that runs only while something is hovered or shown
  is fine. If periodic reading is truly needed, propose the cheapest option and ask Andy first.
- **Builds:** build a zip only when Andy says "build it" or "test build"; otherwise change only the
  working files. Builds go next to the working files as `CloudeMap_FlowUp-<version>.zip`.
- **Versions:**
  - started at 0.1.0; the number only goes up when Andy says push or ship;
  - test builds add `-N` (`0.1.0-1`, `0.1.0-2`, …), written into the zip's TOC only;
  - on push, bump the last number if `/reload` is enough, and the middle number if a full game
    restart is needed (new TOC files, new SavedVariables, new addon).
- **"Ship it":** push, plus a release zip, plus a changelog for Andy to paste. Give the paste text in
  plain rendered Markdown (no code box), and also as raw Markdown in a code box for GitHub.
- **README:** keep it in line with the features, and update it only when pushing or shipping.
- **Git:**
  - push only to `main`;
  - commit as `hailtohell` / `hailtohell@users.noreply.github.com` (never Andy's real email);
  - Andy makes the GitHub releases himself.
- **Replies:** don't recap earlier points.
- **Lua 5.1 limits:**
  - at most 200 locals per chunk and 60 upvalues per function;
  - `and`/`or` truncate multiple returns (assign explicitly);
  - `x and nil or y` is never nil;
  - guard Midnight's secret values with `issecretvalue`;
  - check every change: compile with lupa (`pip install lupa`, `lupa.lua51`, loadstring), then run
    the mock (below). Any `LUA ERROR` line is a failure.

## How it works (`FlowUp.lua`)

- **No API in FlowUp.** Its targets live in its private namespace (`ns.mapPinned`). Andy chose
  (2026-11-27) to read FlowUp's frames rather than patch FlowUp with a bridge file.
- **Source: FlowUp's minimap pins** (`MapPin.lua`: anonymous Frames on `Minimap`, recognised by the
  raw fields `sp`, `ring`, `glyph`, `icon`). `sp = { s = step, tg, m, x, y, r }`; `sp.s` is FlowUp's
  live step: group targets `s.g` (`m, x, y, r, q, i`), or `s.m/x/y` with `s.r`/`s.roam`. Coordinates
  are 0..100. Only **shown** pins count: hidden pool pins keep stale `sp`.
- **Spots** are built like FlowUp's `MapPin.Spots` (deduped by m:x:y). FlowUp's done/dropped test
  (`ns.TargetState`, `ns.TargetDropped`) is private, so a group target without a shown FlowUp pin
  is dropped when its quest is handed in (`IsQuestFlaggedCompleted`), complete (`IsComplete`) or its
  objective `i` is finished. A target FlowUp shows a pin for is always kept.
- **No pin on the minimap:** FlowUp only makes minimap pins for the player's continent (and none in
  instances). Then the last step is kept, unless the player is on that step's continent (FlowUp
  would show it, so it has none) or FlowUp's own map pin option is off (`FlowUpDB.opts.mapPin ==
  false`: FlowUp sets the game waypoint, which CloudeMap draws itself).
- **Pins look like FlowUp's own:** its dark circle and accent ring with the step's glyph or icon in
  the middle, drawn ahead of time into `Gfx/Pin_*.tga` by `tools/make_pins.py` (from FlowUp's GPL
  `Media/circle`, `ring`, `step_*` and its OFL Liberation Sans Bold). `SpotIcon` picks one the way
  FlowUp's `UI.lua SetIcon` does (as `MapPin.lua` Paint calls it): a group target is `{ t = "C",
  o = tg.o }`; a kind in `ICON_O` (kill, loot, group, fork) gets `Pin_<kind>`; event taxi/bind/
  hearth shows the game atlas (FlightMaster, Innkeeper); type A/T/D (quest, hand-in, dungeon, atlas
  in FlowUp) gets `Pin_A`/`Pin_T`/`Pin_D`; otherwise the glyph of the type (`Pin_C` "o", `K` "^",
  `V` ">", `S` "$", `N` "i"). Glyph colours are FlowUp's `GLYPH` (A/T in the default theme's gold).
- **FlowUp's logo is never shown:** `Media/logo.tga` (and `Media/ban_*.tga`, the `Routes` folder)
  are All Rights Reserved and "may only be shown as part of FlowUp". FlowUp shows it on `/way` pins
  (no type); here those get `Pin_C`. The TOC icon is our own `Gfx/Icon.tga`.
- **Tooltip:** FlowUp's own, by calling the OnEnter/OnLeave of a FlowUp pin (shown or hidden) whose
  `sp.s` is the same step (same `tg` preferred), then moving the tooltip onto our pin. Side effect:
  FlowUp's minimap pin grows while ours is hovered (its own OnEnter does that). Fallback: "FlowUp"
  plus `s.plain`.
- **`/way` waypoints** (FlowUp 1.2.22+): FlowUp pins them like a step (`{ m, x, y, plain, way =
  true }`), so they show as a target. FlowUp's tooltip says to right-click to remove it; our pin's
  right-click calls FlowUp's public slash command `SlashCmdList.FLOWUPWAY("clear")` (`/fway clear`,
  Andy's choice over calling its pin's OnMouseUp), then reads again. No menu: it goes at once.
  FlowUp also removes it within 10 yards (no event: the walking re-read picks that up).
- **Shapes** (canvas units, redrawn on zoom): each area as a FlowUp-style disc (`Media\circle`,
  alpha 0.13) and ring (48 segments), radius in yards via `C_Map.GetMapWorldSize` (fallback
  `GetWorldPosFromMapPos` at 0,0 and 1,1); the **way**: from the hero to the nearest target, then
  fainter legs on through the rest (nearest first, at most 8 walked). No hero line in an instance
  or when the target is on another continent.
- **Walking paths come from Shortest Path Forever** (Andy, 2026-11-27: "so I can use both at the
  same time"), an optional dependency (`## OptionalDeps: ShortestPathForever` in the TOC: loaded
  first when installed, never required; every use goes through `SPF()`, which finds its API or nil): its public `ShortestPathForever.API.WalkPath(owner, from, to, callback)` (API 2.7+,
  `Core/APIWalks.lua`), with places as `{ map = uiMapID, x, y }` (0..1); the answer is
  `{ waypoints = { {map, x, y} ... }, yards, navVersion }` or nil and a reason (`combat`,
  `nodata`, `loading`, `invalid`, ...). It runs on Shortest Path's own path queue and frame budget,
  starts no journey and keeps one request per owner, so it never touches Shortest Path's own
  journey. Owners: `"CloudeMap_FlowUp"` for the hero's walk, `"CloudeMap_FlowUp legs"` for the legs
  (one at a time, cached until the step changes). The hero's walk is asked again when the nearest
  target changes or the hero is more than 2 canvas units (about 23 yards) off it, at most every 2 s
  (10 s after a failure for the same target); the line runs from the hero to the walk point
  nearest the hero (searched 40 points ahead of the last). In combat, without Shortest Path, or on
  failure the line is straight; `PLAYER_REGEN_ENABLED` asks again. Nothing is asked while the way's
  toggle is off. FlowUp's own walking path (`WalkLine.lua`) stays private and unused.
- **The hero's walk starts at `"player"`** where Shortest Path offers it (API 2.13, its 1.49.0, from
  Andy's report #1409): on the floor the player is on, as its journeys do, so a walk from inside
  Ironforge leaves through the gates instead of over the mountain. Older APIs, or a refusal
  `"unavailable"` (no live place: instance, taxi), fall back to the player's map position. Legs
  between targets start from places, as before. `/cmap status` says which ("from your floor" or
  "from your map position").
- **The hero's way is Shortest Path's full route** from its 1.50.3 (API 2.15): `API.PlanRoute(owner,
  from, to, callback)` (Andy's request, its #1445) plans the route a journey would take, with the
  player's own route settings (hearthstone, teleports, flights, boats, walks), and answers
  `{ seconds, legs = { { mode, text, seconds, from?, to?, waypoints? } }, navVersion }` without
  starting any journey, guidance or pin. One request per owner (`"CloudeMap_FlowUp"`), refusals as
  `WalkPath`. `Parts` turns it into what is drawn, **as CloudeMap_ShortestPath 0.1.4 draws a
  journey** (Andy, 2026-11-29: "feature parity"): a walk as breadcrumb dots along its `waypoints`
  (Shortest Path's `media\Dot`: 6 px dot over a 9 px dark rim, every 11 px, at most 1200, wider apart
  beyond; straight from/to when it has no bends; lines instead of dots without Shortest Path, as
  the texture is its), a flight along its flight paths and a boat or zeppelin along the ship's
  path round the land (`Paths.lua`: `ns.FlightPath`, `ns.ShipPath`, the plugin's FlightPath /
  LegPath / Trace / Bridge, returning flat canvas lists), every other leg straight; each in
  Shortest Path's colour for its kind (`LEG_COLOR`: flight green, boat blue, zeppelin red-orange,
  lift and tram orange, teleport, portal and passage purple), tinted blue. The first leg is drawn
  full, later legs recede (`LATER_A` 0.45, the plugin's `LATER`). The walked legs between group
  targets are dots too.
- **Transport data:** `Transit.lua` and `Lanes.lua` are copies of CloudeMap_ShortestPath's (0.1.4;
  generated there from Shortest Path Forever 1.50.4 by its `tools/gen_transit.py` and
  `gen_lanes.py`). When that plugin regenerates them, copy them here again (only the first comment
  line names this plugin). They are loaded into this addon's own namespace (`ns.TRANSIT`,
  `ns.LANES`).
- **The route in the tooltip:** below FlowUp's own tooltip on the pin the route leads to,
  `RouteTip` adds "Route" with its time and the steps (`leg.text`, at most 12, the first white, the
  rest gold), worded as CloudeMap_ShortestPath's goal pin.
- **Told apart from Shortest Path's own journey** (Andy, 2026-11-29): FlowUp's way is tinted blue
  (walks `WAY` 0.1, 0.45, 1; the other legs' colours mixed 35 % towards `BLUE`), areas keep FlowUp's
  cyan. **Side by side where it is the same:** `JourneyNow` reads Shortest Path's `Journey()` legs
  (kind and both ends, placed with plain `ToCanvas` as CloudeMap_ShortestPath places them) and the
  walk under way along `Guidance().waypoints`. A part of our route is the journey's leg when the
  kind matches and both ends lie within `MATCH` (1.5 canvas units), or, for our first walk against
  the journey's first leg, the far end alone (both start where the hero was): the whole part is
  moved. Otherwise a walk's points within `SHARED` (3 px) of the walk under way, running the same
  way, are moved. Moved means to the right of our own direction by both lines' width, so they
  touch: 9 px for dots (two 9 px rims), `TOUCH` 5 px for lines (two 5 px outlines). The journey
  is read on each `Shapes` and on Shortest Path's public `Subscribe` callback.
- **Cities drawn bigger (Ironforge):** CloudeMap draws a city with its own map enlarged on top of
  its zone and places the hero there, while Shortest Path names a walk's points on the zone (Dun
  Morogh). `Deepest` moves each walk point, and each target (`Where`, cached on the spot), onto
  the deepest child map at that place (`C_Map.GetMapInfoAtPosition` and `GetMapRectOnMap`, up to 3
  levels), so the walk through Ironforge is drawn on Ironforge's map. Andy's report, 2026-11-27:
  the line jumped from the hero in Ironforge straight to the gate.
- **Lines** are CloudeMap-style `CreateLine` pairs (long walks thinned to a segment every 4 screen
  pixels, at most 1500): dark outline plus FlowUp's default accent
  `0, 0.69, 0.81`, on the plugin's own frame at the pins' level, anchored to CloudeMap's pin layer.
- **When it reads and draws** (Andy, 2026-12-02: as light as CloudeMap_ShortestPath, which has no
  timer of its own):
  - FlowUp's pins are read at login, 0.4 s after quest, zone, level and entering-world events and
    leaving combat (one `C_Timer.After` at a time), and after a walk of about 30 yards (2.5 canvas
    units, at most once a second), because FlowUp ticks some steps by arriving somewhere.
  - **Everything is built (`Shapes`) and placed (`Draw`) only when something changes:** FlowUp's
    targets (`Read` rebuilds only when their signature changed), a route answer (`Refresh`), the
    journey (Shortest Path's `Subscribe`: the only place `JourneyNow` is called, besides the hook
    and the way's toggle), a zoom (`OnRedraw`), a toggle, and the hero having walked `CUT_STEP`
    (10) points of the first walk, when the walked part is cut off.
  - **Between, the hero is followed by one line** (`HeroLine`, two `SetPoint` calls): from the hero
    to the walk point reached when the hero is more than `CONNECT` (0.8 canvas units, ~9 yards) off
    the walk, to the start of a first flight or teleport, or to the target on a straight way.
    `Tick` (the plugin's frame's OnUpdate, a child of CloudeMap's view, so it runs only while
    CloudeMap is shown; every 0.2 s, acting when the hero moved 2 screen pixels) keeps the
    progress (`Progress`: nearest of the next 40 walk points), asks for a new route when the hero
    is more than 2 canvas units off, and moves that line.
  - The mock measures it: 25 ticks walking along a 40-point route cost 2 rebuilds and ~12 frame
    placement calls a tick (before: 25 rebuilds, ~124 a tick, and up to 1200 dots each).
- **Toggles** (CloudeMap's Pins list, Other addons → FlowUp), each on its own: `flowup` the pins,
  `flowupareas` the areas (discs and rings), `flowuppath` the way (hero line and legs). The last two
  are categories with no pins (`noCount`), used only as switches; `OnToggle` redraws.
- `/cmap status` gives targets, where the step came from, FlowUp pins shown, lines, reads, the way
  (Shortest Path's walk and its points, or straight and why) and the legs walked.

## Tools

- `tools/make_pins.py` (needs pillow): draws `Gfx/Pin_*.tga` from an unpacked FlowUp folder:
  `python3 -I tools/make_pins.py <FlowUp folder> Gfx`. Rerun it if FlowUp changes its pin art.
- `tools/make_icons.py` (needs pillow): draws `Gfx/Icon.tga` (CloudeMap's icon split diagonally
  with an original half: a dashed way to an area ring, gold chevrons):
  `python3 -I tools/make_icons.py <CloudeMap folder>/Gfx/CloudeMap.tga Gfx`. Nothing of FlowUp's art.
- `tools/mock/`: a Lua 5.1 mock of the game (from `CloudeMap_ShortestPath/tools/mock/`, loading
  CloudeMap by its TOC). Needs CloudeMap's folder:
  `PLUGIN_DIR=<this repo> python3 -I tools/mock/run_mock.py <CloudeMap folder> xy tools/mock/mock_plugin.lua`.
  It fakes FlowUp's minimap pins and checks targets, dedupe, done targets, icon, tooltips, the hero
  line following, re-reads, another continent, FlowUp's pin option off, `/way` right-click, Shortest Path's walks (answer,
  progress, off the way, combat, toggle off, not installed), a point in a city, the `"player"` start (2.13, unavailable,
  2.11), PlanRoute (2.15: parts, leg colours, asking again when carried off, beside a shared
  journey by leg and by the walk under way, dots moved 9 px and lines 5 px, blue dots, later legs
  receding, the route in the tooltip), zoom, the three toggles and status.

## Open items

- **Not yet checked in game:** pin icons (FlowUp may paint a glyph instead of an icon), area radius
  against FlowUp's own disc, the tooltip moving onto our pin, steps changing on arrival.
- The source is FlowUp's `MapPin.lua`, written against 1.2.19 and checked unchanged for us in 1.2.23
  (1.2.23 only added the `/way` pin's right-click and its 10-yard auto-clear); if FlowUp renames `sp`, `ring`, `glyph` or `icon`,
  nothing is found (status shows 0 pins).
- A bridge file inside FlowUp (`FlowUpBridge` global) would give exact targets and change
  callbacks; Andy turned it down for now.
- **Not yet checked in game:** Shortest Path's walks on CloudeMap (into caves, across zone edges).

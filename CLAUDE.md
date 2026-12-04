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
- **Two ways to draw the way** (Andy, 2026-12-02: "work independently of shortestpath as a baseline
  and if cloudemap_shortestpath is detected then using its interface"; the baseline "the most basic
  way, the way flowup handles it"):
  - **Baseline (no CloudeMap_ShortestPath):** straight lines, drawn here. From the hero to the
    nearest target (`HeroLine`), then fainter (`LATER_A` 0.45) on through the rest, nearest first.
    Nothing is asked of Shortest Path Forever, even when it is installed. No hero line in an
    instance or when the target is on another continent.
  - **With CloudeMap_ShortestPath** (`CMSP()`: global `CloudeMap_ShortestPath`, `version` >= 1,
    `ShowRoute` a function; its 0.1.5): the route comes from Shortest Path Forever (which that plugin
    needs; `SPF()` finds its API only alongside `CMSP()`), and this plugin hands it to
    `CloudeMap_ShortestPath.ShowRoute("CloudeMap_FlowUp", { legs = ... }, { colour = WAY, tint = BLUE,
    tintBy = TINT, full = 1, later = LATER_A })` each time it changes, and `HideRoute` when there is
    none, the way is toggled off, or the route was refused. That plugin draws it as it draws the
    journey (walk dots, flight paths, ship routes round the land, leg colours tinted blue, later
    legs fainter) and places it beside its journey where both are the same leg. Nothing of
    Shortest Path's drawing (`Transit.lua`, `Lanes.lua`, `Paths.lua`, dots, side-by-side) lives
    here any more (removed in 0.4.0). The areas, the pins and the hero's line stay ours.
- **Asking Shortest Path** (only with CloudeMap_ShortestPath): `API.PlanRoute(owner, from, to, cb)`
  (API 2.15, its 1.50.3, Andy's request #1445: the route a journey would take with the player's
  route settings, `{ seconds, legs = { { mode, text, seconds, from, to, waypoints? } } }`, no
  journey started), else `API.WalkPath` (2.7: `{ waypoints }`, made into one walk leg). From
  `"player"` (2.13, its 1.49.0, Andy's report #1409: the player's floor, so a walk out of Ironforge
  goes through the gates); on `"unavailable"` or older APIs from the player's map position.
  Owners: `"CloudeMap_FlowUp"` for the hero's route, `"CloudeMap_FlowUp legs"` for the walks between
  the other targets (`WalkPath`, one at a time, at most 8, cached until the step changes; handed on
  with the route as later walk legs). The route is asked again when the nearest target changes or
  the hero is more than `OFF` 2 canvas units (~23 yards) off it, at most every 2 s (10 s after a
  failure for the same target); `PLAYER_REGEN_ENABLED` asks again after combat. Nothing is asked
  while the way's toggle is off or in flight.
- **Following the hero** (this plugin's part; Shortest Path does not expose its own tracking): the
  first walk's waypoints are placed on the canvas once (`Lead`); `Progress` finds the point nearest
  the hero among the next 40 (`AHEAD`); each time it passes one, the walked part is cut and the
  route handed on again (`Show`; at least two waypoints are kept). `Advance` drops a leg as the
  journey moves on a step: at the end of the walk under way (within `CONNECT`), on boarding a flight
  (the legs before it dropped) and on landing (the flight dropped, the route asked for again).
  Boarding and landing: `PLAYER_CONTROL_LOST` / `PLAYER_CONTROL_GAINED`, then `UnitOnTaxi` 0.5 s
  later (`TaxiCheck`). The hero's line runs from the hero to the walk point reached when more than
  `CONNECT` (0.8 canvas units) off it, to the start of a first flight or teleport, or to the target
  on a straight way; hidden in flight.
- **Zoom:** CloudeMap_ShortestPath 0.1.5 re-places another plugin's route on a zoom only while it
  has a journey of its own (its `Redraw` looks at `s.polys`/`s.hover`), so `Redraw` here hands the
  route on again when the scale changes. Drop that once its `Redraw` counts `s.routes`.
- **The route in the tooltip:** below FlowUp's own tooltip on the pin the route leads to,
  `RouteTip` adds "Route" with its time and the steps (`leg.text` of the legs left, at most 12, the
  first white, the rest gold), worded as CloudeMap_ShortestPath's goal pin. Only for a PlanRoute
  route.
- **Areas:** each as a FlowUp-style disc (`Media\circle`, alpha 0.13) and ring (48 segments),
  radius in yards via `C_Map.GetMapWorldSize` (fallback `GetWorldPosFromMapPos` at 0,0 and 1,1), in
  FlowUp's cyan `ACCENT`.
- **Cities drawn bigger (Ironforge):** CloudeMap draws a city with its own map enlarged on top of
  its zone and places the hero there, while Shortest Path names points on the zone (Dun Morogh).
  `Deepest` moves each target (`Where`, cached on the spot) and each walk point followed onto the
  deepest child map there (`GetMapInfoAtPosition` and `GetMapRectOnMap`, up to 3 levels).
- **Lines** are CloudeMap-style `CreateLine` pairs (dark outline plus colour, at most 1500) on the
  plugin's own frame at the pins' level, anchored to CloudeMap's pin layer.
- **When it reads and draws** (as light as CloudeMap_ShortestPath, which has no timer of its own):
  - FlowUp's pins are read at login, 0.4 s after quest, zone, level and entering-world events and
    leaving combat (one `C_Timer.After` at a time), and after a walk of about 30 yards (2.5 canvas
    units, at most once a second), because FlowUp ticks some steps by arriving somewhere.
  - `Shapes` (canvas units) runs only when something changes: the targets' signature (`Read`), a
    route answer (`Refresh`), a toggle, a leg dropped, or once the hero is placed if it was not
    (`st.heroless`). A zoom only re-places (`Draw`).
  - `Tick` (OnUpdate of the plugin's frame, a child of CloudeMap's view, so it runs only while
    CloudeMap is shown; every 0.2 s, acting when the hero moved 2 screen pixels) keeps the
    progress, cuts, advances, asks when off the route, and moves the hero's line. The mock: walking
    a 40-point route, passing a point each tick, costs no rebuild, one `ShowRoute` per point and
    ~2 of our frame calls a tick.
- **Toggles** (CloudeMap's Pins list, Other addons → FlowUp), each on its own: `flowup` the pins,
  `flowupareas` the areas (discs and rings), `flowuppath` the way (hero line, straight legs, and the
  route handed to CloudeMap_ShortestPath). The last two are categories with no pins (`noCount`),
  used only as switches.
- `/cmap status` gives targets, where the step came from, FlowUp pins shown, lines, reads, the way
  (straight and why, or Shortest Path's route or walk, its legs and time, drawn by CloudeMap:
  Shortest Path) and the legs walked.

## Tools

- `tools/make_pins.py` (needs pillow): draws `Gfx/Pin_*.tga` from an unpacked FlowUp folder:
  `python3 -I tools/make_pins.py <FlowUp folder> Gfx`. Rerun it if FlowUp changes its pin art.
- `tools/make_icons.py` (needs pillow): draws `Gfx/Icon.tga` (CloudeMap's icon split diagonally
  with an original half: a dashed way to an area ring, gold chevrons):
  `python3 -I tools/make_icons.py <CloudeMap folder>/Gfx/CloudeMap.tga Gfx`. Nothing of FlowUp's art.
- `tools/mock/`: a Lua 5.1 mock of the game (from `CloudeMap_ShortestPath/tools/mock/`, loading
  CloudeMap by its TOC). Needs CloudeMap's folder:
  `PLUGIN_DIR=<this repo> python3 -I tools/mock/run_mock.py <CloudeMap folder> xy tools/mock/mock_plugin.lua`.
  It fakes FlowUp's minimap pins, Shortest Path's API and CloudeMap_ShortestPath's `ShowRoute` /
  `HideRoute`, and checks targets, dedupe, done targets, icons, tooltips, the hero line following,
  re-reads, another continent, FlowUp's pin option off, `/way` right-click, the baseline (no
  Shortest Path calls, straight legs), the route handed on (walks, colours, cut while walking, off
  the way, combat, toggle off, Shortest Path Forever missing), the `"player"` start (2.13,
  unavailable, 2.11), PlanRoute (2.15, the tooltip, carried off), a point in a city, the cost of
  walking, a flight (arriving, boarding, in flight, landing), zoom, the toggles and status.

## Open items

- **Not yet checked in game:** pin icons (FlowUp may paint a glyph instead of an icon), area radius
  against FlowUp's own disc, the tooltip moving onto our pin, steps changing on arrival.
- The source is FlowUp's `MapPin.lua`, written against 1.2.19 and checked unchanged for us in 1.2.23
  (1.2.23 only added the `/way` pin's right-click and its 10-yard auto-clear); if FlowUp renames `sp`, `ring`, `glyph` or `icon`,
  nothing is found (status shows 0 pins).
- A bridge file inside FlowUp (`FlowUpBridge` global) would give exact targets and change
  callbacks; Andy turned it down for now.
- **Not yet checked in game:** the route through CloudeMap_ShortestPath's `ShowRoute` (0.4.0).

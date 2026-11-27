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
  `GetWorldPosFromMapPos` at 0,0 and 1,1); the **way**: a straight line from the hero to the
  nearest target, then faint legs on through the rest (nearest first). No hero line in an instance
  or when the target is on another continent. FlowUp's own walking path (`WalkLine.lua`) is
  private and its drawn lines carry no data, so it can't be followed.
- **Lines** are CloudeMap-style `CreateLine` pairs (dark outline plus FlowUp's default accent
  `0, 0.69, 0.81`) on the plugin's own frame at the pins' level, anchored to CloudeMap's pin layer.
- **When it reads:** at login, on CloudeMap's `OnRedraw`, and 0.4 s after quest, zone, level and
  entering-world events (one `C_Timer.After` at a time). The plugin's frame is a child of
  CloudeMap's view, so its OnUpdate runs only while CloudeMap is shown: every 0.2 s it moves the
  hero's end of the line (when the hero moved 2 screen pixels), and after a walk of about 30 yards
  (2.5 canvas units, at most once a second) it reads FlowUp again, because FlowUp ticks some steps
  by arriving somewhere, which no game event announces.
- **Toggles** (CloudeMap's Pins list, Other addons → FlowUp), each on its own: `flowup` the pins,
  `flowupareas` the areas (discs and rings), `flowuppath` the way (hero line and legs). The last two
  are categories with no pins (`noCount`), used only as switches; `OnToggle` redraws.
- `/cmap status` gives targets, where the step came from, FlowUp pins shown, lines and reads.

## Tools

- `tools/make_pins.py` (needs pillow): draws `Gfx/Pin_*.tga` from an unpacked FlowUp folder:
  `python3 -I tools/make_pins.py <FlowUp folder> Gfx`. Rerun it if FlowUp changes its pin art.
- `tools/make_icons.py` (needs pillow): draws `Gfx/Icon.tga` (CloudeMap's icon split diagonally
  with an original half: a dashed way to an area ring, gold chevrons)
    `python3 -I tools/make_icons.py <CloudeMap folder>/Gfx/CloudeMap.tga Gfx`. Nothing of FlowUp's art.
- `tools/mock/`: a Lua 5.1 mock of the game (from `CloudeMap_ShortestPath/tools/mock/`, loading
  CloudeMap by its TOC). Needs CloudeMap's folder:
  `PLUGIN_DIR=<this repo> python3 -I tools/mock/run_mock.py <CloudeMap folder> xy tools/mock/mock_plugin.lua`.
  It fakes FlowUp's minimap pins and checks targets, dedupe, done targets, icon, tooltips, the hero
  line following, re-reads, another continent, FlowUp's pin option off, `/way` right-click, zoom, the three toggles and status.

## Open items

- **Not yet checked in game:** pin icons (FlowUp may paint a glyph instead of an icon), area radius
  against FlowUp's own disc, the tooltip moving onto our pin, steps changing on arrival.
- The source is FlowUp's `MapPin.lua`, written against 1.2.19 and checked unchanged for us in 1.2.23
  (1.2.23 only added the `/way` pin's right-click and its 10-yard auto-clear); if FlowUp renames `sp`, `ring`, `glyph` or `icon`,
  nothing is found (status shows 0 pins).
- A bridge file inside FlowUp (`FlowUpBridge` global) would give exact targets, FlowUp's walking
  path and change callbacks; Andy turned it down for now.

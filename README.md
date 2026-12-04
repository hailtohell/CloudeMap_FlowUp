# CloudeMap: FlowUp

> **AI disclaimer:** this plugin's code and this README were written with an AI assistant (Claude,
> by Anthropic), directed, tested and reviewed in game by a human. Expect the occasional rough
> edge; use it at your own risk.

A plugin for [CloudeMap](https://www.curseforge.com/wow/addons/cloudemap) that shows
[FlowUp Forever](https://www.curseforge.com/wow/addons/flowup-forever)'s guide targets on
CloudeMap's map, with the way to them.

## Requirements

- **Required:** [CloudeMap](https://www.curseforge.com/wow/addons/cloudemap), the seamless world map
  this plugin draws on
- **Required:** [FlowUp Forever](https://www.curseforge.com/wow/addons/flowup-forever), the leveling
  guide whose targets are shown (tested with 1.2.19 to 1.2.29)
- **Optional, for the route:** [CloudeMap: Shortest Path](https://github.com/hailtohell/CloudeMap_ShortestPath)
  0.1.5 or later, with [Shortest Path Forever](https://www.curseforge.com/wow/addons/shortest-path-forever)
  (1.50.3 or later for the full route). Without them, the way is drawn as straight lines.
- WoW Forever (Interface 16001)

## Features

- **Guide targets:** the places FlowUp's current step sends you to, as pins that look like
  FlowUp's own. All the targets of a group step show at once, and the ones you're done with drop off.
- **FlowUp's tooltips:** hover a pin for FlowUp's own step tooltip.
- **Areas:** a step that covers an area (kill or gather around a place) shows it as FlowUp does,
  a tinted disc with a ring.
- **The way there:** from you to the nearest target, following you as you move, then on through
  the other targets, nearest first. On its own the plugin draws it as straight lines, the way
  FlowUp goes target by target, and asks nothing of Shortest Path.
- **With CloudeMap: Shortest Path:** the way is the route Shortest Path would take, and
  [CloudeMap: Shortest Path](https://github.com/hailtohell/CloudeMap_ShortestPath) draws it just as
  it draws your journey: walks as breadcrumb dots round hills, walls and water, flights along their
  flight paths, boats and zeppelins along the ships' routes, teleports and portals straight, and
  later legs fainter. Shortest Path 1.50.3 or later plans the whole way, with your hearthstone,
  teleports, flights and boats; older versions give the walking path alone. The route keeps up as
  you walk, reach a flight master, take off and land, and the pin's tooltip lists its steps and
  time. It never starts or changes a journey of Shortest Path's own, so both can be used at once:
  FlowUp's way is tinted blue, and where it is the same as your journey it is drawn right beside
  it. In combat the way is straight until Shortest Path answers again.
- **`/way` waypoints:** a waypoint set with FlowUp's `/way` or `/fway` shows as a target too.
  Right-click it on CloudeMap to remove it.
- On every map and at every zoom. CloudeMap's Pins list, under Other addons → FlowUp, has a toggle
  each for the targets, their areas and the way to them.
- `/cmap status` shows what the plugin reads from FlowUp.

## How it gets FlowUp's targets

FlowUp has no interface for other addons. The plugin reads the targets from FlowUp's own minimap
markers, without changing or hooking anything of FlowUp's. So:

- a target on another continent (FlowUp shows none there) keeps the last step seen until FlowUp
  shows the next one;
- with FlowUp's own map pin switched off in its options, nothing is shown here: FlowUp then sets
  the game's map pin, which CloudeMap shows by itself;
- while CloudeMap is open, FlowUp is read again every 30 yards or so that you walk, because FlowUp
  ticks some steps off when you arrive somewhere.

Written against FlowUp 1.2.19, checked up to 1.2.29.

## Credits

- The pins are drawn from FlowUp's circle, ring and step icons (GPL-3.0-or-later) with Liberation
  Sans Bold (SIL OFL 1.1), and the area discs use FlowUp's `circle` texture from your FlowUp folder.
  FlowUp's logo is not used.
- With CloudeMap: Shortest Path, the route comes from Shortest Path Forever by cjber
  (GPL-3.0-or-later), through its public API.

## License

GNU General Public License v3 or later, see `LICENSE`.

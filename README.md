# CloudeMap: FlowUp

> **AI disclaimer:** this plugin's code and this README were written with an AI assistant (Claude,
> by Anthropic), directed, tested and reviewed in game by a human. Expect the occasional rough
> edge; use it at your own risk.

A plugin for [CloudeMap](https://github.com/hailtohell/CloudeMap) that shows FlowUp Forever's
guide targets on CloudeMap's map, with the way to them. Both addons are required.

## Features

- **Guide targets:** the places FlowUp's current step sends you to, as pins that look like
  FlowUp's own. All the targets of a group step show at once, and the ones you're done with drop off.
- **FlowUp's tooltips:** hover a pin for FlowUp's own step tooltip.
- **Areas:** a step that covers an area (kill or gather around a place) shows it as FlowUp does,
  a tinted disc with a ring.
- **The way there:** a line from you to the nearest target that follows you as you move, then
  fainter lines on through the other targets, nearest first. With
  [Shortest Path Forever](https://github.com/cjber/shortest-path-forever) installed, the lines
  follow its walking paths round hills, walls and water; without it (or in combat) they are
  straight. This never touches a journey of Shortest Path's own, so both can be used at once.
  Shortest Path 1.49.0 or later starts the walk on the floor you're on (out of Ironforge through
  its gates, not over the mountain).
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

Written against FlowUp 1.2.19, checked with 1.2.23.

## Credits

- The icon is half CloudeMap's own, half original art; nothing of FlowUp's art is used.
- The pins are drawn from FlowUp's circle, ring and step icons (GPL-3.0-or-later) with Liberation
  Sans Bold (SIL OFL 1.1), and the area discs use FlowUp's `circle` texture from your FlowUp folder.
  FlowUp's logo is not used.

## License

GNU General Public License v3 or later, see `LICENSE`.

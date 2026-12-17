# Chaos VI Workshop

Lua effect packs for [Chaos VI](https://github.com/Ghostdudes/Chaos-VI), the chaos mod for GTA VI. Every pack here is
plain-text Lua: a Lua pack can't read or write files, go online or run programs, so packs from here are safe to try.

## Installing a pack

1. Open the pack's folder under [`packs`](packs) and download its files (`pack.json` and every `.lua` file).
2. Put them in a folder of their own in the game's mods folder: `mods\ChaosVI\effects\<pack folder>\`.
3. Restart the game, or use **Reload Effects** in Chaos VI's menu (Ctrl+.) > Chaos VI Settings > Developer Options.

The pack's effects then show under **Choose Effects** and **Effects by Pack**. Some packs' effects start off: give them a
weight to turn them on.

## Making and submitting a pack

How to write effects is in Chaos VI's [Lua pack guide](https://github.com/Ghostdudes/Chaos-VI/blob/main/PackSDK/Lua/README.md).
[`packs/example-lua`](packs/example-lua) is a complete pack to copy.

To submit one:

1. Fork this repo and add your pack as `packs/<your-pack>/`. The folder name is the pack's id: 2-40 lower-case letters,
   digits or dashes, such as `drunk-traffic`.
2. Put a `pack.json` in it with all five keys:

   ```json
   {
     "name": "Drunk Traffic",
     "author": "Your name",
     "description": "One or two sentences on what the pack's effects do.",
     "version": "1.0.0",
     "link": "https://github.com/you"
   }
   ```

3. Add your `.lua` files next to it. Nothing else: no folders, sounds, DLLs or compiled Lua.
4. Open a pull request. A check runs on it; fix anything it reports. The pack goes live once the pull request is merged.

**Updating a pack:** change its files and raise `version` in its `pack.json` in the same pull request (the check
insists), so players see there's an update.

### Rules

- Lua only, up to 256 KB a file and 1 MB a pack.
- Pack names and effect names must be unique across the workshop, and can't reuse Chaos VI's built-in effect names
  (Chaos VI would refuse the clash). Test your pack in game first; ViceHook.log lists any effect Chaos VI refused.
- Nothing hateful, sexual or aimed at real people, and nothing that only works online.
- Only submit work that's yours, or that you have permission to share. By submitting, you share your pack under this
  repo's MIT license.

## For tools: index.json

[`index.json`](index.json) lists every pack: its `pack.json` details, when it last changed, its files with their size
and SHA-256, and the effects it declares. It's rebuilt automatically whenever a pack changes on `main`. A pack's files
are at `<raw><id>/<path>`, where `raw` is given at the top of the index.

`python tools/workshop.py check` runs the same check as pull requests; `python tools/workshop.py index` rebuilds the
index.

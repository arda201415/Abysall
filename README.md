# Abysall Hub is a free, open-sourced script hub I made because scripting is fun.
If you want to try it for yourself:
```
loadstring(game:HttpGet("https://raw.githubusercontent.com/arda201415/Abysall/refs/heads/main/Loader.luau"))()
```
Feel free to use any of the source code for your own projects, but credit would be appreciated.

The startup screen shows download, compatibility, interface, settings and addon
progress. Failed loads show the stage and a copyable error; successful loads close
the screen automatically. Its palette follows the theme used last, so it opens in
the same colors as the menu.

Startup reads its saved preferences first, then starts every download it can
predict - the UI library, the shared components and the game module - before the
capability checks and ESP setup run, so they overlap instead of queueing. Avatar
content resolves asynchronously and optional session metadata runs after the menu
opens. Downloads are shared only within a run, so re-executing the loader always
picks up fresh code.

For repeated executions, set `getgenv().AbysallCache = true` before running the
loader. Modules are then reused from `Abysall/cache` for five minutes (pass a
number of seconds for a different window, up to one day), so a repeat run skips
the module downloads entirely. Entries are size-checked before use and an
interrupted write simply falls back to a normal download.
`getgenv().AbysallCacheBust = true` forces a refresh without disabling the cache;
leaving the flag unset keeps the default of fetching fresh code on every run.

Anonymous usage stats are on by default: Roblox username, executor name, game
name and place ID, and execution count, with no IP address or hardware ID.
**Settings → Send anonymous stats** turns them off; the choice is written to
`Abysall/UserData.json` and applied on the next run. `Components/Analytics.luau`
documents the exact payload.

For the original full compatibility diagnostics, set
`getgenv().AbysallFullChecks = true` before running the loader. These tests include
network and signal checks and can take longer. Set it to `false` for fast startup.

The **Home** page lists every dedicated game module and the Universal fallback,
with features, supported places and module source update dates. Routing, the game
list and the Home changelog all read `Components/GameRegistry.luau`; update its
IDs, features and `Updated` date when changing a game module. Browsing the catalog
does not switch modules.

In DOORS, open **Run** during a match. Both trackers start off by default.

- **Track run** starts a timer at your current room. Set a goal in new rooms
  to see the estimated time left, based on your average pace. The timer pauses
  while spectating. Backtracking counts toward elapsed time, and progress only
  increases when you reach a new highest room. The tab keeps five recent splits
  and your best single-room time. A jump across several rooms counts as one
  combined split. Set interval alerts separately from the goal notification.
- Turn tracking off to freeze the results, or use **Restart at current room**
  to start over. The HUD can be hidden or moved to any corner.
- **Monitor FPS and memory** works independently. It shows FPS, current Roblox
  memory, the observed peak and the change from the first reading. Memory is
  sampled every five seconds when available. Set a GB threshold to get a warning
  and use zero to disable it. A warning repeats only after usage drops at least
  256 MB below the threshold and crosses it again.
- **Capture snapshot** shows the hub's room resource counts on demand. Run
  results and measurements stay local to this session.

In DOORS, the existing entity bypass switches also enable next-door preparation.
Enabled contact bypasses apply immediately to loaded rooms and newly streamed
hitboxes, independently of the ESP/prompt queue. Enable **Bypass Giggle** (or the
relevant entity bypass) to use its protection. Turning a bypass off or unloading restores
the original part properties. Next-door streaming requests run in the background;
they do not generate rooms or entities that the server has not created yet.

DOORS releases hub-owned ESP, connections, workers, path markers and cached
references when their room or source leaves the world. Loaded rooms stay available
for backtracking; room cleanup never deletes game-owned rooms. Repeated room-cycle
tests check that retained resources return to baseline. Total Roblox process RAM
also includes game and engine allocations; a live 3–4-hour RAM comparison has not
been performed. Current hub resource counts are available through
`getgenv().Abysall.RoomResources:GetStats()`.

DOORS **Infinite Items** checks the current `Drops` folder while waiting for a
pickup. A successful unlock alone does not confirm preservation: the server can
still consume the tool, and a missing drop is reported as a failure.
Drop requests run after the current prompt callback dispatch so game callbacks
can read the equipped tool first. The last eight local timing reports are available
in `getgenv().Abysall.InfiniteItems.History`; failures also print a compact F9 trace.
These reports record client events and do not prove the server's processing order.

DOORS Auto Play validates Roblox Instances with `typeof`, cancels its worker on
toggle-off or unload, and restores WalkSpeed separately for each Humanoid.
Waypoint movement rechecks Figure's 60-stud withdrawal distance while walking.
Position Spoof tracks each root joint's original C1, repairs overwritten values,
and restores the captured rig when disabled or when the character changes.
Room cleanup also follows nested ESP targets and reconnects streamed LiveEntities
folders when their rooms return. Moving a protected hitbox between loaded rooms
retains its active protection until that destination leaves or the switch is disabled.

DOORS **Velocity Manipulation** uses **V** to toggle forward movement at the
selected speed. Both methods hold altitude while collisions are disabled;
**Pivot** advances in small steps based on frame time. Fly, hiding, cutscenes and
character death suspend the movement force.

The Linoria menu displays a small cursor in the current accent color while open.
Closing or unloading the menu restores the previous mouse icon and lock state.

**Depth Incremental** (`119101118479978`, universe `10769835283`) includes Auto
Worm Teleport and Worm ESP. It searches recursively for the active target
`WormModel` (configurable in the module), teleports to it when it spawns and
can retarget a newly moved worm. Profiles save under `Abysall/DepthIncremental`;
the module appears in the Home catalog automatically.

**Blox Fruits** (`2753915549`, universe `994732206`) includes Player ESP, a
generic name-filtered ESP, Pumpkin ESP and Halloween Pumpkin Hunt automation.
Auto Collect Pumpkin scans `Workspace.PumpkinHunt`, selects the nearest pumpkin
and clicks its projected screen position; it can either move gradually or blink
at the target. The recovered obfuscated source and limitations are documented in
[Research/BloxFruits.md](Research/BloxFruits.md). Profiles save under
`Abysall/BloxFruits` and the module appears in the Home catalog automatically.

**Steal An Egg** (`107778070777162`) includes Loop WalkSpeed, Instant Prompts,
optional client correction controls and character reset. Settings save separately
under `Abysall/StealAnEgg`; the module appears in the Home catalog automatically.

**Tap Simulator** (`72858262610964`) adapts 26 MIT-licensed feature modules from
[TrustyCoding/slopix-hub](https://github.com/TrustyCoding/slopix-hub/blob/main/games/72858262610964.lua)
to the selected Abysall UI. The menu opens while game data initializes; feature
controls and the saved profile load afterwards. Status and module errors appear
on Home. See [Games/TapSimulator/README.md](Games/TapSimulator/README.md) for coverage
and the pinned source/license details.

**99 Nights in the Forest** detects universe `7326934954`, lobby `79546208627805`
and forest place `126509999114328`. It includes item/NPC ESP, the source's 69
teleport names, campfire/grinder return, small-tree farming, right-click NPC aim
and flight. The lobby shows information and settings; run the loader again in a
forest match. Profiles save under `Abysall/NightsInTheForest`.

**Fake an Egg** detects universe `10769384180` and place `97289366402005`.
It includes auto hatch for slots 1–20, auto rebirth, auto sell pets and auto steal
with 11 rarity choices and return to the player's Collect point. Profiles save
under `Abysall/FakeAnEgg`.

The supplied `cameraman auto farm.lua` is BARRAGE's distribution loader, not the
Cameraman Tower Defense script: it authenticates a key against `barrage.cc`, then
downloads the per-game Luau from `/script/`. Its static inventory (132 functions,
29,603 instructions, 392 strings, the network contract and the key/HWID checks)
is documented in [Research/BarrageLoader.md](Research/BarrageLoader.md). Because
the gameplay code never ships inside that file, the dedicated Cameraman TD module
is maintained independently and its remote names still need in-game verification.

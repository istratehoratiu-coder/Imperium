# Imperium — Godot 4 version

A port of the Unity game in this repository to **Godot 4.5** with **GDScript**: a Risk-style campaign map
of Europe in 264 BC with 6 factions, construction, recruitment, armies, auto-resolved battles and
real-time battles with deployment, orders, drawn paths, walk/run, stamina and an enemy AI.

All text in the game is in Romanian, like the Unity version. All art is drawn in code (placeholder pixel art).

## Running it

1. Install [Godot 4.5](https://godotengine.org/download) (the standard build, not .NET).
2. In the Project Manager choose **Import** and pick `godot/project.godot`.
3. Press **F5**. Choose a faction on the start screen, or start the test battle (Rome vs Carthage).

Command line: `godot --path godot` (add `-- --quick-start` to skip the menu and play Rome,
or `-- --battle-test` for the test battle).

### Controls

Campaign: click an army to select it, then click a highlighted neighbouring province to move
(green), conquer (orange) or attack (red). WASD / right-drag to pan, mouse wheel to zoom, F to centre,
B / R to build / recruit, Esc to go back, Enter to end the turn. In the battle dialog: Enter fights on the
battlefield, Q resolves it instantly, Esc cancels.

Battle: drag your units around the green zone during deployment, then Enter to start. Click a unit to
select it, click an enemy to attack, press and drag on the ground to draw a path, double-click or R to run,
G selects your general (only units inside his yellow circle take new orders), 1/2/3 sets the speed.

## Tests and tools

```sh
godot --headless --path godot -s res://tests/run_tests.gd          # rule tests (economy, building, recruiting, moving, battles)
xvfb-run godot --path godot -s res://tests/screenshots.gd -- --out /tmp/shots   # scripted session with screenshots
godot --headless --path godot -s res://scripts/tools/build_map.gd  # rebuild the map raster after changing regions or coasts
```

## Layout

| Folder | What | Unity original |
| --- | --- | --- |
| `scripts/data` | Unit, building, faction and province definitions (`Resource` classes), the starting data, coastlines | `Scripts/Data`, `Editor/DefaultDataGenerator.cs`, `Editor/CampaignSceneGenerator.cs`, `EuropeGeography.cs` |
| `scripts/campaign` | Campaign rules (`CampaignState`), `CampaignManager`, auto-resolve (`BattleResolver`), map raster, map view, HUD, input | `Scripts/Campaign`, `Scripts/UI/CampaignHUD*.cs` |
| `scripts/battle` | Battle simulation, AI, renderer, HUD and input | `Scripts/Battle`, `Scripts/UI/BattleHUD.cs` |
| `scripts/core` | Pixel canvas for the code-drawn sprites, UI theme and helpers | `Scripts/Core`, `UI/*.uss` |
| `shaders` | Campaign map shader (paints regions from the raster + a palette) | — |
| `data/map_raster.res` | Pre-computed map: region of every pixel, coasts, borders, land neighbours | computed at runtime in Unity |
| `tests` | Headless rule tests and the screenshot script | — |

## Differences from the Unity version

- **2D instead of 3D.** The campaign map is top-down (Unity used a tilted 3D camera with billboards) and the
  battlefield is top-down with upright pixel-art soldiers. Camera rotation (Q/E, right-drag) is gone;
  right-drag pans instead.
- **Map raster is pre-computed.** Growing the regions is slow in GDScript, so `tools/build_map.gd` builds it
  once and saves it. The map is then painted by a shader with a small per-region palette.
- **Start menu.** You can pick any of the 6 factions (Unity always played Rome) and start the test battle.
- **Data lives in code** (`DefaultData.create()`), like the Unity generator; the classes are Resources, so
  they can be saved as `.tres` files and edited in the inspector later.
- The rules, numbers and texts are otherwise the same. As in Unity, AI factions don't take campaign turns yet.

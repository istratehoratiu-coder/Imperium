# Imperium — Godot 4 version

A port of the Unity game in this repository to **Godot 4.5** with **GDScript**: a Risk-style campaign map
of Europe in 264 BC with 6 factions, construction, recruitment, armies, auto-resolved battles and
real-time battles with deployment, orders, drawn paths, walk/run, stamina and an enemy AI.

All text in the game is in Romanian, like the Unity version. All art is drawn in code: a campaign map in the style of an old hand-drawn chart, small model-like towns, a lit meadow battlefield with oaks and pines, and hand-drawn soldier sprites shaded as small figures.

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
The camera pans with WASD, the window edges or right-drag, rotates with Q/E or middle-drag and zooms with
the wheel; click or drag on the minimap (top right) to jump there, right-click it to send the selected unit.

The battlefield is 3D, 440 x 360 units, with randomly generated hills and woods. You only see the enemy
regiments that at least one of yours has a line of sight to: hills block the view and woods hide what is
more than a few rows inside them. Missile troops shoot farther downhill and less far uphill.

**Cohesion.** Besides morale, every regiment has a cohesion (0-100, *Coeziune* in the HUD): how well the men
still act as one body. Marching loosens the ranks, running, wheeling, about-faces, woods, climbing, missile hits
and melee loosen them more; standing still re-forms them, faster near the general and for drilled troops. Each
unit type has a *discipline* that sets how low cohesion can fall and how fast it recovers (legionaries, phalanxes
and royal guards high, Gallic warbands low). Loose ranks fight and defend worse, suffer more from charges and
visibly spread out. In melee the heavier body (front ranks x cohesion, horsemen count more) pushes the lighter
one back, for +5 / -5 morale. When a regiment routs, its cohesion band decides the end: High breaks for a short
while (*Rupt (scurt)*, rallies after 10 s if not pursued), Medium for longer (*Rupt (lung)*, 20 s), Low is
*Spulberat* and flees for good. Rallied regiments come back shaken and in loose order.

Every soldier is a hand-drawn sprite in his faction's kit (Roman scuta and plumed helmets, Gallic long shields and
checked trousers, Macedonian sarissas, Seleucid cataphracts, Egyptian headcloths and khopeshes...). Sprites are
drawn in code (`scripts/battle/soldier_sprites.gd`) as animation sheets: idle, walk, run, attack, block, hit and
death, with a few look variants per regiment. Faction colours are muted to dyed-cloth tones, and the battle
shader smooths each figure's silhouette and lights it from the sun's side so the men read as small figures,
not flat pixel art.

The campaign map is painted by `shaders/campaign_map.gdshader` like an ancient or medieval chart: aged parchment, a
pale watercolour sea with ink coastlines and ripple lines along the shores, little drawn mountains along the great
ranges, tree symbols for forests, stippled desert and a compass rose. Owners are shown as a watercolour wash that
pools towards a region's edge, with a dotted ink border. Towns (`scripts/campaign/map_settlement.gd`) are little walled clusters of houses with terracotta roofs, laid
out differently for every province; capitals have a temple.

## Tests and tools

```sh
godot --headless --path godot -s res://tests/run_tests.gd          # rule tests (economy, building, recruiting, moving, battles)
xvfb-run godot --path godot -s res://tests/screenshots.gd -- --out /tmp/shots   # scripted session with screenshots
godot --headless --path godot -s res://tests/sprite_sheets.gd -- --out /tmp/sheets  # every faction's soldier sheets as PNGs
godot --headless --path godot -s res://scripts/tools/build_map.gd  # rebuild the map raster after changing regions or coasts
```

## Layout

| Folder | What | Unity original |
| --- | --- | --- |
| `scripts/data` | Unit, building, faction and province definitions (`Resource` classes), the starting data, coastlines | `Scripts/Data`, `Editor/DefaultDataGenerator.cs`, `Editor/CampaignSceneGenerator.cs`, `EuropeGeography.cs` |
| `scripts/campaign` | Campaign rules (`CampaignState`), `CampaignManager`, auto-resolve (`BattleResolver`), map raster, map view, HUD, input | `Scripts/Campaign`, `Scripts/UI/CampaignHUD*.cs` |
| `scripts/battle` | Battle simulation, AI, renderer, HUD and input | `Scripts/Battle`, `Scripts/UI/BattleHUD.cs` |
| `scripts/core` | Pixel canvas for the code-drawn sprites, UI theme and helpers | `Scripts/Core`, `UI/*.uss` |
| `shaders` | Campaign map (old-chart style, from the raster + owner palette), battle ground, trees and soldier billboards | — |
| `data/map_raster.res` | Pre-computed map: region of every pixel, coasts, borders, land neighbours | computed at runtime in Unity |
| `tests` | Headless rule tests and the screenshot script | — |

## Differences from the Unity version

- **Campaign map in 2D.** The campaign map is top-down (Unity used a tilted 3D camera with billboards).
  The battlefield is 3D, with hills, woods, line of sight and a minimap, which Unity did not have.
- **Map raster is pre-computed.** Growing the regions is slow in GDScript, so `tools/build_map.gd` builds it
  once and saves it. The map is then painted by a shader with a small per-region palette.
- **Start menu.** You can pick any of the 6 factions (Unity always played Rome) and start the test battle.
- **Data lives in code** (`DefaultData.create()`), like the Unity generator; the classes are Resources, so
  they can be saved as `.tres` files and edited in the inspector later.
- The rules, numbers and texts are otherwise the same. As in Unity, AI factions don't take campaign turns yet.

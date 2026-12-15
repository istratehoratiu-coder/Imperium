using System.Collections.Generic;
using Imperium.Campaign;
using Imperium.Data;
using Imperium.UI;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.InputSystem.UI;
using UnityEngine.Rendering;
using UnityEngine.SceneManagement;
using UnityEngine.UIElements;

namespace Imperium.EditorTools
{
    /// <summary>
    /// Generates the campaign map data and the Campaign scene.
    /// Menu: Imperium > Generate Campaign Scene. Running it again rebuilds the scene from scratch
    /// (map data assets are updated in place, so edits to other assets that reference them survive).
    /// </summary>
    public static class CampaignSceneGenerator
    {
        const string DataRoot = "Assets/_Imperium/Data";
        const string MapPath = DataRoot + "/Campaign/CampaignMap.asset";
        const string MaterialPath = "Assets/_Imperium/Materials/M_MapBase.mat";
        const string UiRoot = "Assets/_Imperium/UI";
        const string PanelSettingsPath = UiRoot + "/ImperiumPanelSettings.asset";
        internal const string ScenePath = "Assets/_Imperium/Scenes/Campaign.unity";

        [MenuItem("Imperium/Generate Campaign Scene")]
        public static void Generate()
        {
            GenerateData();
            GenerateScene();
        }

        // ------------------------------------------------------------------ map data

        /// <summary>Bump when the map layout changes: older maps get regenerated automatically on load.</summary>
        internal const int MapVersion = 2;

        /// <summary>Regenerates the data (units, factions, map) without touching the scene.</summary>
        internal static void GenerateData()
        {
            DefaultDataGenerator.Generate();
            GenerateMap();
            GenerateBaseMaterial();
            GeneratePanelSettings();
            AssetDatabase.SaveAssets();
        }

        /// <summary>
        /// Risk-style Europe in 20 large regions, 264 BC. Positions are (longitude, latitude):
        /// the city where the settlement stands, and the centre the region's territory grows from.
        /// Land neighbours are computed from the drawn map; sea crossings are listed by hand.
        /// </summary>
        static CampaignMapDefinition GenerateMap()
        {
            var rome = Faction("Rome");
            var carthage = Faction("Carthage");
            var gauls = Faction("Gauls");
            var macedonia = Faction("Macedonia");
            var seleucids = Faction("Seleucids");
            var egypt = Faction("Egypt");

            var farm = Building("Farm");
            var market = Building("Market");
            var barracks = Building("Barracks");
            var none = new BuildingDefinition[0];

            var map = DefaultDataGenerator.LoadOrCreate<CampaignMapDefinition>(MapPath);
            map.startYearBC = 264; // start of the First Punic War
            map.provinces = new List<ProvinceDefinition>
            {
                // id, region, city, capital, city lon/lat, centre lon/lat, owner, gold, food, buildings
                Province("italia", "Italia", "Roma", true, 12.5f, 41.9f, 12.3f, 42.8f, rome, 320, 4, new[] { market, farm, barracks }),
                Province("magna_graecia", "Magna Graecia", "Tarentum", false, 17.2f, 40.5f, 16.2f, 40.0f, rome, 220, 4, new[] { farm }),
                Province("cisalpina", "Gallia Cisalpina", "Mediolanum", true, 9.2f, 45.5f, 9.8f, 45.4f, gauls, 180, 5, new[] { farm, barracks }),
                Province("comata", "Gallia Comata", "Alesia", false, 4.5f, 47.5f, 2.0f, 47.3f, gauls, 150, 5, new[] { farm }),
                Province("narbonensis", "Gallia Narbonensis", "Massalia", false, 5.4f, 43.3f, 3.6f, 44.2f, null, 220, 3, new[] { market }),
                Province("britannia", "Britannia", "Camulodunum", false, 0.9f, 51.9f, -1.8f, 52.6f, null, 100, 4, none),
                Province("germania", "Germania", "Mattium", false, 9.3f, 51.2f, 11.0f, 51.8f, null, 100, 4, none),
                Province("hispania", "Hispania", "Gades", false, -6.3f, 36.5f, -4.0f, 40.0f, carthage, 220, 4, new[] { farm }),
                Province("africa", "Africa", "Carthago", true, 10.3f, 36.9f, 9.3f, 34.3f, carthage, 420, 4, new[] { market, farm, barracks }),
                Province("numidia", "Numidia", "Siga", false, -1.1f, 35.1f, 0.5f, 33.8f, null, 150, 3, none),
                Province("sicilia", "Sicilia", "Lilybaeum", false, 12.5f, 37.8f, 14.1f, 37.5f, carthage, 260, 4, new[] { market }),
                Province("sardinia", "Sardinia et Corsica", "Caralis", false, 9.1f, 39.2f, 9.0f, 40.5f, carthage, 120, 3, none),
                Province("illyria", "Illyria", "Scodra", false, 19.5f, 42.1f, 18.0f, 43.3f, null, 120, 3, none),
                Province("macedonia", "Macedonia", "Pella", true, 22.5f, 40.8f, 21.8f, 41.2f, macedonia, 260, 4, new[] { market, farm, barracks }),
                Province("graecia", "Graecia", "Athenae", false, 23.7f, 38.0f, 22.2f, 38.3f, macedonia, 300, 3, new[] { market }),
                Province("thracia", "Thracia", "Seuthopolis", false, 25.3f, 42.6f, 26.3f, 42.2f, null, 130, 3, none),
                Province("dacia", "Dacia", "Sarmizegetusa", false, 23.3f, 45.6f, 25.0f, 46.2f, null, 140, 4, none),
                Province("asia", "Asia Minor", "Sardes", false, 28.0f, 38.5f, 31.5f, 39.0f, seleucids, 300, 4, new[] { farm, market }),
                Province("syria", "Syria", "Antiochia", true, 36.2f, 36.2f, 37.5f, 34.2f, seleucids, 380, 4, new[] { market, farm, barracks }),
                Province("aegyptus", "Aegyptus", "Alexandria", true, 29.9f, 31.2f, 30.5f, 29.8f, egypt, 450, 7, new[] { market, farm, barracks }),
            };

            // Sea crossings (straits and short hops).
            var seaLinks = new[]
            {
                ("sicilia", "magna_graecia"), ("sicilia", "africa"), ("sardinia", "africa"), ("sardinia", "italia"),
                ("britannia", "comata"), ("hispania", "numidia"), ("graecia", "asia"), ("thracia", "asia"),
                ("aegyptus", "syria"),
            };

            // Land neighbours from the drawn map, so what touches on screen is what you can walk to.
            var raster = new CampaignMapRaster(map.provinces.ConvertAll(p => p.regionCenter));
            foreach (var (a, b) in raster.Adjacent) Link(map.provinces[a], map.provinces[b]);
            foreach (var (a, b) in seaLinks) Link(map.Find(a), map.Find(b));

            map.version = MapVersion;
            EditorUtility.SetDirty(map);

            foreach (var p in map.provinces)
            {
                if (raster.RegionPixels[map.provinces.IndexOf(p)].Count == 0)
                    Debug.LogWarning($"[Imperium] Region '{p.id}' has no land on the map; check its centre.");
            }
            Debug.Log($"[Imperium] Europe map generated: {map.provinces.Count} regions, {raster.Adjacent.Count} land borders, {seaLinks.Length} sea crossings.");
            return map;
        }

        static void Link(ProvinceDefinition a, ProvinceDefinition b)
        {
            if (a == null || b == null || a == b) return;
            if (!a.neighbors.Contains(b.id)) a.neighbors.Add(b.id);
            if (!b.neighbors.Contains(a.id)) b.neighbors.Add(a.id);
        }

        static ProvinceDefinition Province(string id, string name, string settlement, bool capital,
            float cityLon, float cityLat, float centreLon, float centreLat,
            FactionDefinition owner, int gold, int food, BuildingDefinition[] buildings)
        {
            return new ProvinceDefinition
            {
                id = id,
                displayName = name,
                settlementName = settlement,
                isCapital = capital,
                mapPosition = new Vector2(cityLon, cityLat),
                regionCenter = new Vector2(centreLon, centreLat),
                startOwner = owner,
                baseGold = gold,
                baseFood = food,
                startingBuildings = new List<BuildingDefinition>(buildings),
                neighbors = new List<string>(),
            };
        }

        static FactionDefinition Faction(string file) =>
            Require(AssetDatabase.LoadAssetAtPath<FactionDefinition>($"{DataRoot}/Factions/{file}.asset"), file);

        static BuildingDefinition Building(string file) =>
            Require(AssetDatabase.LoadAssetAtPath<BuildingDefinition>($"{DataRoot}/Buildings/{file}.asset"), file);

        static T Require<T>(T asset, string name) where T : Object
        {
            if (asset == null) throw new System.Exception($"[Imperium] Missing {typeof(T).Name} '{name}'. Run Imperium > Generate Default Data.");
            return asset;
        }

        // ------------------------------------------------------------------ assets

        static Material GenerateBaseMaterial()
        {
            var mat = AssetDatabase.LoadAssetAtPath<Material>(MaterialPath);
            if (mat == null)
            {
                DefaultDataGenerator.EnsureFolder("Assets/_Imperium/Materials");
                mat = new Material(Shader.Find("Universal Render Pipeline/Lit"));
                AssetDatabase.CreateAsset(mat, MaterialPath);
            }
            mat.SetFloat("_Smoothness", 0.15f);
            EditorUtility.SetDirty(mat);
            return mat;
        }

        static PanelSettings GeneratePanelSettings()
        {
            var ps = DefaultDataGenerator.LoadOrCreate<PanelSettings>(PanelSettingsPath);
            ps.themeStyleSheet = AssetDatabase.LoadAssetAtPath<ThemeStyleSheet>(UiRoot + "/ImperiumTheme.tss");
            ps.scaleMode = PanelScaleMode.ScaleWithScreenSize;
            ps.referenceResolution = new Vector2Int(1920, 1080);
            ps.screenMatchMode = PanelScreenMatchMode.MatchWidthOrHeight;
            ps.match = 0.5f;
            EditorUtility.SetDirty(ps);
            return ps;
        }

        // ------------------------------------------------------------------ scene

        static void GenerateScene()
        {
            var scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);

            // Load assets only after NewScene: opening a scene unloads unused assets,
            // which would turn references loaded earlier into dead (null) objects.
            var db = Require(AssetDatabase.LoadAssetAtPath<GameDatabase>(DataRoot + "/GameDatabase.asset"), "GameDatabase");
            var map = Require(AssetDatabase.LoadAssetAtPath<CampaignMapDefinition>(MapPath), "CampaignMap");
            var material = Require(AssetDatabase.LoadAssetAtPath<Material>(MaterialPath), "M_MapBase");
            var panelSettings = Require(AssetDatabase.LoadAssetAtPath<PanelSettings>(PanelSettingsPath), "PanelSettings");

            RenderSettings.skybox = null;
            RenderSettings.ambientMode = AmbientMode.Flat;
            RenderSettings.ambientLight = new Color(0.46f, 0.47f, 0.5f);

            // Light
            var lightGo = new GameObject("Directional Light");
            var light = lightGo.AddComponent<Light>();
            light.type = LightType.Directional;
            light.color = new Color(1f, 0.96f, 0.88f);
            light.intensity = 1.2f;
            light.shadows = LightShadows.Soft;
            lightGo.transform.rotation = Quaternion.Euler(50f, -35f, 0f);

            // Camera
            var camGo = new GameObject("Main Camera") { tag = "MainCamera" };
            var cam = camGo.AddComponent<Camera>();
            cam.clearFlags = CameraClearFlags.SolidColor;
            cam.backgroundColor = new Color(0.12f, 0.24f, 0.34f);
            cam.fieldOfView = 40f;
            cam.nearClipPlane = 0.3f;
            cam.farClipPlane = 300f;
            camGo.AddComponent<AudioListener>();
            var camController = camGo.AddComponent<CampaignCameraController>();

            // Event system, so UI Toolkit gets its input through the Input System
            var esGo = new GameObject("EventSystem", typeof(EventSystem));
            var module = esGo.AddComponent<InputSystemUIInputModule>();
            module.AssignDefaultActions();

            // Campaign logic + map
            var campaignGo = new GameObject("Campaign");
            var manager = campaignGo.AddComponent<CampaignManager>();
            Set(manager, "database", db);
            Set(manager, "map", map);
            Set(manager, "playerFaction", db.factions.Count > 0 ? db.factions[0] : null);

            var mapView = campaignGo.AddComponent<CampaignMapView>();
            Set(mapView, "manager", manager);
            Set(mapView, "cameraController", camController);
            Set(mapView, "baseMaterial", material);

            // HUD
            var hudGo = new GameObject("HUD");
            var doc = hudGo.AddComponent<UIDocument>();
            doc.panelSettings = panelSettings;
            doc.visualTreeAsset = AssetDatabase.LoadAssetAtPath<VisualTreeAsset>(UiRoot + "/CampaignHUD.uxml");
            var hud = hudGo.AddComponent<CampaignHUD>();
            Set(hud, "manager", manager);
            Set(hud, "mapView", mapView);
            Set(hud, "worldCamera", cam);

            // Input
            var input = campaignGo.AddComponent<CampaignInputController>();
            Set(input, "manager", manager);
            Set(input, "mapView", mapView);
            Set(input, "cameraController", camController);
            Set(input, "hud", hud);
            Set(input, "worldCamera", cam);

            // Opens the Battle scene when the player chooses to fight.
            var launcher = campaignGo.AddComponent<BattleLauncher>();
            Set(launcher, "manager", manager);
            Set(launcher, "hud", hud);
            Set(launcher, "mapView", mapView);
            Set(launcher, "input", input);
            Set(launcher, "campaignCamera", camGo);
            Set(launcher, "campaignLight", lightGo);

            DefaultDataGenerator.EnsureFolder("Assets/_Imperium/Scenes");
            EditorSceneManager.SaveScene(scene, ScenePath);
            BattleSceneGenerator.SetBuildScenes();
            Debug.Log($"[Imperium] Campaign scene generated at {ScenePath} ({map.provinces.Count} provinces).");
        }

        internal static void Set(Object target, string field, Object value)
        {
            var so = new SerializedObject(target);
            var prop = so.FindProperty(field);
            if (prop == null) throw new System.Exception($"[Imperium] {target.GetType().Name} has no serialized field '{field}'.");
            prop.objectReferenceValue = value;
            so.ApplyModifiedPropertiesWithoutUndo();
        }
    }
}

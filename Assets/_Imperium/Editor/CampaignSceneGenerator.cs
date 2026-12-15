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
            if (AssetDatabase.LoadAssetAtPath<GameDatabase>(DataRoot + "/GameDatabase.asset") == null)
                DefaultDataGenerator.Generate();

            GenerateMap();
            GenerateBaseMaterial();
            GeneratePanelSettings();
            AssetDatabase.SaveAssets();

            GenerateScene();
        }

        // ------------------------------------------------------------------ map data

        static CampaignMapDefinition GenerateMap()
        {
            var rome = Faction("Rome");
            var carthage = Faction("Carthage");
            var gauls = Faction("Gauls");

            var farm = Building("Farm");
            var market = Building("Market");
            var barracks = Building("Barracks");

            var map = DefaultDataGenerator.LoadOrCreate<CampaignMapDefinition>(MapPath);
            map.startYearBC = 264; // start of the First Punic War
            map.provinces = new List<ProvinceDefinition>
            {
                // Rome
                Province("latium", "Latium", "Roma", true, 3, 2, rome, 300, 3,
                    new[] { market, farm, barracks }, "etruria", "campania", "sardinia"),
                Province("etruria", "Etruria", "Arretium", false, 1, 5, rome, 150, 4,
                    new[] { farm }, "cisalpina", "latium", "sardinia"),
                Province("campania", "Campania", "Capua", false, 6, -1, rome, 200, 5,
                    new[] { farm }, "latium", "sicilia"),

                // Gauls
                Province("cisalpina", "Gallia Cisalpina", "Mediolanum", true, 0, 9, gauls, 150, 5,
                    new[] { farm, barracks }, "transalpina", "etruria"),
                Province("transalpina", "Gallia Transalpina", "Narbo", false, -6, 8, gauls, 120, 4,
                    new[] { farm }, "cisalpina", "hispania"),

                // Carthage
                Province("africa", "Africa", "Carthago", true, 0, -9, carthage, 400, 4,
                    new[] { market, farm, barracks }, "sardinia", "sicilia", "hispania"),
                Province("sicilia", "Sicilia", "Lilybaeum", false, 6, -6, carthage, 250, 4,
                    new[] { market }, "campania", "africa"),
                Province("sardinia", "Sardinia", "Caralis", false, -3, 0, carthage, 120, 3,
                    new BuildingDefinition[0], "etruria", "latium", "africa"),
                Province("hispania", "Hispania", "Gades", false, -11, 0, carthage, 200, 3,
                    new[] { farm }, "africa", "transalpina"),
            };
            EditorUtility.SetDirty(map);
            return map;
        }

        static ProvinceDefinition Province(string id, string name, string settlement, bool capital, float x, float y,
            FactionDefinition owner, int gold, int food, BuildingDefinition[] buildings, params string[] neighbors)
        {
            return new ProvinceDefinition
            {
                id = id,
                displayName = name,
                settlementName = settlement,
                isCapital = capital,
                mapPosition = new Vector2(x, y),
                startOwner = owner,
                baseGold = gold,
                baseFood = food,
                startingBuildings = new List<BuildingDefinition>(buildings),
                neighbors = new List<string>(neighbors),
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

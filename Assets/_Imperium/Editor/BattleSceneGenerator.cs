using Imperium.Battle;
using Imperium.Data;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.UIElements;

namespace Imperium.EditorTools
{
    /// <summary>
    /// Generates the Battle scene. The campaign loads it additively, so it has no EventSystem of its own
    /// (BattleController creates one when the scene is played on its own as a test battle).
    /// Menu: Imperium > Generate Battle Scene.
    /// </summary>
    public static class BattleSceneGenerator
    {
        const string ScenePath = "Assets/_Imperium/Scenes/Battle.unity";
        const string DatabasePath = "Assets/_Imperium/Data/GameDatabase.asset";
        const string MaterialPath = "Assets/_Imperium/Materials/M_MapBase.mat";
        const string PanelSettingsPath = "Assets/_Imperium/UI/ImperiumPanelSettings.asset";
        const string UxmlPath = "Assets/_Imperium/UI/BattleHUD.uxml";

        [MenuItem("Imperium/Generate Battle Scene")]
        public static void Generate()
        {
            if (!EditorSceneManager.SaveCurrentModifiedScenesIfUserWantsTo()) return;
            var scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);

            // Load assets after NewScene (it unloads unused assets).
            var db = Require(AssetDatabase.LoadAssetAtPath<GameDatabase>(DatabasePath), "GameDatabase");
            var material = Require(AssetDatabase.LoadAssetAtPath<Material>(MaterialPath), "M_MapBase");
            var panelSettings = Require(AssetDatabase.LoadAssetAtPath<PanelSettings>(PanelSettingsPath), "PanelSettings");
            var uxml = Require(AssetDatabase.LoadAssetAtPath<VisualTreeAsset>(UxmlPath), "BattleHUD.uxml");

            RenderSettings.skybox = null;
            RenderSettings.ambientMode = AmbientMode.Flat;
            RenderSettings.ambientLight = new Color(0.5f, 0.5f, 0.52f);

            BattleSceneBuilder.Build(material, panelSettings, uxml, db);

            DefaultDataGenerator.EnsureFolder("Assets/_Imperium/Scenes");
            EditorSceneManager.SaveScene(scene, ScenePath);
            SetBuildScenes();
            Debug.Log($"[Imperium] Battle scene generated at {ScenePath}.");

            // Back to the campaign, which is the scene to press Play in.
            EditorSceneManager.OpenScene(CampaignSceneGenerator.ScenePath);
        }

        /// <summary>Campaign first (the start scene), then Battle.</summary>
        public static void SetBuildScenes()
        {
            EditorBuildSettings.scenes = new[]
            {
                new EditorBuildSettingsScene(CampaignSceneGenerator.ScenePath, true),
                new EditorBuildSettingsScene(ScenePath, true),
            };
        }

        static T Require<T>(T asset, string name) where T : Object
        {
            if (asset == null) throw new System.Exception($"[Imperium] Missing asset: {name}. Run Imperium > Generate Default Data / Generate Campaign Scene first.");
            return asset;
        }
    }
}

using System.Linq;
using Imperium.Battle;
using Imperium.UI;
using UnityEngine;
using UnityEngine.SceneManagement;

namespace Imperium.Campaign
{
    /// <summary>
    /// Opens the Battle scene on top of the campaign (additively) when the player chooses to fight,
    /// hides the campaign while it runs, and hands the outcome back to the CampaignManager.
    /// </summary>
    public class BattleLauncher : MonoBehaviour
    {
        public const string BattleSceneName = "Battle";

        [SerializeField] CampaignManager manager;
        [SerializeField] CampaignHUD hud;
        [SerializeField] CampaignMapView mapView;
        [SerializeField] CampaignInputController input;
        [SerializeField] GameObject campaignCamera;
        [SerializeField] GameObject campaignLight;
        [Header("Used when Battle.unity is not in the build list")]
        [SerializeField] Material battleMaterial;
        [SerializeField] UnityEngine.UIElements.PanelSettings panelSettings;
        [SerializeField] UnityEngine.UIElements.VisualTreeAsset battleHudLayout;

        Scene runtimeScene;

        void OnEnable()
        {
            // Works without scene wiring: anything left empty is found at runtime.
            if (manager == null) manager = FindAnyObjectByType<CampaignManager>();
            if (hud == null) hud = FindAnyObjectByType<CampaignHUD>();
            if (mapView == null) mapView = FindAnyObjectByType<CampaignMapView>();
            if (input == null) input = FindAnyObjectByType<CampaignInputController>();
            if (campaignCamera == null && Camera.main != null) campaignCamera = Camera.main.gameObject;
            if (campaignLight == null)
            {
                var sun = FindObjectsByType<Light>(FindObjectsInactive.Exclude)
                    .FirstOrDefault(l => l.type == LightType.Directional && l.gameObject.scene == gameObject.scene);
                if (sun != null) campaignLight = sun.gameObject;
            }
            if (manager != null) manager.FieldBattleRequested += Launch;
        }

        void OnDisable()
        {
            if (manager != null) manager.FieldBattleRequested -= Launch;
        }

        void Launch(BattleSetup setup)
        {
            var player = manager.State.Player;
            var request = new BattleRequest
            {
                Location = setup.Province.Name,
                DefenderHomeBonus = setup.DefenderHomeBonus,
                Attacker = new BattleSideRequest
                {
                    Faction = setup.Attacker.Owner,
                    GeneralName = setup.Attacker.GeneralName,
                    Units = setup.Attacker.Units.ToList(),
                    IsPlayer = setup.Attacker.Owner == player,
                },
                Defender = new BattleSideRequest
                {
                    Faction = setup.DefenderFaction,
                    GeneralName = setup.Defenders.FirstOrDefault()?.GeneralName,
                    Units = setup.Defenders.SelectMany(d => d.Units).ToList(),
                    IsPlayer = setup.DefenderFaction == player,
                },
            };

            if (!Application.CanStreamedLevelBeLoaded(BattleSceneName) && !ResolveFallbackAssets())
            {
                Debug.LogError("[Battle] Battle scene missing and its assets could not be found; resolving automatically.");
                manager.ApplyFieldBattleOutcome(null);
                return;
            }

            SetCampaignVisible(false);
            BattleSession.Begin(request, OnBattleFinished);

            if (Application.CanStreamedLevelBeLoaded(BattleSceneName))
            {
                var load = SceneManager.LoadSceneAsync(BattleSceneName, LoadSceneMode.Additive);
                load.completed += _ => SceneManager.SetActiveScene(SceneManager.GetSceneByName(BattleSceneName));
            }
            else
            {
                runtimeScene = SceneManager.CreateScene(BattleSceneName + " (runtime)");
                SceneManager.SetActiveScene(runtimeScene);
                BattleSceneBuilder.Build(battleMaterial, panelSettings, battleHudLayout);
            }
        }

        /// <summary>Finds what the runtime-built battle needs: the campaign's own material and panel settings, and the HUD layout.</summary>
        bool ResolveFallbackAssets()
        {
            if (battleMaterial == null && mapView != null) battleMaterial = mapView.BaseMaterial;
            if (panelSettings == null && hud != null) panelSettings = hud.GetComponent<UnityEngine.UIElements.UIDocument>().panelSettings;
#if UNITY_EDITOR
            if (battleHudLayout == null)
                battleHudLayout = UnityEditor.AssetDatabase.LoadAssetAtPath<UnityEngine.UIElements.VisualTreeAsset>("Assets/_Imperium/UI/BattleHUD.uxml");
#endif
            return battleMaterial != null && panelSettings != null && battleHudLayout != null;
        }

        void OnBattleFinished(BattleOutcome outcome)
        {
            var unload = runtimeScene.IsValid()
                ? SceneManager.UnloadSceneAsync(runtimeScene)
                : SceneManager.UnloadSceneAsync(BattleSceneName);
            runtimeScene = default;
            unload.completed += _ =>
            {
                SceneManager.SetActiveScene(gameObject.scene);
                SetCampaignVisible(true);
                manager.ApplyFieldBattleOutcome(outcome);
            };
        }

        void SetCampaignVisible(bool visible)
        {
            hud.SetVisible(visible);
            mapView.SetVisible(visible);
            input.enabled = visible;
            if (campaignCamera != null) campaignCamera.SetActive(visible);
            if (campaignLight != null) campaignLight.SetActive(visible);
        }
    }
}

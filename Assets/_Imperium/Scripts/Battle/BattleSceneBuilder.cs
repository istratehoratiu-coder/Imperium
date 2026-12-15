using Imperium.Data;
using Imperium.UI;
using UnityEngine;
using UnityEngine.UIElements;

namespace Imperium.Battle
{
    /// <summary>
    /// Creates the battle's objects (light, camera, controller, renderer, HUD) in the active scene.
    /// Used by the editor generator to make Battle.unity, and at runtime when that scene doesn't exist.
    /// </summary>
    public static class BattleSceneBuilder
    {
        public static BattleController Build(Material baseMaterial, PanelSettings panelSettings, VisualTreeAsset hudLayout,
            GameDatabase testDatabase = null)
        {
            var lightGo = new GameObject("Directional Light");
            var light = lightGo.AddComponent<Light>();
            light.type = LightType.Directional;
            light.color = new Color(1f, 0.95f, 0.86f);
            light.intensity = 1.2f;
            light.shadows = LightShadows.Soft;
            lightGo.transform.rotation = Quaternion.Euler(55f, -30f, 0f);

            var camGo = new GameObject("Battle Camera") { tag = "MainCamera" };
            var cam = camGo.AddComponent<Camera>();
            cam.clearFlags = CameraClearFlags.SolidColor;
            cam.backgroundColor = new Color(0.55f, 0.68f, 0.8f);
            cam.fieldOfView = 45f;
            cam.nearClipPlane = 0.5f;
            cam.farClipPlane = 600f;
            camGo.AddComponent<AudioListener>();
            var camController = camGo.AddComponent<BattleCameraController>();

            // The HUD and the controller start disabled so all references are set before their Start runs.
            var hudGo = new GameObject("Battle HUD");
            hudGo.SetActive(false);
            var doc = hudGo.AddComponent<UIDocument>();
            doc.panelSettings = panelSettings;
            doc.visualTreeAsset = hudLayout;
            doc.sortingOrder = 10;
            var hud = hudGo.AddComponent<BattleHUD>();
            hud.Configure(cam);

            var battleGo = new GameObject("Battle");
            battleGo.SetActive(false);
            var renderer = battleGo.AddComponent<BattleRenderer>();
            var controller = battleGo.AddComponent<BattleController>();
            controller.Configure(renderer, camController, hud, cam, baseMaterial, testDatabase);

            hudGo.SetActive(true);
            battleGo.SetActive(true);
            return controller;
        }
    }
}

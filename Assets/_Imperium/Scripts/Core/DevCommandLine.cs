#if DEVELOPMENT_BUILD || UNITY_EDITOR
using System;
using System.Collections;
using Imperium.Campaign;
using UnityEngine;

namespace Imperium.Core
{
    /// <summary>
    /// Development-only command line hooks for automated checks of a build, e.g.:
    ///   Imperium.exe -shot C:\temp\shot.png -select latium -endturns 2
    /// Waits for the scene to settle, applies the actions, saves a screenshot and quits.
    /// Not compiled into release builds.
    /// </summary>
    public static class DevCommandLine
    {
        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        static void Init()
        {
            if (Application.isEditor) return;
            string shot = GetArg("-shot");
            if (string.IsNullOrEmpty(shot)) return;

            var go = new GameObject("DevCommandLine");
            UnityEngine.Object.DontDestroyOnLoad(go);
            go.AddComponent<Runner>().StartCoroutine(Run(shot, GetArg("-select"), GetArg("-endturns")));
        }

        static IEnumerator Run(string shotPath, string selectId, string endTurns)
        {
            yield return new WaitForSeconds(1.5f);

            var manager = UnityEngine.Object.FindFirstObjectByType<CampaignManager>();
            if (manager != null)
            {
                if (int.TryParse(endTurns, out int n))
                    for (int i = 0; i < n; i++) manager.EndTurn();
                if (!string.IsNullOrEmpty(selectId))
                    manager.Select(manager.State.Provinces.Find(p => p.Definition.id == selectId));
            }

            yield return new WaitForSeconds(1f);
            ScreenCapture.CaptureScreenshot(shotPath);
            yield return new WaitForSeconds(1f);
            Debug.Log($"[DevCommandLine] Screenshot saved to {shotPath}");
            Application.Quit();
        }

        static string GetArg(string name)
        {
            var args = Environment.GetCommandLineArgs();
            int i = Array.IndexOf(args, name);
            return i >= 0 && i + 1 < args.Length ? args[i + 1] : null;
        }

        class Runner : MonoBehaviour { }
    }
}
#endif

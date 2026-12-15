using System.Linq;
using UnityEditor;
using UnityEditor.Build.Reporting;
using UnityEngine;

namespace Imperium.EditorTools
{
    /// <summary>Menu: Imperium > Build Windows (Development). Output goes to Builds/Windows (git-ignored).</summary>
    public static class BuildTools
    {
        [MenuItem("Imperium/Build Windows (Development)")]
        public static void BuildWindowsDevelopment()
        {
            var options = new BuildPlayerOptions
            {
                scenes = EditorBuildSettings.scenes.Where(s => s.enabled).Select(s => s.path).ToArray(),
                locationPathName = "Builds/Windows/Imperium.exe",
                target = BuildTarget.StandaloneWindows64,
                options = BuildOptions.Development,
            };
            var report = BuildPipeline.BuildPlayer(options);
            Debug.Log($"[Imperium] Build {report.summary.result}: {report.summary.outputPath} " +
                      $"({report.summary.totalErrors} errors, {report.summary.totalTime.TotalSeconds:F0}s)");
            if (Application.isBatchMode && report.summary.result != BuildResult.Succeeded)
                EditorApplication.Exit(1);
        }
    }
}

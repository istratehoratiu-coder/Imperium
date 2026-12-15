using Imperium.Data;
using UnityEditor;
using UnityEngine;

namespace Imperium.EditorTools
{
    /// <summary>
    /// Keeps generated data current without anyone running a menu item: after scripts reload, if the
    /// campaign map is older than the generator's layout, the default data and the map are regenerated
    /// (assets are updated in place, so the Campaign scene's references stay valid).
    /// </summary>
    [InitializeOnLoad]
    static class DataMigration
    {
        const string MapPath = "Assets/_Imperium/Data/Campaign/CampaignMap.asset";

        static DataMigration() => EditorApplication.delayCall += Run;

        static void Run()
        {
            if (EditorApplication.isPlayingOrWillChangePlaymode || EditorApplication.isCompiling || EditorApplication.isUpdating)
            {
                EditorApplication.delayCall += Run; // try again once the editor is idle
                return;
            }

            var map = AssetDatabase.LoadAssetAtPath<CampaignMapDefinition>(MapPath);
            if (map != null && map.version >= CampaignSceneGenerator.MapVersion) return;

            Debug.Log($"[Imperium] Campaign map is version {(map != null ? map.version : 0)}, current is {CampaignSceneGenerator.MapVersion}: regenerating data.");
            try
            {
                CampaignSceneGenerator.GenerateData();
            }
            catch (System.Exception e)
            {
                Debug.LogException(e);
            }
        }
    }
}

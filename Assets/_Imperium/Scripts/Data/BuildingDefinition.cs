using UnityEngine;

namespace Imperium.Data
{
    /// <summary>A building that can be constructed in a province's settlement.</summary>
    [CreateAssetMenu(menuName = "Imperium/Building", fileName = "Building")]
    public class BuildingDefinition : ScriptableObject
    {
        [Header("Identity")]
        public string displayName;
        [TextArea] public string description;

        [Header("Construction")]
        public int cost = 500;
        [Min(1)] public int buildTurns = 2;
        [Tooltip("Must already exist in the province before this can be built (upgrade chain). Null = none.")]
        public BuildingDefinition requires;

        [Header("Effects per turn")]
        public int goldPerTurn;
        public int foodPerTurn;
        [Tooltip("Extra unit recruitment slots per turn in this province.")]
        public int recruitSlots;
    }
}

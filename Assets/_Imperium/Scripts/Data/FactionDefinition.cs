using System.Collections.Generic;
using UnityEngine;

namespace Imperium.Data
{
    /// <summary>A playable / AI faction, e.g. Rome, Carthage or the Gauls.</summary>
    [CreateAssetMenu(menuName = "Imperium/Faction", fileName = "Faction")]
    public class FactionDefinition : ScriptableObject
    {
        public string displayName;
        [TextArea] public string description;
        public Color color = Color.red;

        [Header("Start")]
        public int startingGold = 2000;
        public int startingFood = 0;

        [Header("Army")]
        [Tooltip("Units this faction can recruit (still subject to each unit's required building).")]
        public List<UnitDefinition> roster = new List<UnitDefinition>();
        [Tooltip("Units given to the faction's first army at the start of the campaign.")]
        public List<UnitDefinition> startingArmy = new List<UnitDefinition>();
        [Tooltip("Names given, in order, to the generals of new armies.")]
        public List<string> generalNames = new List<string>();
    }
}

using System.Collections.Generic;
using UnityEngine;

namespace Imperium.Data
{
    /// <summary>Single entry point to all game data. Systems get their definitions from here.</summary>
    [CreateAssetMenu(menuName = "Imperium/Game Database", fileName = "GameDatabase")]
    public class GameDatabase : ScriptableObject
    {
        public List<FactionDefinition> factions = new List<FactionDefinition>();
        public List<UnitDefinition> units = new List<UnitDefinition>();
        public List<BuildingDefinition> buildings = new List<BuildingDefinition>();

        [Header("Economy rules")]
        [Tooltip("Food each unit eats per turn. If food goes negative, armies lose men.")]
        public int foodUpkeepPerUnit = 1;
    }
}

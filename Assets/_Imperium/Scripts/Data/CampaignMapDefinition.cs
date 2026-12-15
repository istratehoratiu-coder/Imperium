using System;
using System.Collections.Generic;
using UnityEngine;

namespace Imperium.Data
{
    /// <summary>Static description of one province on the campaign map.</summary>
    [Serializable]
    public class ProvinceDefinition
    {
        [Tooltip("Unique key, used by neighbour links. Lowercase, no spaces.")]
        public string id;
        public string displayName;
        public string settlementName;
        public bool isCapital;

        [Tooltip("Settlement position: x = longitude (east), y = latitude (north).")]
        public Vector2 mapPosition;

        [Tooltip("Centre the region's territory grows from (longitude, latitude). Usually inland, unlike a coastal city.")]
        public Vector2 regionCenter;

        [Tooltip("Faction that owns it when the campaign starts. Null = independent.")]
        public FactionDefinition startOwner;

        [Header("Economy")]
        public int baseGold = 100;
        public int baseFood = 3;
        [Tooltip("How many base buildings fit in the settlement. Capitals get +2. Upgrades don't use extra slots.")]
        public int buildingSlots = 3;
        public List<BuildingDefinition> startingBuildings = new List<BuildingDefinition>();

        [Tooltip("Ids of provinces an army can move to from here. Links are treated as two-way.")]
        public List<string> neighbors = new List<string>();
    }

    /// <summary>The whole campaign map: provinces, links and the starting date.</summary>
    [CreateAssetMenu(menuName = "Imperium/Campaign Map", fileName = "CampaignMap")]
    public class CampaignMapDefinition : ScriptableObject
    {
        [Tooltip("Year of turn 1, in years BC. Each turn is one year.")]
        public int startYearBC = 264;

        [Tooltip("Layout version; the editor regenerates older maps automatically.")]
        public int version;
        public List<ProvinceDefinition> provinces = new List<ProvinceDefinition>();

        public ProvinceDefinition Find(string id) => provinces.Find(p => p.id == id);

        void OnValidate()
        {
            var ids = new HashSet<string>();
            foreach (var p in provinces)
            {
                if (string.IsNullOrEmpty(p.id)) continue;
                if (!ids.Add(p.id)) Debug.LogWarning($"[CampaignMap] Duplicate province id '{p.id}'.", this);
            }
            foreach (var p in provinces)
                foreach (var n in p.neighbors)
                    if (!ids.Contains(n))
                        Debug.LogWarning($"[CampaignMap] '{p.id}' links to unknown province '{n}'.", this);
        }
    }
}

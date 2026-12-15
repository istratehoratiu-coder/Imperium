using System;
using System.Collections.Generic;
using UnityEngine;

namespace Imperium.Data
{
    /// <summary>Broad unit role, used for the rock-paper-scissors bonuses in auto-battle.</summary>
    public enum UnitClass
    {
        LightInfantry,
        HeavyInfantry,
        Spearmen,
        Missile,
        Cavalry,
    }

    [Serializable]
    public struct ClassBonus
    {
        public UnitClass against;
        [Tooltip("Extra attack applied when fighting units of this class.")]
        public int attackBonus;
    }

    /// <summary>One recruitable unit type (a regiment), e.g. Hastati or Numidian Cavalry.</summary>
    [CreateAssetMenu(menuName = "Imperium/Unit", fileName = "Unit")]
    public class UnitDefinition : ScriptableObject
    {
        [Header("Identity")]
        public string displayName;
        [TextArea] public string description;
        public UnitClass unitClass;
        [Tooltip("Placeholder colour used until we have real art.")]
        public Color color = Color.white;

        [Header("Recruitment")]
        public int recruitCost = 400;
        public int upkeepPerTurn = 100;
        [Tooltip("Building needed in a province to recruit this unit. Null = always available.")]
        public BuildingDefinition requiredBuilding;

        [Header("Combat")]
        [Min(1)] public int men = 120;
        [Tooltip("Hit points of each soldier.")]
        [Min(1)] public int healthPerMan = 10;
        public int attack = 10;
        public int defense = 10;
        [Tooltip("Morale 0-100: when it breaks, the unit routs.")]
        [Range(0, 100)] public int morale = 60;
        [Tooltip("Battlefield movement speed (units per second).")]
        public float speed = 2f;
        [Tooltip("0 = melee only.")]
        public float range = 0f;
        public List<ClassBonus> bonuses = new List<ClassBonus>();

        public int GetAttackBonusAgainst(UnitClass target)
        {
            int total = 0;
            foreach (var b in bonuses)
                if (b.against == target) total += b.attackBonus;
            return total;
        }

        public bool IsRanged => range > 0f;
    }
}

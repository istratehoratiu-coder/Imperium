using System.Collections.Generic;
using System.Linq;
using Imperium.Campaign;
using Imperium.Data;
using UnityEngine;

namespace Imperium.Battle
{
    public enum BattleOrder
    {
        Attack,   // go for the nearest (or chosen) enemy
        Flank,    // swing around to the enemy's side or rear, then charge
        Skirmish, // keep distance: shoot and fall back when enemies come close
        Hold,     // stay put and fight whoever comes (defence bonus)
        MoveTo,   // walk to a point, then hold
    }

    public enum UnitStatus { Ready, Moving, Melee, Routing, Fled, Dead }

    public class BattleSide
    {
        public int Index;
        public string Name;
        public Color Color;
        public bool IsPlayer;
        public bool IsAttacker;
        public float DefenseMultiplier = 1f;
        /// <summary>Direction this side faces at the start (towards the enemy).</summary>
        public Vector2 Forward;
        /// <summary>Z coordinate of this side's map edge, where routing units run to.</summary>
        public float EdgeZ;
        public List<BattleUnit> Units = new List<BattleUnit>();
        public BattleUnit General;
        public bool GeneralDied;

        public bool GeneralAlive => General != null && General.IsActive && General.Status != UnitStatus.Routing;
        public bool Defeated => Units.All(u => !u.IsFighting);
        public int MenAlive => Units.Where(u => u.IsActive && !u.IsGeneral).Sum(u => u.Men);
        public int MenAtStart => Units.Where(u => !u.IsGeneral).Sum(u => u.StartMen);
    }

    /// <summary>One regiment on the battlefield. Position is the centre of its formation, on the ground plane (x, z).</summary>
    public class BattleUnit
    {
        public int Id;
        public BattleSide Side;
        public UnitState Source;      // campaign unit, null for the general's bodyguard
        public UnitDefinition Definition;
        public bool IsGeneral;

        public string Name;
        public UnitClass Class;
        public int MaxMen;
        public int StartMen;
        public int Men;
        public float HealthPerMan;
        public int Attack;
        public int Defense;
        public float BaseMorale;
        public float Morale;
        public float Speed;
        public float Range;
        public int Ammo;
        public float FireCooldown;

        public Vector2 Position;
        public Vector2 Forward = Vector2.up;
        public BattleOrder Order;
        public BattleUnit OrderTarget;
        public Vector2 MovePoint;

        public UnitStatus Status;
        public BattleUnit MeleeOpponent;
        public float DamageTaken;
        public float ChargeTime;
        public float RecentMovement;
        public float LastHitTime = -100f;
        public int FlankSign;
        public bool FlankDone;
        public BattleUnit FlankTarget;
        public bool InCommandRange;
        public bool NearGeneral;

        public int Files;
        public float Spacing;

        // Pace and fatigue
        /// <summary>Player's choice for this order: run instead of walk.</summary>
        public bool Running;
        /// <summary>Whether the unit actually ran during the last step (for charges, drawing and the HUD).</summary>
        public bool IsRunningNow;
        /// <summary>0 (exhausted) to 100 (fresh). Running and fighting drain it, rest restores it.</summary>
        public float Stamina = 100f;
        /// <summary>Waypoints still to walk for a drawn move order; MovePoint is the last one.</summary>
        public readonly List<Vector2> Path = new List<Vector2>();

        public bool CanRun => Stamina >= BattleSimulation.MinStaminaToRun;
        /// <summary>Combat effectiveness from fatigue: 1 when fresh, 0.6 when exhausted.</summary>
        public float FatigueFactor => 0.6f + 0.4f * Stamina / 100f;

        public bool IsCavalry => Class == UnitClass.Cavalry;
        public bool CanShoot => Range > 0f && Ammo > 0;
        public bool IsActive => Status != UnitStatus.Dead && Status != UnitStatus.Fled;
        public bool IsFighting => IsActive && Status != UnitStatus.Routing;

        public int Ranks => Mathf.Max(1, Mathf.CeilToInt(Men / (float)Files));
        public float HalfWidth => Files * Spacing * 0.5f;
        public float HalfDepth => Ranks * Spacing * 0.5f;
        public Vector2 Right => new Vector2(Forward.y, -Forward.x);

        public float BonusAgainst(BattleUnit other) => Definition != null ? Definition.GetAttackBonusAgainst(other.Class) : 0f;
    }
}

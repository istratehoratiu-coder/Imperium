using System.Collections.Generic;
using System.Linq;
using UnityEngine;

namespace Imperium.Campaign
{
    /// <summary>Everything known before a battle: who fights where, and each side's estimated strength.</summary>
    public class BattleSetup
    {
        public ArmyState Attacker;
        public List<ArmyState> Defenders;
        public ProvinceState Province;
        public float AttackerPower;
        public float DefenderPower;
        public bool DefenderHomeBonus;

        public FactionState DefenderFaction => Defenders.Count > 0 ? Defenders[0].Owner : null;
        public float AttackerChance => AttackerPower / Mathf.Max(1f, AttackerPower + DefenderPower);
    }

    public class BattleResult
    {
        public BattleSetup Setup;
        public bool AttackerWon;
        public int AttackerMenBefore, AttackerMenLost;
        public int DefenderMenBefore, DefenderMenLost;
        public bool AttackerDestroyed;
        public readonly List<string> Events = new List<string>();
    }

    /// <summary>
    /// Temporary automatic battle resolution, until the real auto-battle exists.
    /// Strength = men x (attack + defense) x morale factor; a ±15% roll decides the winner,
    /// losses depend on how close the fight was, and the loser retreats (or is destroyed if surrounded).
    /// </summary>
    public static class BattleResolver
    {
        const float HomeBonus = 1.1f;
        const float RandomSpread = 0.15f;

        public static float Power(UnitState u) =>
            u.Men * (u.Definition.attack + u.Definition.defense) * (0.75f + u.Definition.morale / 200f);

        public static float Power(ArmyState army) => army.Units.Sum(Power);

        public static BattleSetup Prepare(CampaignState state, ArmyState attacker, ProvinceState target)
        {
            var defenders = state.EnemyArmiesIn(target, attacker.Owner).ToList();
            bool home = defenders.Count > 0 && target.Owner == defenders[0].Owner;
            float defense = defenders.Sum(Power) * (home ? HomeBonus : 1f);

            return new BattleSetup
            {
                Attacker = attacker,
                Defenders = defenders,
                Province = target,
                AttackerPower = Power(attacker),
                DefenderPower = defense,
                DefenderHomeBonus = home,
            };
        }

        public static BattleResult Resolve(CampaignState state, BattleSetup s)
        {
            var rng = state.Random;
            float a = s.AttackerPower * Roll(rng);
            float d = s.DefenderPower * Roll(rng);

            var r = new BattleResult
            {
                Setup = s,
                AttackerWon = a > d,
                AttackerMenBefore = s.Attacker.TotalMen,
                DefenderMenBefore = s.Defenders.Sum(x => x.TotalMen),
            };

            // Close fights hurt both sides; lopsided ones mostly hurt the loser.
            float closeness = Mathf.Clamp01(Mathf.Min(a, d) / Mathf.Max(Mathf.Max(a, d), 1f));
            float winnerLoss = 0.10f + 0.30f * closeness;
            float loserLoss = 0.45f + 0.35f * (1f - closeness);

            ApplyLosses(state, s.Attacker, r.AttackerWon ? winnerLoss : loserLoss, r.Events);
            foreach (var def in s.Defenders)
                ApplyLosses(state, def, r.AttackerWon ? loserLoss : winnerLoss, r.Events);

            r.AttackerMenLost = r.AttackerMenBefore - (state.Armies.Contains(s.Attacker) ? s.Attacker.TotalMen : 0);
            r.DefenderMenLost = r.DefenderMenBefore - s.Defenders.Where(state.Armies.Contains).Sum(x => x.TotalMen);
            s.Attacker.MovementPoints = 0;

            string defenderName = s.DefenderFaction?.Name ?? "Apărătorii";
            if (r.AttackerWon)
            {
                r.Events.Insert(0, $"{s.Attacker.Owner.Name} a câștigat bătălia de la {s.Province.Name}.");
                foreach (var def in s.Defenders.Where(state.Armies.Contains).ToList())
                    Retreat(state, def, r.Events);

                // The winner takes the field, and the province if it isn't theirs.
                if (state.Armies.Contains(s.Attacker) && !state.HasEnemyArmy(s.Province, s.Attacker.Owner))
                {
                    s.Attacker.Province = s.Province;
                    if (s.Province.Owner != s.Attacker.Owner)
                        state.Conquer(s.Province, s.Attacker.Owner, r.Events);
                }
            }
            else
            {
                r.Events.Insert(0, $"{defenderName} a respins atacul de la {s.Province.Name}.");
            }

            r.AttackerDestroyed = !state.Armies.Contains(s.Attacker);
            return r;
        }

        static float Roll(System.Random rng) => 1f - RandomSpread + (float)rng.NextDouble() * RandomSpread * 2f;

        static void ApplyLosses(CampaignState state, ArmyState army, float fraction, List<string> events)
        {
            foreach (var u in army.Units)
                u.Men -= Mathf.RoundToInt(u.Men * fraction);

            // Units reduced below 10% of their size are broken and disband.
            army.Units.RemoveAll(u => u.Men < u.MaxMen * 0.1f);
            if (army.Units.Count == 0)
            {
                state.RemoveArmy(army);
                events.Add($"Armata lui {army.GeneralName} a fost nimicită.");
            }
        }

        /// <summary>The defeated army falls back to a friendly neighbour without enemies; if there is none it is destroyed.</summary>
        static void Retreat(CampaignState state, ArmyState army, List<string> events)
        {
            var to = army.Province.Neighbors.FirstOrDefault(n => n.Owner == army.Owner && !state.HasEnemyArmy(n, army.Owner));
            if (to == null)
            {
                state.RemoveArmy(army);
                events.Add($"Armata lui {army.GeneralName} a fost încercuită și distrusă.");
                return;
            }
            army.Province = to;
            army.MovementPoints = 0;
            events.Add($"Armata lui {army.GeneralName} s-a retras în {to.Name}.");
        }
    }
}

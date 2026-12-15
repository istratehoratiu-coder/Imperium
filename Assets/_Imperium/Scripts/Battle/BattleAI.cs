using System.Linq;
using Imperium.Data;
using UnityEngine;

namespace Imperium.Battle
{
    /// <summary>
    /// Simple enemy commander: gives each class a sensible order, makes defenders advance once the enemy
    /// is close (or after a while), and keeps the general behind the battle line, out of the fighting.
    /// </summary>
    public class BattleAI
    {
        const float ThinkInterval = 1f;
        const float DefenderAdvanceTime = 90f;

        readonly BattleSimulation sim;
        readonly BattleSide side;
        float timer;

        public BattleAI(BattleSimulation sim, BattleSide side)
        {
            this.sim = sim;
            this.side = side;
        }

        public void AssignInitialOrders()
        {
            foreach (var u in side.Units)
                sim.SetOrder(u, BattleSimulation.DefaultOrder(u, side.IsAttacker));
        }

        public void Update(float dt)
        {
            timer -= dt;
            if (timer > 0f) return;
            timer = ThinkInterval;

            foreach (var u in side.Units.Where(u => u.IsFighting && !u.IsGeneral))
            {
                // Holding infantry goes forward when the enemy gets close, or when waiting has gone on too long.
                if (u.Order == BattleOrder.Hold && u.Class != UnitClass.Missile)
                {
                    var e = sim.NearestEnemy(u);
                    if (e != null && (Vector2.Distance(e.Position, u.Position) < 45f || sim.Time > DefenderAdvanceTime))
                        sim.SetOrder(u, BattleOrder.Attack);
                }
                // Out of ammunition: missile troops join the melee.
                if (u.Order == BattleOrder.Skirmish && u.Range > 0f && u.Ammo == 0)
                    sim.SetOrder(u, BattleOrder.Attack);
            }

            UpdateGeneral();
        }

        void UpdateGeneral()
        {
            var g = side.General;
            if (g == null || !g.IsFighting || g.MeleeOpponent != null) return;

            var line = side.Units.Where(u => u.IsFighting && !u.IsGeneral).ToList();
            if (line.Count == 0)
            {
                sim.SetOrder(g, BattleOrder.Attack); // last stand
                return;
            }

            // Stay behind the centre of our troops; step back if enemies come close.
            var centre = new Vector2(line.Average(u => u.Position.x), line.Average(u => u.Position.y));
            var spot = centre - side.Forward * 30f;
            var threat = sim.NearestEnemy(g, 25f);
            if (threat != null) spot = g.Position + (g.Position - threat.Position).normalized * 20f;

            if (Vector2.Distance(g.Position, spot) > 6f) sim.MoveTo(g, spot);
        }
    }
}

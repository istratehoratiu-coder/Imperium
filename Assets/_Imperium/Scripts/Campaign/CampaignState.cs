using System.Collections.Generic;
using System.Linq;
using Imperium.Data;
using UnityEngine;

namespace Imperium.Campaign
{
    // Runtime state of a campaign. Plain C# (no MonoBehaviours) so it is easy to test and, later, to save/load.

    public class FactionState
    {
        public FactionDefinition Definition { get; }
        public bool IsPlayer { get; }
        public int Gold { get; set; }
        public int Food { get; set; }

        public string Name => Definition.displayName;
        public Color Color => Definition.color;

        public FactionState(FactionDefinition definition, bool isPlayer)
        {
            Definition = definition;
            IsPlayer = isPlayer;
            Gold = definition.startingGold;
            Food = definition.startingFood;
        }
    }

    public class ProvinceState
    {
        public ProvinceDefinition Definition { get; }
        public FactionState Owner { get; set; }
        public List<BuildingDefinition> Buildings { get; }
        public List<ProvinceState> Neighbors { get; } = new List<ProvinceState>();

        public string Name => Definition.displayName;

        public int GoldPerTurn => Definition.baseGold + Buildings.Sum(b => b.goldPerTurn);
        public int FoodPerTurn => Definition.baseFood + Buildings.Sum(b => b.foodPerTurn);

        public ProvinceState(ProvinceDefinition definition)
        {
            Definition = definition;
            Buildings = new List<BuildingDefinition>(definition.startingBuildings.Where(b => b != null));
        }

        public bool IsNeighborOf(ProvinceState other) => Neighbors.Contains(other);
    }

    public struct TurnReport
    {
        public int NewTurn;
        public int PlayerGoldGained;
        public int PlayerFoodGained;
    }

    public class CampaignState
    {
        public int Turn { get; private set; } = 1;
        public List<FactionState> Factions { get; } = new List<FactionState>();
        public List<ProvinceState> Provinces { get; } = new List<ProvinceState>();
        public FactionState Player { get; private set; }

        public static CampaignState Create(GameDatabase db, CampaignMapDefinition map, FactionDefinition playerFaction)
        {
            var state = new CampaignState();

            if (playerFaction == null && db.factions.Count > 0)
                playerFaction = db.factions[0];

            foreach (var def in db.factions)
            {
                var f = new FactionState(def, def == playerFaction);
                state.Factions.Add(f);
                if (f.IsPlayer) state.Player = f;
            }

            var byId = new Dictionary<string, ProvinceState>();
            foreach (var def in map.provinces)
            {
                var p = new ProvinceState(def) { Owner = state.GetFaction(def.startOwner) };
                state.Provinces.Add(p);
                byId[def.id] = p;
            }

            // Resolve links and make them two-way.
            foreach (var p in state.Provinces)
            {
                foreach (var id in p.Definition.neighbors)
                {
                    if (!byId.TryGetValue(id, out var n))
                    {
                        Debug.LogWarning($"[Campaign] Province '{p.Definition.id}' links to unknown province '{id}'.");
                        continue;
                    }
                    if (!p.Neighbors.Contains(n)) p.Neighbors.Add(n);
                    if (!n.Neighbors.Contains(p)) n.Neighbors.Add(p);
                }
            }

            return state;
        }

        public FactionState GetFaction(FactionDefinition def) =>
            def == null ? null : Factions.Find(f => f.Definition == def);

        public IEnumerable<ProvinceState> ProvincesOf(FactionState faction) =>
            Provinces.Where(p => p.Owner == faction);

        public int GoldIncome(FactionState faction) => ProvincesOf(faction).Sum(p => p.GoldPerTurn);
        public int FoodIncome(FactionState faction) => ProvincesOf(faction).Sum(p => p.FoodPerTurn);

        /// <summary>Collects income for every faction and advances to the next turn.</summary>
        public TurnReport EndTurn()
        {
            var report = new TurnReport();
            foreach (var f in Factions)
            {
                int gold = GoldIncome(f);
                int food = FoodIncome(f);
                f.Gold += gold;
                f.Food += food;
                if (f == Player)
                {
                    report.PlayerGoldGained = gold;
                    report.PlayerFoodGained = food;
                }
            }
            Turn++;
            report.NewTurn = Turn;
            return report;
        }
    }
}

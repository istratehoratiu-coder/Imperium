using System.Collections.Generic;
using System.Linq;
using Imperium.Data;
using UnityEngine;

namespace Imperium.Campaign
{
    // Runtime state of a campaign. Plain C# (no MonoBehaviours) so it is easy to test and, later, to save/load.
    // All rules live here; CampaignManager wraps them and notifies the views.

    public class FactionState
    {
        public FactionDefinition Definition { get; }
        public bool IsPlayer { get; }
        public int Gold { get; set; }
        public int Food { get; set; }

        public string Name => Definition.displayName;
        public Color Color => Definition.color;

        int generalsCreated;

        public FactionState(FactionDefinition definition, bool isPlayer)
        {
            Definition = definition;
            IsPlayer = isPlayer;
            Gold = definition.startingGold;
            Food = definition.startingFood;
        }

        public string NextGeneralName()
        {
            var names = Definition.generalNames;
            int i = generalsCreated++;
            if (names == null || names.Count == 0) return $"General {i + 1}";
            int round = i / names.Count;
            return round == 0 ? names[i % names.Count] : $"{names[i % names.Count]} {round + 1}";
        }
    }

    /// <summary>One regiment in an army. Men can drop below the definition's size (losses, starvation).</summary>
    public class UnitState
    {
        public UnitDefinition Definition { get; }
        public int Men { get; set; }
        public int MaxMen => Definition.men;

        public UnitState(UnitDefinition definition)
        {
            Definition = definition;
            Men = definition.men;
        }
    }

    public class ArmyState
    {
        public const int MaxUnits = 12;
        /// <summary>Provinces an army can move per turn. Conquering or attacking ends its movement.</summary>
        /// <summary>Risk-style: one move to a neighbouring region per turn.</summary>
        public const int MaxMovement = 1;

        public int Id { get; }
        public int MovementPoints { get; set; } = MaxMovement;
        public FactionState Owner { get; }
        public ProvinceState Province { get; set; }
        public string GeneralName { get; }
        public List<UnitState> Units { get; } = new List<UnitState>();

        public int TotalMen => Units.Sum(u => u.Men);
        public bool IsFull => Units.Count >= MaxUnits;
        public int GoldUpkeep => Units.Sum(u => u.Definition.upkeepPerTurn);

        public ArmyState(int id, FactionState owner, ProvinceState province, string generalName)
        {
            Id = id;
            Owner = owner;
            Province = province;
            GeneralName = generalName;
        }
    }

    public class ProvinceState
    {
        public ProvinceDefinition Definition { get; }
        public FactionState Owner { get; set; }
        public List<BuildingDefinition> Buildings { get; }
        public List<ProvinceState> Neighbors { get; } = new List<ProvinceState>();

        public BuildingDefinition UnderConstruction { get; internal set; }
        public int ConstructionTurnsLeft { get; internal set; }
        public List<UnitDefinition> RecruitQueue { get; } = new List<UnitDefinition>();

        public string Name => Definition.displayName;
        public int GoldPerTurn => Definition.baseGold + Buildings.Sum(b => b.goldPerTurn);
        public int FoodPerTurn => Definition.baseFood + Buildings.Sum(b => b.foodPerTurn);
        public int BuildingSlots => Definition.buildingSlots + (Definition.isCapital ? 2 : 0);
        public int RecruitSlots => 1 + Buildings.Sum(b => b.recruitSlots);

        public ProvinceState(ProvinceDefinition definition)
        {
            Definition = definition;
            Buildings = new List<BuildingDefinition>(definition.startingBuildings.Where(b => b != null));
        }

        public bool IsNeighborOf(ProvinceState other) => Neighbors.Contains(other);

        /// <summary>True if the building, or an upgrade of it, stands here (a Granary counts as a Farm).</summary>
        public bool HasBuilding(BuildingDefinition building)
        {
            foreach (var b in Buildings)
            {
                int guard = 0;
                for (var c = b; c != null && guard < 16; c = c.requires, guard++)
                    if (c == building) return true;
            }
            return false;
        }
    }

    public class TurnReport
    {
        public int NewTurn;
        public int PlayerGoldGained;
        public int PlayerFoodGained;
        public readonly List<string> PlayerEvents = new List<string>();
    }

    public class CampaignState
    {
        public int Turn { get; private set; } = 1;
        public GameDatabase Database { get; private set; }
        public List<FactionState> Factions { get; } = new List<FactionState>();
        public List<ProvinceState> Provinces { get; } = new List<ProvinceState>();
        public List<ArmyState> Armies { get; } = new List<ArmyState>();
        public FactionState Player { get; private set; }

        int nextArmyId = 1;

        // ------------------------------------------------------------------ setup

        public static CampaignState Create(GameDatabase db, CampaignMapDefinition map, FactionDefinition playerFaction)
        {
            var state = new CampaignState { Database = db };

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

            // Starting armies, in each faction's capital.
            foreach (var f in state.Factions)
            {
                var owned = state.ProvincesOf(f).ToList();
                var home = owned.FirstOrDefault(p => p.Definition.isCapital) ?? owned.FirstOrDefault();
                if (home == null || f.Definition.startingArmy.Count == 0) continue;

                var army = state.CreateArmy(f, home);
                foreach (var u in f.Definition.startingArmy.Where(u => u != null))
                    army.Units.Add(new UnitState(u));
            }

            return state;
        }

        public FactionState GetFaction(FactionDefinition def) =>
            def == null ? null : Factions.Find(f => f.Definition == def);

        public IEnumerable<ProvinceState> ProvincesOf(FactionState faction) => Provinces.Where(p => p.Owner == faction);
        public IEnumerable<ArmyState> ArmiesOf(FactionState faction) => Armies.Where(a => a.Owner == faction);
        public IEnumerable<ArmyState> ArmiesIn(ProvinceState province) => Armies.Where(a => a.Province == province);

        internal System.Random Random { get; } = new System.Random();

        internal ArmyState CreateArmy(FactionState owner, ProvinceState province)
        {
            var army = new ArmyState(nextArmyId++, owner, province, owner.NextGeneralName());
            Armies.Add(army);
            return army;
        }

        internal void RemoveArmy(ArmyState army) => Armies.Remove(army);

        public IEnumerable<ArmyState> EnemyArmiesIn(ProvinceState p, FactionState owner) => ArmiesIn(p).Where(a => a.Owner != owner);
        public bool HasEnemyArmy(ProvinceState p, FactionState owner) => EnemyArmiesIn(p, owner).Any();

        /// <summary>A faction with no provinces and no armies is out of the game.</summary>
        public bool IsEliminated(FactionState f) => !ProvincesOf(f).Any() && !ArmiesOf(f).Any();

        // ------------------------------------------------------------------ movement

        public string CanMove(ArmyState army, ProvinceState target)
        {
            if (army == null || target == null) return "Nimic de mutat";
            if (army.MovementPoints <= 0) return "Armata nu mai are puncte de mișcare tura asta";
            if (!army.Province.IsNeighborOf(target)) return "Provincia nu e vecină";
            return null;
        }

        /// <summary>Moving there means fighting the enemy armies that stand in it.</summary>
        public bool IsAttack(ArmyState army, ProvinceState target) => HasEnemyArmy(target, army.Owner);

        public class MoveResult
        {
            public bool Moved;
            public bool Conquered;
            public readonly List<string> Events = new List<string>();
        }

        /// <summary>Peaceful move (no enemy army in the target). Entering a province you don't own conquers it and ends movement.</summary>
        public MoveResult Move(ArmyState army, ProvinceState target)
        {
            var result = new MoveResult();
            if (CanMove(army, target) != null || IsAttack(army, target)) return result;

            army.Province = target;
            army.MovementPoints--;
            result.Moved = true;

            if (target.Owner != army.Owner)
            {
                Conquer(target, army.Owner, result.Events);
                army.MovementPoints = 0;
                result.Conquered = true;
            }
            return result;
        }

        /// <summary>Hands the province to a new owner. Construction and recruitment in progress are lost.</summary>
        internal void Conquer(ProvinceState p, FactionState newOwner, List<string> events)
        {
            var previous = p.Owner;
            p.Owner = newOwner;
            p.UnderConstruction = null;
            p.ConstructionTurnsLeft = 0;
            p.RecruitQueue.Clear();

            events.Add(previous != null
                ? $"{newOwner.Name} a cucerit {p.Name} de la {previous.Name}."
                : $"{newOwner.Name} a cucerit {p.Name}.");
            if (previous != null && IsEliminated(previous))
                events.Add($"{previous.Name} a fost eliminată din joc!");
        }

        // ------------------------------------------------------------------ merge / split

        /// <summary>Moves units from 'from' into 'into' until it is full. Null on success, otherwise the reason.</summary>
        public string Merge(ArmyState into, ArmyState from)
        {
            if (into == null || from == null || into == from) return "Alege două armate diferite";
            if (into.Owner != from.Owner || into.Province != from.Province) return "Armatele trebuie să fie în aceeași provincie";
            if (into.IsFull) return "Armata e plină";

            while (from.Units.Count > 0 && !into.IsFull)
            {
                into.Units.Add(from.Units[0]);
                from.Units.RemoveAt(0);
            }
            into.MovementPoints = Mathf.Min(into.MovementPoints, from.MovementPoints);
            if (from.Units.Count == 0) RemoveArmy(from);
            return null;
        }

        /// <summary>Moves the given units into a new army (new general) in the same province. Null if nothing valid to split.</summary>
        public ArmyState Split(ArmyState army, ICollection<UnitState> units)
        {
            var moving = army.Units.Where(units.Contains).ToList();
            if (moving.Count == 0 || moving.Count == army.Units.Count) return null;

            var created = CreateArmy(army.Owner, army.Province);
            created.MovementPoints = army.MovementPoints;
            foreach (var u in moving)
            {
                army.Units.Remove(u);
                created.Units.Add(u);
            }
            return created;
        }

        // ------------------------------------------------------------------ economy

        public int GoldIncome(FactionState f) => ProvincesOf(f).Sum(p => p.GoldPerTurn);
        public int GoldUpkeep(FactionState f) => ArmiesOf(f).Sum(a => a.GoldUpkeep);
        public int NetGold(FactionState f) => GoldIncome(f) - GoldUpkeep(f);

        public int FoodIncome(FactionState f) => ProvincesOf(f).Sum(p => p.FoodPerTurn);
        public int FoodUpkeep(FactionState f) => ArmiesOf(f).Sum(a => a.Units.Count) * Database.foodUpkeepPerUnit;
        public int NetFood(FactionState f) => FoodIncome(f) - FoodUpkeep(f);

        // ------------------------------------------------------------------ construction

        /// <summary>Buildings worth showing in the build menu: not built yet, and either a base building or an upgrade of one that stands here.</summary>
        public IEnumerable<BuildingDefinition> BuildOptions(ProvinceState p) =>
            Database.buildings.Where(b => b != null && !p.HasBuilding(b) && (b.requires == null || p.Buildings.Contains(b.requires)));

        /// <summary>Null if allowed, otherwise the reason (shown to the player).</summary>
        public string CanBuild(ProvinceState p, BuildingDefinition b)
        {
            if (p.Owner == null) return "Provincia nu are stăpân";
            if (p.UnderConstruction != null) return "Se construiește deja ceva aici";
            if (p.HasBuilding(b)) return "Există deja";
            if (b.requires != null && !p.Buildings.Contains(b.requires)) return $"Necesită {b.requires.displayName}";
            if (b.requires == null && p.Buildings.Count >= p.BuildingSlots) return "Nu mai sunt sloturi libere";
            if (p.Owner.Gold < b.cost) return "Aur insuficient";
            return null;
        }

        public bool StartConstruction(ProvinceState p, BuildingDefinition b)
        {
            if (CanBuild(p, b) != null) return false;
            p.Owner.Gold -= b.cost;
            p.UnderConstruction = b;
            p.ConstructionTurnsLeft = b.buildTurns;
            return true;
        }

        /// <summary>Stops the current construction and refunds its full cost.</summary>
        public void CancelConstruction(ProvinceState p)
        {
            if (p.UnderConstruction == null) return;
            if (p.Owner != null) p.Owner.Gold += p.UnderConstruction.cost;
            p.UnderConstruction = null;
            p.ConstructionTurnsLeft = 0;
        }

        // ------------------------------------------------------------------ recruitment

        public IEnumerable<UnitDefinition> RecruitOptions(ProvinceState p) =>
            p.Owner == null ? Enumerable.Empty<UnitDefinition>() : p.Owner.Definition.roster.Where(u => u != null);

        public string CanRecruit(ProvinceState p, UnitDefinition u)
        {
            if (p.Owner == null) return "Provincia nu are stăpân";
            if (!p.Owner.Definition.roster.Contains(u)) return "Unitatea nu aparține facțiunii";
            if (u.requiredBuilding != null && !p.HasBuilding(u.requiredBuilding)) return $"Necesită {u.requiredBuilding.displayName}";
            if (p.RecruitQueue.Count >= p.RecruitSlots) return "Toate sloturile de recrutare sunt ocupate";
            if (p.Owner.Gold < u.recruitCost) return "Aur insuficient";
            return null;
        }

        public bool QueueRecruit(ProvinceState p, UnitDefinition u)
        {
            if (CanRecruit(p, u) != null) return false;
            p.Owner.Gold -= u.recruitCost;
            p.RecruitQueue.Add(u);
            return true;
        }

        /// <summary>Removes a queued unit and refunds its cost.</summary>
        public void CancelRecruit(ProvinceState p, int index)
        {
            if (index < 0 || index >= p.RecruitQueue.Count) return;
            if (p.Owner != null) p.Owner.Gold += p.RecruitQueue[index].recruitCost;
            p.RecruitQueue.RemoveAt(index);
        }

        // ------------------------------------------------------------------ turn

        /// <summary>Income and upkeep, then construction and recruitment progress, then the next turn begins.</summary>
        public TurnReport EndTurn()
        {
            var report = new TurnReport();

            foreach (var f in Factions)
            {
                int gold = NetGold(f);
                int food = NetFood(f);
                f.Gold += gold;
                f.Food += food;

                if (f == Player)
                {
                    report.PlayerGoldGained = gold;
                    report.PlayerFoodGained = food;
                }

                if (f.Food < 0)
                {
                    ApplyStarvation(f);
                    f.Food = 0;
                    if (f == Player) report.PlayerEvents.Add("Foamete! Armatele tale au pierdut oameni.");
                }
            }

            foreach (var p in Provinces)
            {
                bool playerOwns = p.Owner != null && p.Owner == Player;

                if (p.UnderConstruction != null && --p.ConstructionTurnsLeft <= 0)
                {
                    var built = p.UnderConstruction;
                    if (built.requires != null) p.Buildings.Remove(built.requires);
                    p.Buildings.Add(built);
                    p.UnderConstruction = null;
                    p.ConstructionTurnsLeft = 0;
                    if (playerOwns) report.PlayerEvents.Add($"{built.displayName} gata în {p.Name}.");
                }

                if (p.RecruitQueue.Count > 0 && p.Owner != null)
                {
                    foreach (var u in p.RecruitQueue) AddRecruit(p, u);
                    if (playerOwns) report.PlayerEvents.Add($"{p.RecruitQueue.Count} unități noi în {p.Name}.");
                    p.RecruitQueue.Clear();
                }
            }

            foreach (var army in Armies) army.MovementPoints = ArmyState.MaxMovement;

            Turn++;
            report.NewTurn = Turn;
            return report;
        }

        /// <summary>A new unit joins the owner's first army in the province that has room, or forms a new army.</summary>
        void AddRecruit(ProvinceState p, UnitDefinition u)
        {
            var army = ArmiesIn(p).FirstOrDefault(a => a.Owner == p.Owner && !a.IsFull) ?? CreateArmy(p.Owner, p);
            army.Units.Add(new UnitState(u));
        }

        /// <summary>Every unit of the faction loses 10% of its full strength; empty units and armies disband.</summary>
        void ApplyStarvation(FactionState f)
        {
            foreach (var army in ArmiesOf(f).ToList())
            {
                foreach (var unit in army.Units)
                    unit.Men -= Mathf.Max(1, Mathf.CeilToInt(unit.MaxMen * 0.1f));
                army.Units.RemoveAll(u => u.Men <= 0);
                if (army.Units.Count == 0) Armies.Remove(army);
            }
        }
    }
}

using System;
using System.Collections.Generic;
using Imperium.Data;
using UnityEngine;

namespace Imperium.Campaign
{
    /// <summary>
    /// Owns the campaign state and is the single place that changes it.
    /// Views (map, HUD) listen to its events and never modify the state directly.
    /// </summary>
    [DefaultExecutionOrder(-100)]
    public class CampaignManager : MonoBehaviour
    {
        [SerializeField] GameDatabase database;
        [SerializeField] CampaignMapDefinition map;
        [SerializeField] FactionDefinition playerFaction;

        public CampaignState State { get; private set; }
        public CampaignMapDefinition Map => map;
        public ProvinceState Selected { get; private set; }
        /// <summary>Selected army, if any. When set, Selected is the province it stands in.</summary>
        public ArmyState SelectedArmy { get; private set; }
        /// <summary>An attack waiting for the player to confirm or cancel.</summary>
        public BattleSetup PendingBattle { get; private set; }

        /// <summary>Anything in the state changed (income, owners, buildings...).</summary>
        public event Action StateChanged;
        public event Action<ProvinceState> SelectionChanged;
        public event Action<TurnReport> TurnEnded;
        public event Action<BattleSetup> BattlePending;
        public event Action<BattleResult> BattleResolved;
        /// <summary>Notable things that happened outside of turn end (e.g. a conquest), for the HUD to show.</summary>
        public event Action<IReadOnlyList<string>> EventsHappened;

        void Awake()
        {
            if (database == null || map == null)
            {
                Debug.LogError("[Campaign] CampaignManager needs a GameDatabase and a CampaignMapDefinition.", this);
                enabled = false;
                return;
            }
            State = CampaignState.Create(database, map, playerFaction);
        }

        /// <summary>Selects a province (or nothing) and clears any army selection.</summary>
        public void Select(ProvinceState province)
        {
            if (province == Selected && SelectedArmy == null) return;
            Selected = province;
            SelectedArmy = null;
            SelectionChanged?.Invoke(province);
        }

        /// <summary>Selects an army and its province. Null clears the army but keeps the province.</summary>
        public void SelectArmy(ArmyState army)
        {
            if (army == SelectedArmy) return;
            SelectedArmy = army;
            if (army != null) Selected = army.Province;
            SelectionChanged?.Invoke(Selected);
        }

        public void EndTurn()
        {
            if (PendingBattle != null) return;
            var report = State.EndTurn();
            if (SelectedArmy != null && !State.Armies.Contains(SelectedArmy)) SelectedArmy = null;
            TurnEnded?.Invoke(report);
            StateChanged?.Invoke();
        }

        // ------------------------------------------------------------------ armies

        public bool IsPlayerArmy(ArmyState army) => army != null && army.Owner == State.Player;

        /// <summary>Null if the selected army can move (or attack) into the target, otherwise the reason.</summary>
        public string CanMoveSelectedTo(ProvinceState target)
        {
            if (!IsPlayerArmy(SelectedArmy)) return "Selectează una din armatele tale";
            return State.CanMove(SelectedArmy, target);
        }

        /// <summary>Moves the selected army. If enemies stand there, the battle is prepared and waits for confirmation.</summary>
        public string MoveSelectedArmy(ProvinceState target)
        {
            var reason = CanMoveSelectedTo(target);
            if (reason != null) return reason;

            var army = SelectedArmy;
            if (State.IsAttack(army, target))
            {
                PendingBattle = BattleResolver.Prepare(State, army, target);
                BattlePending?.Invoke(PendingBattle);
                return null;
            }

            var result = State.Move(army, target);
            Selected = army.Province;
            SelectionChanged?.Invoke(Selected);
            if (result.Events.Count > 0) EventsHappened?.Invoke(result.Events);
            StateChanged?.Invoke();
            return null;
        }

        /// <summary>Quick resolution of the pending battle (no battlefield).</summary>
        public void ResolvePendingBattle()
        {
            if (PendingBattle == null || BattleInProgress) return;
            var setup = PendingBattle;
            PendingBattle = null;
            FinishBattle(BattleResolver.Resolve(State, setup));
        }

        /// <summary>True while the Battle scene is open for the pending battle.</summary>
        public bool BattleInProgress { get; private set; }

        /// <summary>Raised to open the Battle scene; BattleLauncher handles it and later calls ApplyFieldBattleOutcome.</summary>
        public event Action<BattleSetup> FieldBattleRequested;

        void Start()
        {
            // The launcher wires itself up, so older Campaign scenes work without regenerating them.
            if (FindAnyObjectByType<BattleLauncher>() == null) gameObject.AddComponent<BattleLauncher>();
        }

        public void FightPendingBattle()
        {
            if (PendingBattle == null || BattleInProgress) return;
            if (FieldBattleRequested == null)
            {
                Debug.LogWarning("[Campaign] No BattleLauncher in the scene; resolving the battle automatically.");
                ResolvePendingBattle();
                return;
            }
            BattleInProgress = true;
            FieldBattleRequested.Invoke(PendingBattle);
        }

        /// <summary>Applies the fought battle's result; a null outcome means the battle couldn't run, so it is quick-resolved.</summary>
        public void ApplyFieldBattleOutcome(Imperium.Battle.BattleOutcome outcome)
        {
            if (PendingBattle == null) return;
            if (outcome == null)
            {
                BattleInProgress = false;
                ResolvePendingBattle();
                return;
            }
            var setup = PendingBattle;
            PendingBattle = null;
            BattleInProgress = false;
            FinishBattle(BattleResolver.ApplyOutcome(State, setup, outcome));
        }

        void FinishBattle(BattleResult result)
        {
            if (SelectedArmy != null && !State.Armies.Contains(SelectedArmy)) SelectedArmy = null;
            if (SelectedArmy != null) Selected = SelectedArmy.Province;

            BattleResolved?.Invoke(result);
            SelectionChanged?.Invoke(Selected);
            StateChanged?.Invoke();
        }

        public void CancelPendingBattle()
        {
            if (!BattleInProgress) PendingBattle = null;
        }

        public string MergeArmies(ArmyState into, ArmyState from)
        {
            if (!IsPlayerArmy(into) || !IsPlayerArmy(from)) return "Poți uni doar armatele tale";
            var reason = State.Merge(into, from);
            if (reason != null) return reason;
            if (!State.Armies.Contains(from) && SelectedArmy == from) SelectedArmy = into;
            SelectionChanged?.Invoke(Selected);
            StateChanged?.Invoke();
            return null;
        }

        public ArmyState SplitArmy(ArmyState army, ICollection<UnitState> units)
        {
            if (!IsPlayerArmy(army)) return null;
            var created = State.Split(army, units);
            if (created != null) StateChanged?.Invoke();
            return created;
        }

        // ------------------------------------------------------------------ player commands
        // Each returns null on success, or the reason it was refused.

        public string TryBuild(ProvinceState p, BuildingDefinition b)
        {
            if (!IsPlayerProvince(p)) return "Nu e provincia ta";
            var reason = State.CanBuild(p, b);
            if (reason == null && State.StartConstruction(p, b)) StateChanged?.Invoke();
            return reason;
        }

        public void CancelConstruction(ProvinceState p)
        {
            if (!IsPlayerProvince(p)) return;
            State.CancelConstruction(p);
            StateChanged?.Invoke();
        }

        public string TryRecruit(ProvinceState p, UnitDefinition u)
        {
            if (!IsPlayerProvince(p)) return "Nu e provincia ta";
            var reason = State.CanRecruit(p, u);
            if (reason == null && State.QueueRecruit(p, u)) StateChanged?.Invoke();
            return reason;
        }

        public void CancelRecruit(ProvinceState p, int index)
        {
            if (!IsPlayerProvince(p)) return;
            State.CancelRecruit(p, index);
            StateChanged?.Invoke();
        }

        public bool IsPlayerProvince(ProvinceState p) => p != null && p.Owner != null && p.Owner == State.Player;

        public string FormatYear(int turn)
        {
            int yearBC = map.startYearBC - (turn - 1);
            return yearBC > 0 ? $"{yearBC} î.Hr." : $"{1 - yearBC} d.Hr.";
        }

        public static Color OwnerColor(FactionState owner) => owner?.Color ?? new Color(0.55f, 0.55f, 0.55f);
        public static string OwnerName(FactionState owner) => owner?.Name ?? "Independenți";
    }
}

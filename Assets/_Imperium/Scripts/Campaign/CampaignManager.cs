using System;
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

        /// <summary>Anything in the state changed (income, owners, buildings...).</summary>
        public event Action StateChanged;
        public event Action<ProvinceState> SelectionChanged;
        public event Action<TurnReport> TurnEnded;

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

        public void Select(ProvinceState province)
        {
            if (province == Selected) return;
            Selected = province;
            SelectionChanged?.Invoke(province);
        }

        public void EndTurn()
        {
            var report = State.EndTurn();
            TurnEnded?.Invoke(report);
            StateChanged?.Invoke();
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

using System;
using System.Collections.Generic;
using Imperium.Campaign;

namespace Imperium.Battle
{
    // Hand-off between the campaign and the Battle scene.
    // The campaign fills a BattleRequest, loads the scene, and gets a BattleOutcome back through the callback.
    // The battle never edits campaign state directly: it reports survivors and the campaign applies them.

    public class BattleSideRequest
    {
        public FactionState Faction;
        public string GeneralName;
        public List<UnitState> Units = new List<UnitState>();
        public bool IsPlayer;
    }

    public class BattleRequest
    {
        public string Location;
        public BattleSideRequest Attacker;
        public BattleSideRequest Defender;
        public bool DefenderHomeBonus;
    }

    public class BattleOutcome
    {
        public bool AttackerWon;
        public bool PlayerRetreated;
        /// <summary>Men left in each campaign unit. Units missing from the map were wiped out.</summary>
        public readonly Dictionary<UnitState, int> Survivors = new Dictionary<UnitState, int>();
    }

    public static class BattleSession
    {
        public static BattleRequest Request { get; private set; }
        static Action<BattleOutcome> onFinished;

        /// <summary>True when the Battle scene was opened from the campaign (false when played on its own for testing).</summary>
        public static bool IsActive => Request != null;

        public static void Begin(BattleRequest request, Action<BattleOutcome> finished)
        {
            Request = request;
            onFinished = finished;
        }

        public static void Finish(BattleOutcome outcome)
        {
            var callback = onFinished;
            Request = null;
            onFinished = null;
            callback?.Invoke(outcome);
        }
    }
}

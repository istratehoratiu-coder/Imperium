using System.Linq;
using Imperium.Campaign;
using UnityEngine;
using UnityEngine.UIElements;

namespace Imperium.UI
{
    // Battle dialog: confirmation before an attack, then the result.
    public partial class CampaignHUD
    {
        enum ModalKind { None, BattlePrompt, BattleResult }

        VisualElement modalOverlay, modal;
        ModalKind modalKind;

        public bool IsModalOpen => modalKind != ModalKind.None;

        void SetupModal()
        {
            modalOverlay = root.Q("modal-overlay");
            modal = root.Q("modal");
        }

        /// <summary>Enter: fight the battle on the field (prompt), or close the result.</summary>
        public void ConfirmModal()
        {
            if (modalKind == ModalKind.BattlePrompt)
            {
                HideModal();
                manager.FightPendingBattle(); // the result dialog follows when the battle ends
            }
            else HideModal();
        }

        /// <summary>Q: resolve the battle instantly from the two strengths.</summary>
        public void QuickResolveModal()
        {
            if (modalKind == ModalKind.BattlePrompt) manager.ResolvePendingBattle();
        }

        /// <summary>Esc: cancel the attack, or close the result.</summary>
        public void CancelModal()
        {
            if (modalKind == ModalKind.BattlePrompt) manager.CancelPendingBattle();
            HideModal();
        }

        void HideModal()
        {
            modalKind = ModalKind.None;
            modalOverlay.AddToClassList("hidden");
            modal.Clear();
        }

        void OpenModal(ModalKind kind)
        {
            modalKind = kind;
            modal.Clear();
            modalOverlay.RemoveFromClassList("hidden");
        }

        // ------------------------------------------------------------------ before the battle

        void ShowBattlePrompt(BattleSetup s)
        {
            if (s == null) return;
            OpenModal(ModalKind.BattlePrompt);

            modal.Add(MakeLabel($"Bătălia de la {s.Province.Name}", "modal__title"));

            var sides = new VisualElement();
            sides.AddToClassList("battle-sides");
            sides.Add(MakeSide(s.Attacker.Owner, "Atacator",
                $"General: {s.Attacker.GeneralName}",
                $"{s.Attacker.Units.Count} unități · {s.Attacker.TotalMen} oameni",
                $"Putere: {s.AttackerPower:N0}"));
            sides.Add(MakeLabel("vs", "battle-vs"));
            sides.Add(MakeSide(s.DefenderFaction, "Apărător",
                $"General: {string.Join(", ", s.Defenders.Select(d => d.GeneralName))}",
                $"{s.Defenders.Sum(d => d.Units.Count)} unități · {s.Defenders.Sum(d => d.TotalMen)} oameni",
                $"Putere: {s.DefenderPower:N0}" + (s.DefenderHomeBonus ? "  (+10% pe teritoriul propriu)" : "")));
            modal.Add(sides);

            modal.Add(MakeLabel($"Șanse estimate: {DescribeOdds(s.AttackerChance)} ({s.AttackerChance:P0})", "odds"));
            modal.Add(MakeLabel("Luptă pe câmpul de bătălie, sau rezolvă rapid din puterea armatelor. Câștigătorul ia câmpul; învinsul se retrage sau, încercuit, e distrus.", "line", "line--muted"));

            var buttons = new VisualElement();
            buttons.AddToClassList("modal__buttons");
            buttons.Add(MakeButton("Luptă (Enter)", ConfirmModal, "button"));
            buttons.Add(MakeButton("Rezolvă rapid (Q)", QuickResolveModal, "button", "button--secondary"));
            buttons.Add(MakeButton("Anulează (Esc)", CancelModal, "button", "button--secondary"));
            modal.Add(buttons);
        }

        static string DescribeOdds(float chance) => chance switch
        {
            >= 0.65f => "Foarte favorabile",
            >= 0.55f => "Favorabile",
            >= 0.45f => "Echilibrate",
            >= 0.35f => "Nefavorabile",
            _ => "Foarte nefavorabile",
        };

        // ------------------------------------------------------------------ after the battle

        void ShowBattleResult(BattleResult r)
        {
            OpenModal(ModalKind.BattleResult);
            var s = r.Setup;
            var player = manager.State.Player;
            bool playerAttacked = s.Attacker.Owner == player;
            bool playerWon = playerAttacked ? r.AttackerWon : !r.AttackerWon;

            var title = MakeLabel(playerWon ? "Victorie!" : "Înfrângere", "modal__title");
            title.AddToClassList(playerWon ? "modal__title--victory" : "modal__title--defeat");
            modal.Add(title);

            var sides = new VisualElement();
            sides.AddToClassList("battle-sides");
            sides.Add(MakeSide(s.Attacker.Owner, "Atacator",
                $"Pierderi: {r.AttackerMenLost} din {r.AttackerMenBefore} oameni",
                r.AttackerDestroyed ? "Armata a fost nimicită" : $"Rămași: {r.AttackerMenBefore - r.AttackerMenLost}"));
            sides.Add(MakeLabel("vs", "battle-vs"));
            sides.Add(MakeSide(s.DefenderFaction, "Apărător",
                $"Pierderi: {r.DefenderMenLost} din {r.DefenderMenBefore} oameni",
                $"Rămași: {r.DefenderMenBefore - r.DefenderMenLost}"));
            modal.Add(sides);

            foreach (var e in r.Events) modal.Add(MakeLabel(e, "line"));

            var buttons = new VisualElement();
            buttons.AddToClassList("modal__buttons");
            buttons.Add(MakeButton("Continuă (Enter)", HideModal, "button"));
            modal.Add(buttons);
        }

        static VisualElement MakeSide(FactionState faction, string role, params string[] lines)
        {
            var side = new VisualElement();
            side.AddToClassList("battle-side");
            side.style.borderTopColor = CampaignManager.OwnerColor(faction);
            side.Add(MakeLabel($"{CampaignManager.OwnerName(faction)} — {role}", "battle-side__faction"));
            foreach (var l in lines) side.Add(MakeLabel(l, "line"));
            return side;
        }
    }
}

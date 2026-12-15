using System.Collections.Generic;
using System.Linq;
using Imperium.Campaign;
using Imperium.Data;
using UnityEngine.UIElements;

namespace Imperium.UI
{
    // Army panel: details of the selected army, unit selection for splitting, merge buttons.
    public partial class CampaignHUD
    {
        VisualElement armyPanel, armySwatch, armyContent;
        Label armyTitle;

        /// <summary>Units picked for "split" in the selected army. Cleared when another army is selected.</summary>
        readonly HashSet<UnitState> splitSelection = new HashSet<UnitState>();
        ArmyState splitSelectionOwner;

        void SetupArmyPanel()
        {
            armyPanel = root.Q("army-panel");
            armySwatch = root.Q("army-swatch");
            armyTitle = root.Q<Label>("army-title");
            armyContent = root.Q("army-content");
            var close = root.Q<Button>("army-close");
            close.focusable = false;
            close.clicked += () => manager.SelectArmy(null);
        }

        void RefreshArmyPanel()
        {
            var army = manager.SelectedArmy;
            armyPanel.EnableInClassList("hidden", army == null);
            if (army == null) return;

            if (splitSelectionOwner != army)
            {
                splitSelection.Clear();
                splitSelectionOwner = army;
            }
            splitSelection.RemoveWhere(u => !army.Units.Contains(u));

            var state = manager.State;
            bool mine = manager.IsPlayerArmy(army);

            armySwatch.style.backgroundColor = CampaignManager.OwnerColor(army.Owner);
            armyTitle.text = army.GeneralName;

            var c = armyContent;
            c.Clear();
            c.Add(MakeLabel($"{CampaignManager.OwnerName(army.Owner)}  ·  în {army.Province.Name}", "line"));
            c.Add(MakeLabel($"{army.Units.Count}/{ArmyState.MaxUnits} unități  ·  {army.TotalMen} oameni  ·  putere ~{BattleResolver.Power(army):N0}", "line"));

            if (mine)
            {
                c.Add(MakeLabel($"Mișcare: {army.MovementPoints}/{ArmyState.MaxMovement}", "line"));
                c.Add(MakeLabel($"Întreținere: {army.GoldUpkeep} aur, {army.Units.Count * state.Database.foodUpkeepPerUnit} hrană / tură", "line"));
                c.Add(MakeLabel(army.MovementPoints > 0
                    ? "Click pe o provincie vecină evidențiată: verde = mutare, portocaliu = cucerire (oprește armata), roșu = atac."
                    : "Armata nu se mai poate mișca tura asta.", "hint"));
            }

            c.Add(MakeLabel(mine ? "Unități (click pentru a le alege la separare)" : "Unități", "section"));
            foreach (var unit in army.Units)
            {
                var row = new VisualElement();
                row.AddToClassList("unit-row");
                row.Add(MakeLabel(unit.Definition.displayName, "unit-row__name"));
                row.Add(MakeLabel(unit.Definition.unitClass.DisplayName(), "unit-row__info"));
                row.Add(MakeLabel($"{unit.Men}/{unit.MaxMen}", "unit-row__info"));

                if (mine)
                {
                    row.AddToClassList("unit-row--clickable");
                    row.EnableInClassList("unit-row--selected", splitSelection.Contains(unit));
                    var u = unit;
                    row.RegisterCallback<ClickEvent>(_ =>
                    {
                        if (!splitSelection.Remove(u)) splitSelection.Add(u);
                        RefreshArmyPanel();
                    });
                }
                c.Add(row);
            }

            if (!mine) return;

            var buttons = new VisualElement();
            buttons.AddToClassList("button-column");

            int picked = splitSelection.Count;
            if (picked > 0 && picked < army.Units.Count)
            {
                buttons.Add(MakeButton($"Separă {picked} unități într-o armată nouă", () =>
                {
                    var created = manager.SplitArmy(army, splitSelection.ToList());
                    splitSelection.Clear();
                    if (created != null) manager.SelectArmy(created);
                }, "button"));
            }
            else if (army.Units.Count > 1)
            {
                c.Add(MakeLabel("Alege unități (nu pe toate) ca să le separi într-o armată nouă.", "line", "line--muted"));
            }

            foreach (var other in state.ArmiesIn(army.Province).Where(a => a != army && a.Owner == army.Owner))
            {
                var o = other;
                buttons.Add(MakeButton($"Adu aici unitățile lui {o.GeneralName}", () => manager.MergeArmies(army, o), "button", "button--secondary"));
            }

            if (buttons.childCount > 0) c.Add(buttons);
        }
    }
}

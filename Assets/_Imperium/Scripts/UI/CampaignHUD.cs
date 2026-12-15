using System.Collections.Generic;
using System.Linq;
using Imperium.Campaign;
using Imperium.Data;
using UnityEngine;
using UnityEngine.UIElements;

namespace Imperium.UI
{
    /// <summary>
    /// Campaign screen UI (UI Toolkit): resources bar, province panel, build / recruit panel,
    /// end-turn button and labels over the map. Static layout lives in CampaignHUD.uxml; lists are built here.
    /// </summary>
    [RequireComponent(typeof(UIDocument))]
    public partial class CampaignHUD : MonoBehaviour
    {
        enum ActionMode { None, Build, Recruit }

        [SerializeField] CampaignManager manager;
        [SerializeField] CampaignMapView mapView;
        [SerializeField] Camera worldCamera;
        [Tooltip("Seconds the end-of-turn message stays on screen.")]
        [SerializeField] float toastSeconds = 4f;

        VisualElement root;

        VisualElement factionSwatch;
        Label factionName, goldValue, goldIncome, foodValue, foodIncome, economyDetail, turnLabel, toast;

        VisualElement provincePanel, provinceSwatch, provinceContent;
        Label provinceName, selectionHint;

        VisualElement actionPanel;
        Label actionTitle, actionSubtitle;
        ScrollView actionList;
        ActionMode actionMode;

        VisualElement labelsLayer;
        readonly Dictionary<ProvinceState, VisualElement> mapLabels = new Dictionary<ProvinceState, VisualElement>();
        readonly Dictionary<ProvinceState, Label> mapBadges = new Dictionary<ProvinceState, Label>();

        IVisualElementScheduledItem toastHide;

        // Start (not OnEnable): by then UIDocument has built its tree and the manager has its state.
        void Start()
        {
            root = GetComponent<UIDocument>().rootVisualElement;
            root.pickingMode = PickingMode.Ignore;

            factionSwatch = root.Q("faction-swatch");
            factionName = root.Q<Label>("faction-name");
            goldValue = root.Q<Label>("gold-value");
            goldIncome = root.Q<Label>("gold-income");
            foodValue = root.Q<Label>("food-value");
            foodIncome = root.Q<Label>("food-income");
            economyDetail = root.Q<Label>("economy-detail");
            turnLabel = root.Q<Label>("turn-label");
            toast = root.Q<Label>("toast");

            provincePanel = root.Q("province-panel");
            provinceSwatch = root.Q("province-swatch");
            provinceName = root.Q<Label>("province-name");
            provinceContent = root.Q("province-content");
            selectionHint = root.Q<Label>("selection-hint");

            actionPanel = root.Q("action-panel");
            actionTitle = root.Q<Label>("action-title");
            actionSubtitle = root.Q<Label>("action-subtitle");
            actionList = root.Q<ScrollView>("action-list");
            var close = root.Q<Button>("action-close");
            close.focusable = false;
            close.clicked += CloseActionPanel;

            labelsLayer = root.Q("labels-layer");
            SetupArmyPanel();
            SetupModal();

            var endTurn = root.Q<Button>("end-turn");
            endTurn.focusable = false; // so Enter never triggers it twice together with the keyboard shortcut
            endTurn.clicked += manager.EndTurn;

            manager.StateChanged += Refresh;
            manager.SelectionChanged += OnSelectionChanged;
            manager.TurnEnded += ShowTurnToast;
            manager.BattlePending += ShowBattlePrompt;
            manager.BattleResolved += ShowBattleResult;
            manager.EventsHappened += ShowEvents;

            CreateMapLabels();
            Refresh();
        }

        void OnDestroy()
        {
            if (manager == null) return;
            manager.StateChanged -= Refresh;
            manager.SelectionChanged -= OnSelectionChanged;
            manager.TurnEnded -= ShowTurnToast;
            manager.BattlePending -= ShowBattlePrompt;
            manager.BattleResolved -= ShowBattleResult;
            manager.EventsHappened -= ShowEvents;
        }

        // ------------------------------------------------------------------ public API (used by input)

        /// <summary>True if the screen position (Input System coordinates, origin bottom-left) is over an interactive UI element.</summary>
        public bool IsPointerOverUI(Vector2 screenPosition)
        {
            var panel = root?.panel;
            if (panel == null) return false;
            var flipped = new Vector2(screenPosition.x, Screen.height - screenPosition.y);
            return panel.Pick(RuntimePanelUtils.ScreenToPanel(panel, flipped)) != null;
        }

        /// <summary>Hides the whole campaign UI (while a battle is open) without rebuilding it.</summary>
        public void SetVisible(bool visible) =>
            root.style.display = visible ? DisplayStyle.Flex : DisplayStyle.None;

        public void OpenBuildPanel() => OpenActionPanel(ActionMode.Build);
        public void OpenRecruitPanel() => OpenActionPanel(ActionMode.Recruit);

        /// <summary>Closes the build/recruit panel. Returns false if it was already closed.</summary>
        public bool TryCloseActionPanel()
        {
            if (actionMode == ActionMode.None) return false;
            CloseActionPanel();
            return true;
        }

        // ------------------------------------------------------------------ map labels

        void LateUpdate()
        {
            var panel = root?.panel;
            if (panel == null) return;

            foreach (var pair in mapLabels)
            {
                var view = mapView.GetView(pair.Key);
                if (view == null) continue;
                Vector2 pos = RuntimePanelUtils.CameraTransformWorldToPanel(panel, view.LabelAnchor, worldCamera);
                pair.Value.style.left = pos.x;
                pair.Value.style.top = pos.y;
            }
        }

        void CreateMapLabels()
        {
            foreach (var province in manager.State.Provinces)
            {
                var tag = new VisualElement { pickingMode = PickingMode.Ignore };
                tag.AddToClassList("province-label");
                tag.Add(MakeLabel(province.Name, "province-label__name"));
                tag.Add(MakeLabel(province.Definition.settlementName, "province-label__settlement"));

                var badge = MakeLabel("", "province-label__badge");
                tag.Add(badge);

                labelsLayer.Add(tag);
                mapLabels[province] = tag;
                mapBadges[province] = badge;
            }
        }

        void RefreshMapLabels()
        {
            foreach (var pair in mapLabels)
            {
                var province = pair.Key;
                pair.Value.style.borderBottomColor = CampaignManager.OwnerColor(province.Owner);
                pair.Value.EnableInClassList("province-label--selected", province == manager.Selected);

                var armies = manager.State.ArmiesIn(province).ToList();
                var badge = mapBadges[province];
                badge.EnableInClassList("hidden", armies.Count == 0);
                if (armies.Count > 0)
                {
                    int units = armies.Sum(a => a.Units.Count);
                    badge.text = armies.Count == 1 ? $"Armată · {units} unități" : $"{armies.Count} armate · {units} unități";
                    badge.style.backgroundColor = CampaignManager.OwnerColor(armies[0].Owner);
                }
            }
        }

        // ------------------------------------------------------------------ refresh

        void OnSelectionChanged(ProvinceState province)
        {
            if (!manager.IsPlayerProvince(province) || manager.SelectedArmy != null) actionMode = ActionMode.None;
            Refresh();
        }

        void Refresh()
        {
            RefreshTopBar();
            RefreshMapLabels();
            RefreshProvincePanel(manager.Selected);
            RefreshActionPanel(manager.Selected);
            RefreshArmyPanel();
        }

        void RefreshTopBar()
        {
            var state = manager.State;
            var player = state.Player;

            factionSwatch.style.backgroundColor = player.Color;
            factionName.text = player.Name;
            goldValue.text = player.Gold.ToString("N0");
            foodValue.text = player.Food.ToString("N0");
            SetIncome(goldIncome, state.NetGold(player));
            SetIncome(foodIncome, state.NetFood(player));
            economyDetail.text =
                $"Venit {state.GoldIncome(player):N0} − întreținere {state.GoldUpkeep(player):N0} aur   ·   " +
                $"Producție {state.FoodIncome(player)} − consum {state.FoodUpkeep(player)} hrană";
            turnLabel.text = $"Tura {state.Turn}  ·  {manager.FormatYear(state.Turn)}";
        }

        static void SetIncome(Label label, int value)
        {
            label.text = value >= 0 ? $"(+{value:N0})" : $"({value:N0})";
            label.EnableInClassList("resource__income--negative", value < 0);
        }

        // ------------------------------------------------------------------ province panel

        void RefreshProvincePanel(ProvinceState p)
        {
            bool has = p != null;
            provincePanel.EnableInClassList("hidden", !has);
            selectionHint.EnableInClassList("hidden", has);
            if (!has) return;

            var state = manager.State;
            var def = p.Definition;
            bool mine = manager.IsPlayerProvince(p);

            provinceSwatch.style.backgroundColor = CampaignManager.OwnerColor(p.Owner);
            provinceName.text = p.Name;

            var c = provinceContent;
            c.Clear();
            c.Add(MakeLabel($"Așezare: {def.settlementName}{(def.isCapital ? " (capitală)" : "")}", "line"));
            c.Add(MakeLabel($"Stăpân: {CampaignManager.OwnerName(p.Owner)}", "line"));

            var yields = new VisualElement();
            yields.AddToClassList("yields");
            yields.Add(MakeIcon("resource__icon--gold"));
            yields.Add(MakeLabel($"+{p.GoldPerTurn} aur", "yield"));
            yields.Add(MakeIcon("resource__icon--food"));
            yields.Add(MakeLabel($"+{p.FoodPerTurn} hrană", "yield"));
            c.Add(yields);

            // Buildings
            c.Add(MakeLabel($"Clădiri ({p.Buildings.Count}/{p.BuildingSlots})", "section"));
            if (p.Buildings.Count == 0) c.Add(MakeLabel("— niciuna —", "line", "line--muted"));
            foreach (var b in p.Buildings)
                c.Add(MakeLabel($"• {b.displayName}{DescribeEffects(b)}", "line"));

            if (p.UnderConstruction != null)
            {
                var row = MakeRow();
                row.Add(MakeLabel($"În construcție: {p.UnderConstruction.displayName} — {Turns(p.ConstructionTurnsLeft)}", "line"));
                if (mine) row.Add(MakeButton("Anulează", () => manager.CancelConstruction(p), "button--small", "button--secondary"));
                c.Add(row);
            }

            // Recruitment queue
            if (mine && p.RecruitQueue.Count > 0)
            {
                c.Add(MakeLabel($"Recrutare tura asta ({p.RecruitQueue.Count}/{p.RecruitSlots})", "section"));
                for (int i = 0; i < p.RecruitQueue.Count; i++)
                {
                    int index = i;
                    var row = MakeRow();
                    row.Add(MakeLabel($"• {p.RecruitQueue[i].displayName}", "line"));
                    row.Add(MakeButton("Anulează", () => manager.CancelRecruit(p, index), "button--small", "button--secondary"));
                    c.Add(row);
                }
            }

            // Player actions
            if (mine)
            {
                var buttons = new VisualElement();
                buttons.AddToClassList("button-row");
                buttons.Add(MakeButton("Construiește (B)", OpenBuildPanel, "button"));
                buttons.Add(MakeButton("Recrutează (R)", OpenRecruitPanel, "button"));
                c.Add(buttons);
            }

            // Armies
            var armies = state.ArmiesIn(p).ToList();
            if (armies.Count > 0)
            {
                c.Add(MakeLabel("Armate", "section"));
                foreach (var army in armies)
                {
                    // Clickable row: selects the army (same as clicking its figure on the map).
                    var row = MakeRow();
                    row.AddToClassList("army-row");
                    row.EnableInClassList("army-row--selected", army == manager.SelectedArmy);
                    var swatch = MakeSwatch(CampaignManager.OwnerColor(army.Owner));
                    swatch.AddToClassList("swatch--small");
                    swatch.pickingMode = PickingMode.Ignore;
                    row.Add(swatch);
                    row.Add(MakeLabel($"{army.GeneralName} — {army.Units.Count}/{ArmyState.MaxUnits} unități, {army.TotalMen} oameni" +
                                      (manager.IsPlayerArmy(army) ? $", mișcare {army.MovementPoints}/{ArmyState.MaxMovement}" : ""), "line"));
                    var target = army;
                    row.RegisterCallback<ClickEvent>(_ => manager.SelectArmy(target));
                    c.Add(row);
                }
                c.Add(MakeLabel("Click pe o armată pentru detalii și ordine.", "line", "line--muted"));
            }

            c.Add(MakeLabel("Vecini", "section"));
            c.Add(MakeLabel(string.Join(", ", p.Neighbors.Select(n => n.Name)), "line"));
        }

        // ------------------------------------------------------------------ build / recruit panel

        void OpenActionPanel(ActionMode mode)
        {
            if (!manager.IsPlayerProvince(manager.Selected)) return;
            if (manager.SelectedArmy != null) manager.SelectArmy(null);
            actionMode = mode;
            actionList.scrollOffset = Vector2.zero;
            RefreshActionPanel(manager.Selected);
        }

        void CloseActionPanel()
        {
            actionMode = ActionMode.None;
            RefreshActionPanel(manager.Selected);
        }

        void RefreshActionPanel(ProvinceState p)
        {
            bool show = actionMode != ActionMode.None && manager.IsPlayerProvince(p);
            actionPanel.EnableInClassList("hidden", !show);
            if (!show) return;

            actionList.Clear();
            var state = manager.State;

            if (actionMode == ActionMode.Build)
            {
                actionTitle.text = $"Construiește în {p.Name}";
                actionSubtitle.text = $"Sloturi: {p.Buildings.Count}/{p.BuildingSlots}  ·  Upgrade-urile înlocuiesc clădirea de bază și nu ocupă slot nou.";

                var options = state.BuildOptions(p).ToList();
                if (options.Count == 0) actionList.Add(MakeLabel("Nu mai e nimic de construit aici.", "line", "line--muted"));
                foreach (var b in options)
                {
                    string stats = $"{Turns(b.buildTurns)}{DescribeEffects(b)}";
                    if (b.requires != null) stats += $"  ·  înlocuiește {b.requires.displayName}";
                    actionList.Add(MakeCard(b.displayName, $"{b.cost:N0} aur", b.description, stats,
                        "Construiește", state.CanBuild(p, b), () => manager.TryBuild(p, b)));
                }
            }
            else
            {
                actionTitle.text = $"Recrutează în {p.Name}";
                actionSubtitle.text = $"Sloturi tura asta: {p.RecruitQueue.Count}/{p.RecruitSlots}  ·  Unitățile apar la sfârșitul turei.";

                foreach (var u in state.RecruitOptions(p))
                {
                    string stats =
                        $"{u.unitClass.DisplayName()}  ·  {u.men} oameni  ·  Atac {u.attack}  ·  Apărare {u.defense}  ·  Moral {u.morale}" +
                        (u.IsRanged ? $"  ·  Rază {u.range:0}" : "") +
                        $"\nÎntreținere {u.upkeepPerTurn} aur / tură";
                    actionList.Add(MakeCard(u.displayName, $"{u.recruitCost:N0} aur", u.description, stats,
                        "Recrutează", state.CanRecruit(p, u), () => manager.TryRecruit(p, u)));
                }
            }
        }

        VisualElement MakeCard(string title, string cost, string description, string stats,
            string actionText, string blockedReason, System.Action onClick)
        {
            var card = new VisualElement();
            card.AddToClassList("card");
            card.EnableInClassList("card--disabled", blockedReason != null);

            var header = new VisualElement();
            header.AddToClassList("card__header");
            header.Add(MakeLabel(title, "card__title"));
            header.Add(MakeLabel(cost, "card__cost"));
            card.Add(header);

            if (!string.IsNullOrEmpty(description)) card.Add(MakeLabel(description, "card__desc"));
            card.Add(MakeLabel(stats, "card__stats"));

            var footer = new VisualElement();
            footer.AddToClassList("card__footer");
            if (blockedReason != null) footer.Add(MakeLabel(blockedReason, "card__reason"));
            else footer.Add(MakeButton(actionText, () => onClick(), "button"));
            card.Add(footer);
            return card;
        }

        // ------------------------------------------------------------------ toast

        void ShowTurnToast(TurnReport report)
        {
            var text = $"Tura {report.NewTurn} · {manager.FormatYear(report.NewTurn)}:  " +
                       $"{Signed(report.PlayerGoldGained)} aur,  {Signed(report.PlayerFoodGained)} hrană";
            foreach (var e in report.PlayerEvents) text += "\n" + e;
            ShowToast(text);
        }

        void ShowEvents(IReadOnlyList<string> events) => ShowToast(string.Join("\n", events));

        void ShowToast(string text)
        {
            toast.text = text;
            toast.AddToClassList("toast--visible");
            toastHide?.Pause();
            toastHide = toast.schedule.Execute(() => toast.RemoveFromClassList("toast--visible"))
                .StartingIn((long)(toastSeconds * 1000));
        }

        // ------------------------------------------------------------------ helpers

        static string Signed(int v) => v >= 0 ? $"+{v:N0}" : v.ToString("N0");
        static string Turns(int n) => n == 1 ? "1 tură" : $"{n} ture";

        static string DescribeEffects(BuildingDefinition b)
        {
            var parts = new List<string>();
            if (b.goldPerTurn != 0) parts.Add($"+{b.goldPerTurn} aur");
            if (b.foodPerTurn != 0) parts.Add($"+{b.foodPerTurn} hrană");
            if (b.recruitSlots != 0) parts.Add($"+{b.recruitSlots} slot recrutare");
            return parts.Count > 0 ? $"  ({string.Join(", ", parts)})" : "";
        }

        static Label MakeLabel(string text, params string[] classes)
        {
            var l = new Label(text) { pickingMode = PickingMode.Ignore };
            foreach (var c in classes) l.AddToClassList(c);
            return l;
        }

        static Button MakeButton(string text, System.Action onClick, params string[] classes)
        {
            var b = new Button(onClick) { text = text, focusable = false };
            foreach (var c in classes) b.AddToClassList(c);
            if (!classes.Contains("button")) b.AddToClassList("button");
            return b;
        }

        static VisualElement MakeRow()
        {
            var row = new VisualElement();
            row.AddToClassList("row");
            return row;
        }

        static VisualElement MakeIcon(string modifier)
        {
            var icon = new VisualElement();
            icon.AddToClassList("resource__icon");
            icon.AddToClassList(modifier);
            return icon;
        }

        static VisualElement MakeSwatch(Color color)
        {
            var s = new VisualElement();
            s.AddToClassList("swatch");
            s.style.backgroundColor = color;
            return s;
        }
    }
}

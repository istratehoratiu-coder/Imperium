using System.Collections.Generic;
using System.Linq;
using Imperium.Campaign;
using Imperium.Data;
using UnityEngine;
using UnityEngine.UIElements;

namespace Imperium.UI
{
    /// <summary>Campaign screen UI (UI Toolkit): resources bar, province panel, end-turn button and map labels.</summary>
    [RequireComponent(typeof(UIDocument))]
    public class CampaignHUD : MonoBehaviour
    {
        [SerializeField] CampaignManager manager;
        [SerializeField] CampaignMapView mapView;
        [SerializeField] Camera worldCamera;
        [Tooltip("Seconds the end-of-turn message stays on screen.")]
        [SerializeField] float toastSeconds = 3f;

        UIDocument document;
        VisualElement root;

        VisualElement factionSwatch;
        Label factionName, goldValue, goldIncome, foodValue, foodIncome, turnLabel, toast;

        VisualElement provincePanel, provinceSwatch, provinceBuildings;
        Label provinceName, provinceSettlement, provinceOwner, provinceGold, provinceFood, provinceNeighbors, selectionHint;

        VisualElement labelsLayer;
        readonly Dictionary<ProvinceState, VisualElement> mapLabels = new Dictionary<ProvinceState, VisualElement>();

        IVisualElementScheduledItem toastHide;

        // Start (not OnEnable): by then UIDocument has built its tree and the manager has its state.
        void Start()
        {
            document = GetComponent<UIDocument>();
            root = document.rootVisualElement;
            root.pickingMode = PickingMode.Ignore;

            factionSwatch = root.Q("faction-swatch");
            factionName = root.Q<Label>("faction-name");
            goldValue = root.Q<Label>("gold-value");
            goldIncome = root.Q<Label>("gold-income");
            foodValue = root.Q<Label>("food-value");
            foodIncome = root.Q<Label>("food-income");
            turnLabel = root.Q<Label>("turn-label");
            toast = root.Q<Label>("toast");

            provincePanel = root.Q("province-panel");
            provinceSwatch = root.Q("province-swatch");
            provinceBuildings = root.Q("province-buildings");
            provinceName = root.Q<Label>("province-name");
            provinceSettlement = root.Q<Label>("province-settlement");
            provinceOwner = root.Q<Label>("province-owner");
            provinceGold = root.Q<Label>("province-gold");
            provinceFood = root.Q<Label>("province-food");
            provinceNeighbors = root.Q<Label>("province-neighbors");
            selectionHint = root.Q<Label>("selection-hint");

            labelsLayer = root.Q("labels-layer");

            var endTurn = root.Q<Button>("end-turn");
            endTurn.focusable = false; // so Enter never triggers it twice together with the keyboard shortcut
            endTurn.clicked += manager.EndTurn;

            manager.StateChanged += Refresh;
            manager.SelectionChanged += OnSelectionChanged;
            manager.TurnEnded += ShowTurnToast;

            CreateMapLabels();
            Refresh();
        }

        void OnDestroy()
        {
            if (manager == null) return;
            manager.StateChanged -= Refresh;
            manager.SelectionChanged -= OnSelectionChanged;
            manager.TurnEnded -= ShowTurnToast;
        }

        /// <summary>True if the screen position (Input System coordinates, origin bottom-left) is over an interactive UI element.</summary>
        public bool IsPointerOverUI(Vector2 screenPosition)
        {
            var panel = root?.panel;
            if (panel == null) return false;
            var flipped = new Vector2(screenPosition.x, Screen.height - screenPosition.y);
            var picked = panel.Pick(RuntimePanelUtils.ScreenToPanel(panel, flipped));
            return picked != null;
        }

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

        // ------------------------------------------------------------------

        void CreateMapLabels()
        {
            foreach (var province in manager.State.Provinces)
            {
                var tag = new VisualElement { pickingMode = PickingMode.Ignore };
                tag.AddToClassList("province-label");

                var name = new Label(province.Name) { pickingMode = PickingMode.Ignore };
                name.AddToClassList("province-label__name");
                tag.Add(name);

                var settlement = new Label(province.Definition.settlementName) { pickingMode = PickingMode.Ignore };
                settlement.AddToClassList("province-label__settlement");
                tag.Add(settlement);

                labelsLayer.Add(tag);
                mapLabels[province] = tag;
            }
        }

        void OnSelectionChanged(ProvinceState _) => Refresh();

        void Refresh()
        {
            var state = manager.State;
            var player = state.Player;

            factionSwatch.style.backgroundColor = player.Color;
            factionName.text = player.Name;
            goldValue.text = player.Gold.ToString("N0");
            foodValue.text = player.Food.ToString("N0");
            SetIncome(goldIncome, state.GoldIncome(player));
            SetIncome(foodIncome, state.FoodIncome(player));
            turnLabel.text = $"Tura {state.Turn}  ·  {manager.FormatYear(state.Turn)}";

            foreach (var pair in mapLabels)
            {
                pair.Value.style.borderBottomColor = CampaignManager.OwnerColor(pair.Key.Owner);
                pair.Value.EnableInClassList("province-label--selected", pair.Key == manager.Selected);
            }

            RefreshProvincePanel(manager.Selected);
        }

        static void SetIncome(Label label, int value)
        {
            label.text = value >= 0 ? $"(+{value:N0})" : $"({value:N0})";
            label.EnableInClassList("resource__income--negative", value < 0);
        }

        void RefreshProvincePanel(ProvinceState p)
        {
            bool has = p != null;
            provincePanel.EnableInClassList("hidden", !has);
            selectionHint.EnableInClassList("hidden", has);
            if (!has) return;

            var def = p.Definition;
            provinceSwatch.style.backgroundColor = CampaignManager.OwnerColor(p.Owner);
            provinceName.text = p.Name;
            provinceSettlement.text = $"Așezare: {def.settlementName}{(def.isCapital ? " (capitală)" : "")}";
            provinceOwner.text = $"Stăpân: {CampaignManager.OwnerName(p.Owner)}";
            provinceGold.text = $"+{p.GoldPerTurn} aur / tură";
            provinceFood.text = $"+{p.FoodPerTurn} hrană / tură";

            provinceBuildings.Clear();
            if (p.Buildings.Count == 0)
                provinceBuildings.Add(MakeLine("— niciuna —"));
            foreach (var b in p.Buildings)
                provinceBuildings.Add(MakeLine($"• {b.displayName}{DescribeEffects(b)}"));

            provinceNeighbors.text = string.Join(", ", p.Neighbors.Select(n => n.Name));
        }

        static string DescribeEffects(BuildingDefinition b)
        {
            var parts = new List<string>();
            if (b.goldPerTurn != 0) parts.Add($"+{b.goldPerTurn} aur");
            if (b.foodPerTurn != 0) parts.Add($"+{b.foodPerTurn} hrană");
            if (b.recruitSlots != 0) parts.Add("recrutare");
            return parts.Count > 0 ? $"  ({string.Join(", ", parts)})" : "";
        }

        static Label MakeLine(string text)
        {
            var l = new Label(text);
            l.AddToClassList("province-panel__line");
            return l;
        }

        void ShowTurnToast(TurnReport report)
        {
            toast.text = $"Tura {report.NewTurn} · {manager.FormatYear(report.NewTurn)}:  +{report.PlayerGoldGained:N0} aur,  +{report.PlayerFoodGained:N0} hrană";
            toast.AddToClassList("toast--visible");
            toastHide?.Pause();
            toastHide = toast.schedule.Execute(() => toast.RemoveFromClassList("toast--visible"))
                .StartingIn((long)(toastSeconds * 1000));
        }
    }
}

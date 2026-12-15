using System.Collections.Generic;
using System.Linq;
using Imperium.Battle;
using Imperium.Data;
using UnityEngine;
using UnityEngine.UIElements;

namespace Imperium.UI
{
    /// <summary>Battle screen UI: strength bars, speed and retreat, deployment panel, unit cards, orders, tags and result.</summary>
    [RequireComponent(typeof(UIDocument))]
    public class BattleHUD : MonoBehaviour
    {
        [SerializeField] Camera worldCamera;

        BattleController controller;
        BattleSimulation sim;

        public void Configure(Camera cam) => worldCamera = cam;
        VisualElement root;

        Label playerName, playerMen, enemyName, enemyMen, title, time, toast;
        VisualElement playerBar, enemyBar;
        Button[] speedButtons;
        Button retreat;
        VisualElement deployPanel, orderPanel, orderButtons, unitBar, labelsLayer, resultOverlay, result;
        Label orderTitle, orderStatus, orderCommand;

        readonly Dictionary<BattleUnit, VisualElement> cards = new Dictionary<BattleUnit, VisualElement>();
        readonly Dictionary<BattleUnit, (VisualElement tag, VisualElement men, VisualElement morale, VisualElement stamina)> tags =
            new Dictionary<BattleUnit, (VisualElement, VisualElement, VisualElement, VisualElement)>();
        int shownLogCount;
        IVisualElementScheduledItem toastHide;
        float refreshTimer;

        static readonly (BattleOrder order, string label)[] Orders =
        {
            (BattleOrder.Attack, "Atacă"),
            (BattleOrder.Flank, "Învăluire"),
            (BattleOrder.Skirmish, "Hărțuiește"),
            (BattleOrder.Hold, "Ține poziția"),
        };

        public void Init(BattleController owner)
        {
            controller = owner;
            sim = owner.Sim;
            root = GetComponent<UIDocument>().rootVisualElement;
            root.pickingMode = PickingMode.Ignore;

            playerName = root.Q<Label>("player-name");
            playerMen = root.Q<Label>("player-men");
            playerBar = root.Q("player-bar");
            enemyName = root.Q<Label>("enemy-name");
            enemyMen = root.Q<Label>("enemy-men");
            enemyBar = root.Q("enemy-bar");
            title = root.Q<Label>("battle-title");
            time = root.Q<Label>("battle-time");
            toast = root.Q<Label>("battle-toast");
            deployPanel = root.Q("deploy-panel");
            orderPanel = root.Q("order-panel");
            orderTitle = root.Q<Label>("order-title");
            orderStatus = root.Q<Label>("order-status");
            orderCommand = root.Q<Label>("order-command");
            orderButtons = root.Q("order-buttons");
            unitBar = root.Q("unit-bar");
            labelsLayer = root.Q("labels-layer");
            resultOverlay = root.Q("result-overlay");
            result = root.Q("result");

            speedButtons = new[] { root.Q<Button>("speed-1"), root.Q<Button>("speed-2"), root.Q<Button>("speed-4") };
            float[] speeds = { 1f, 2f, 4f };
            for (int i = 0; i < speedButtons.Length; i++)
            {
                float s = speeds[i];
                speedButtons[i].focusable = false;
                speedButtons[i].clicked += () => controller.SetSpeed(s);
            }
            retreat = root.Q<Button>("retreat");
            retreat.focusable = false;
            retreat.clicked += controller.Retreat;
            var start = root.Q<Button>("start-battle");
            start.focusable = false;
            start.clicked += controller.StartBattle;

            playerName.text = sim.Player.Name;
            enemyName.text = sim.Enemy.Name;
            playerBar.style.backgroundColor = sim.Player.Color;
            enemyBar.style.backgroundColor = sim.Enemy.Color;
            title.text = $"Bătălia de la {sim.Location}";

            BuildCards();
            BuildTags();
            OnSelectionChanged();
        }

        public bool IsPointerOverUI(Vector2 screenPosition)
        {
            var panel = root?.panel;
            if (panel == null) return false;
            var flipped = new Vector2(screenPosition.x, Screen.height - screenPosition.y);
            return panel.Pick(RuntimePanelUtils.ScreenToPanel(panel, flipped)) != null;
        }

        // ------------------------------------------------------------------ per frame

        void LateUpdate()
        {
            if (sim == null) return;
            UpdateTags();

            refreshTimer -= Time.unscaledDeltaTime;
            if (refreshTimer > 0f) return;
            refreshTimer = 0.2f; // cards and bars don't need 60 updates a second

            UpdateTopBar();
            UpdateCards();
            RefreshOrderPanel();
            ShowNewLogEntries();
        }

        void UpdateTopBar()
        {
            SetStrength(sim.Player, playerBar, playerMen);
            SetStrength(sim.Enemy, enemyBar, enemyMen);
            int seconds = Mathf.FloorToInt(sim.Time);
            time.text = controller.Phase == BattlePhase.Deploy ? "Desfășurare" : $"{seconds / 60}:{seconds % 60:00}";
            float[] speeds = { 1f, 2f, 4f };
            for (int i = 0; i < speedButtons.Length; i++)
                speedButtons[i].EnableInClassList("speed-button--active", Mathf.Approximately(controller.Speed, speeds[i]));
            retreat.SetEnabled(controller.Phase == BattlePhase.Fight);
            deployPanel.EnableInClassList("hidden", controller.Phase != BattlePhase.Deploy);
        }

        static void SetStrength(BattleSide side, VisualElement bar, Label label)
        {
            int start = Mathf.Max(1, side.MenAtStart);
            int alive = side.Units.Where(u => u.IsFighting && !u.IsGeneral).Sum(u => u.Men);
            bar.style.width = Length.Percent(100f * alive / start);
            label.text = $"{alive} oameni în luptă din {side.MenAtStart}" + (side.GeneralDied ? "  ·  generalul a căzut" : "");
        }

        // ------------------------------------------------------------------ unit cards

        void BuildCards()
        {
            unitBar.Clear();
            cards.Clear();
            var units = sim.Player.Units.OrderBy(u => u.IsGeneral ? 0 : 1).ThenBy(u => u.Class);
            foreach (var u in units)
            {
                var card = new VisualElement();
                card.AddToClassList("unit-card");
                card.style.borderTopColor = u.IsGeneral ? new Color(0.95f, 0.8f, 0.3f) : sim.Player.Color;
                card.Add(Label(u.IsGeneral ? $"General {u.Name}" : u.Name, "unit-card__name"));
                card.Add(Label("", "unit-card__info"));
                card.Add(Bar(BarKind.Men));
                card.Add(Bar(BarKind.Morale));
                card.Add(Bar(BarKind.Stamina));
                card.Add(Label("", "unit-card__info"));
                var unit = u;
                card.RegisterCallback<ClickEvent>(_ => controller.Select(unit));
                unitBar.Add(card);
                cards[u] = card;
            }
            UpdateCards();
        }

        void UpdateCards()
        {
            foreach (var pair in cards)
            {
                var u = pair.Key;
                var card = pair.Value;
                var info = (Label)card[1];
                var menFill = card[2][0];
                var moraleFill = card[3][0];
                var staminaFill = card[4][0];
                var state = (Label)card[5];

                info.text = $"{u.Men}/{u.StartMen} oameni";
                menFill.style.width = Length.Percent(100f * u.Men / Mathf.Max(1, u.StartMen));
                moraleFill.style.width = Length.Percent(Mathf.Clamp(u.Morale, 0f, 100f));
                staminaFill.style.width = Length.Percent(u.Stamina);
                state.text = StatusText(u);

                card.EnableInClassList("unit-card--selected", controller.Selected == u);
                card.EnableInClassList("unit-card--lost", !u.IsFighting);
                card.EnableInClassList("unit-card--out", u.IsFighting && controller.Phase == BattlePhase.Fight && !sim.IsCommandable(u));
            }
        }

        static string StatusText(BattleUnit u) => u.Status switch
        {
            UnitStatus.Dead => "Nimicită",
            UnitStatus.Fled => "A fugit",
            UnitStatus.Routing => "Fuge!",
            UnitStatus.Melee => "În luptă",
            _ => OrderName(u.Order) + (u.Running ? " · fugă" : ""),
        };

        static string FatigueText(BattleUnit u) =>
            u.Stamina >= 70f ? "odihnită" : u.Stamina >= 40f ? "obosită" : u.Stamina >= BattleSimulation.MinStaminaToRun ? "foarte obosită" : "epuizată";

        static string OrderName(BattleOrder o) => o switch
        {
            BattleOrder.Attack => "Atacă",
            BattleOrder.Flank => "Învăluire",
            BattleOrder.Skirmish => "Hărțuiește",
            BattleOrder.Hold => "Ține poziția",
            BattleOrder.MoveTo => "Se deplasează",
            _ => o.ToString(),
        };

        // ------------------------------------------------------------------ orders

        public void OnSelectionChanged()
        {
            RefreshOrderPanel();
            UpdateCards();
        }

        void RefreshOrderPanel()
        {
            var u = controller.Selected;
            bool show = u != null && u.Side == sim.Player && u.IsActive;
            orderPanel.EnableInClassList("hidden", !show);
            if (!show) return;

            orderTitle.text = u.IsGeneral ? $"General {u.Name}" : u.Name;
            string cls = u.IsGeneral ? "Garda generalului" : u.Class.DisplayName();
            orderStatus.text = $"{cls}  ·  {u.Men} oameni  ·  moral {Mathf.RoundToInt(Mathf.Max(0f, u.Morale))}  ·  {StatusText(u)}" +
                               (u.Range > 0f ? $"  ·  muniție {u.Ammo}" : "") +
                               $"\nStamina {Mathf.RoundToInt(u.Stamina)} ({FatigueText(u)})";

            bool canCommand = controller.CanCommand(u);
            if (u.IsGeneral)
                orderCommand.text = "Trage pe teren: desenează drumul generalului · click pe un inamic: atacă-l. Unitățile din cercul galben primesc ordine și au moral mai bun.";
            else if (controller.Phase == BattlePhase.Deploy)
                orderCommand.text = "Alege ordinul cu care pornește unitatea în bătălie.";
            else if (canCommand)
                orderCommand.text = "În raza generalului: poți da ordine. Click pe un inamic = atac · trage pe teren = desenează drumul · dublu-click = fugă.";
            else if (!sim.Player.GeneralAlive)
                orderCommand.text = "Generalul a căzut: unitatea urmează ultimul ordin.";
            else
                orderCommand.text = "În afara razei generalului: urmează ultimul ordin. Apropie generalul ca să-i dai ordine noi.";

            orderButtons.Clear();

            // Pace: walking keeps stamina, running is faster and gives a charge but tires the men.
            foreach (var (running, label) in new[] { (false, "Mers"), (true, "Fugă (R)") })
            {
                var r = running;
                var b = new Button(() => controller.SetRunning(r)) { text = label, focusable = false };
                b.AddToClassList("button");
                b.AddToClassList("pace-button");
                b.EnableInClassList("order-button--active", u.Running == running);
                b.SetEnabled(canCommand && u.IsFighting);
                orderButtons.Add(b);
            }
            var spacer = new VisualElement();
            spacer.AddToClassList("order-break");
            orderButtons.Add(spacer);

            if (u.IsGeneral) return;
            foreach (var (order, label) in Orders)
            {
                var o = order;
                var b = new Button(() => controller.GiveOrder(o)) { text = label, focusable = false };
                b.AddToClassList("button");
                b.EnableInClassList("order-button--active", u.Order == order);
                b.SetEnabled(canCommand && u.IsFighting);
                orderButtons.Add(b);
            }
        }

        // ------------------------------------------------------------------ tags over units

        void BuildTags()
        {
            foreach (var u in sim.Units)
            {
                var tag = new VisualElement { pickingMode = PickingMode.Ignore };
                tag.AddToClassList("unit-tag");
                tag.style.borderBottomColor = u.IsGeneral ? new Color(0.95f, 0.8f, 0.3f) : u.Side.Color;
                tag.Add(Label(u.IsGeneral ? $"General {u.Name}" : u.Name, "unit-tag__name"));
                var men = Bar(BarKind.Men, thin: true);
                var morale = Bar(BarKind.Morale, thin: true);
                var stamina = Bar(BarKind.Stamina, thin: true);
                tag.Add(men);
                tag.Add(morale);
                tag.Add(stamina);
                labelsLayer.Add(tag);
                tags[u] = (tag, men[0], morale[0], stamina[0]);
            }
        }

        void UpdateTags()
        {
            var panel = root.panel;
            if (panel == null) return;
            foreach (var pair in tags)
            {
                var u = pair.Key;
                var (tag, men, morale, stamina) = pair.Value;
                tag.EnableInClassList("hidden", !u.IsActive);
                if (!u.IsActive) continue;

                var world = new Vector3(u.Position.x, u.IsCavalry ? 4f : 3f, u.Position.y);
                var screen = worldCamera.WorldToViewportPoint(world);
                tag.EnableInClassList("hidden", screen.z < 0f);
                Vector2 pos = RuntimePanelUtils.CameraTransformWorldToPanel(panel, world, worldCamera);
                tag.style.left = pos.x;
                tag.style.top = pos.y;

                men.style.width = Length.Percent(100f * u.Men / Mathf.Max(1, u.StartMen));
                morale.style.width = Length.Percent(Mathf.Clamp(u.Morale, 0f, 100f));
                stamina.style.width = Length.Percent(u.Stamina);
                tag.EnableInClassList("unit-tag--selected", controller.Selected == u);
                tag.EnableInClassList("unit-tag--out", u.Side == sim.Player && controller.Phase == BattlePhase.Fight && !sim.IsCommandable(u));
            }
        }

        // ------------------------------------------------------------------ messages and result

        void ShowNewLogEntries()
        {
            if (sim.Log.Count == shownLogCount) return;
            toast.text = string.Join("\n", sim.Log.Skip(shownLogCount));
            shownLogCount = sim.Log.Count;
            toast.AddToClassList("toast--visible");
            toastHide?.Pause();
            toastHide = toast.schedule.Execute(() => toast.RemoveFromClassList("toast--visible")).StartingIn(4000);
        }

        public void ShowResult()
        {
            UpdateTopBar();
            UpdateCards();
            resultOverlay.RemoveFromClassList("hidden");
            result.Clear();

            bool won = sim.Winner == sim.Player;
            var heading = Label(sim.PlayerRetreated ? "Retragere" : won ? "Victorie!" : "Înfrângere", "modal__title");
            heading.AddToClassList(won ? "modal__title--victory" : "modal__title--defeat");
            result.Add(heading);

            var sides = new VisualElement();
            sides.AddToClassList("battle-sides");
            sides.Add(ResultSide(sim.Player));
            sides.Add(Label("vs", "battle-vs"));
            sides.Add(ResultSide(sim.Enemy));
            result.Add(sides);

            if (sim.PlayerRetreated)
                result.Add(Label("Ți-ai retras armata: unitățile rămase scapă, cu pierderi suplimentare.", "line"));
            foreach (var entry in sim.Log) result.Add(Label(entry, "line"));

            var buttons = new VisualElement();
            buttons.AddToClassList("modal__buttons");
            var back = new Button(controller.ReturnToCampaign)
            {
                text = controller.IsTestBattle ? "Reia bătălia de test (Enter)" : "Înapoi la campanie (Enter)",
                focusable = false,
            };
            back.AddToClassList("button");
            buttons.Add(back);
            result.Add(buttons);
        }

        VisualElement ResultSide(BattleSide side)
        {
            var box = new VisualElement();
            box.AddToClassList("battle-side");
            box.style.borderTopColor = side.Color;
            box.Add(Label(side.Name + (side.IsAttacker ? " — Atacator" : " — Apărător"), "battle-side__faction"));
            int start = side.MenAtStart;
            int left = side.Units.Where(u => u.IsActive && !u.IsGeneral).Sum(u => u.Men);
            box.Add(Label($"Pierderi: {start - left} din {start} oameni", "line"));
            box.Add(Label($"Unități nimicite: {side.Units.Count(u => !u.IsGeneral && u.Status == UnitStatus.Dead)}", "line"));
            box.Add(Label(side.GeneralDied ? "Generalul a căzut" : "Generalul a supraviețuit", "line"));
            return box;
        }

        // ------------------------------------------------------------------ helpers

        static Label Label(string text, string cls)
        {
            var l = new Label(text) { pickingMode = PickingMode.Ignore };
            l.AddToClassList(cls);
            return l;
        }

        enum BarKind { Men, Morale, Stamina }

        static VisualElement Bar(BarKind kind, bool thin = false)
        {
            var bar = new VisualElement { pickingMode = PickingMode.Ignore };
            bar.AddToClassList("bar");
            if (thin) bar.AddToClassList("bar--thin");
            var fill = new VisualElement { pickingMode = PickingMode.Ignore };
            fill.AddToClassList("bar__fill");
            if (kind == BarKind.Morale) fill.AddToClassList("bar__fill--morale");
            if (kind == BarKind.Stamina) fill.AddToClassList("bar__fill--stamina");
            bar.Add(fill);
            return bar;
        }
    }
}

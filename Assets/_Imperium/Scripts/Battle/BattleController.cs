using System.Collections.Generic;
using System.Linq;
using Imperium.Campaign;
using Imperium.Data;
using Imperium.UI;
using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.InputSystem;
using UnityEngine.InputSystem.UI;

namespace Imperium.Battle
{
    public enum BattlePhase { Deploy, Fight, Ended }

    /// <summary>
    /// Runs the Battle scene: builds the simulation from the campaign's request (or a test battle when the
    /// scene is played on its own), steps it at the chosen speed, and turns mouse/keyboard into orders.
    /// </summary>
    public class BattleController : MonoBehaviour
    {
        const float Step = 0.1f;

        [SerializeField] BattleRenderer battleRenderer;
        [SerializeField] BattleCameraController cameraController;
        [SerializeField] BattleHUD hud;
        [SerializeField] Camera worldCamera;
        [SerializeField] Material baseMaterial;
        [Tooltip("Used only to build a test battle when the scene is played directly.")]
        [SerializeField] GameDatabase testDatabase;

        public void Configure(BattleRenderer renderer, BattleCameraController cameraCtrl, BattleHUD battleHud, Camera cam,
            Material material, GameDatabase database)
        {
            battleRenderer = renderer;
            cameraController = cameraCtrl;
            hud = battleHud;
            worldCamera = cam;
            baseMaterial = material;
            testDatabase = database;
        }

        public BattleSimulation Sim { get; private set; }
        public BattlePhase Phase { get; private set; } = BattlePhase.Deploy;
        public BattleUnit Selected { get; private set; }
        public float Speed { get; private set; } = 1f;
        public bool IsTestBattle { get; private set; }

        public Camera WorldCamera => worldCamera;

        /// <summary>The path being drawn with the mouse right now (empty when not drawing).</summary>
        public List<Vector2> PathPreview { get; } = new List<Vector2>();
        public bool PreviewRunning { get; private set; }

        const float PathPointSpacing = 2.5f;
        const float MinPathLength = 5f;
        const float DoubleClickTime = 0.3f;

        float accumulator;
        BattleUnit dragging;
        Vector2 dragOffset;
        bool drawingPath;
        float lastClickTime = -1f;
        Vector2 lastClickScreen;

        void Start()
        {
            EnsureEventSystem();

            var request = BattleSession.Request;
            if (request == null)
            {
                request = CreateTestRequest();
                IsTestBattle = true;
            }
            if (request == null)
            {
                Debug.LogError("[Battle] No battle request and no test database assigned.", this);
                enabled = false;
                return;
            }

            Sim = new BattleSimulation(request);
            battleRenderer.Init(Sim, this, baseMaterial);
            hud.Init(this);
            cameraController.FocusOn(new Vector3(0f, 0f, -45f), instant: true);
        }

        void Update()
        {
            if (Sim == null) return;
            HandleInput();

            if (Phase != BattlePhase.Fight) return;
            accumulator += Time.deltaTime * Speed;
            int guard = 0;
            while (accumulator >= Step && guard++ < 40)
            {
                Sim.Tick(Step);
                accumulator -= Step;
            }
            if (Sim.IsOver) EndBattle();
        }

        // ------------------------------------------------------------------ commands (also used by the HUD)

        public void StartBattle()
        {
            if (Phase != BattlePhase.Deploy) return;
            Phase = BattlePhase.Fight;
            dragging = null;
        }

        public void SetSpeed(float speed) => Speed = speed;

        public void Retreat()
        {
            if (Phase != BattlePhase.Fight) return;
            Sim.Retreat();
            EndBattle();
        }

        public void Select(BattleUnit unit)
        {
            Selected = unit;
            hud.OnSelectionChanged();
        }

        /// <summary>Gives the selected unit an order. During deployment every unit accepts orders; in battle only those the general can reach.</summary>
        public void GiveOrder(BattleOrder order)
        {
            var u = Selected;
            if (u == null || u.Side != Sim.Player || u.IsGeneral || !CanCommand(u)) return;
            Sim.SetOrder(u, order);
            if (order == BattleOrder.Hold) u.MovePoint = u.Position;
            hud.OnSelectionChanged();
        }

        /// <summary>Walk or run for the selected unit's movement (R key, or the buttons in the order panel).</summary>
        public void SetRunning(bool running)
        {
            var u = Selected;
            if (u == null || !CanCommand(u)) return;
            u.Running = running;
            if (drawingPath) PreviewRunning = running;
            hud.OnSelectionChanged();
        }

        public bool CanCommand(BattleUnit u) =>
            u != null && u.Side == Sim.Player && (Phase == BattlePhase.Deploy || (Phase == BattlePhase.Fight && Sim.IsCommandable(u)));

        /// <summary>Back to the campaign with the result (or restart, for a test battle).</summary>
        public void ReturnToCampaign()
        {
            if (IsTestBattle)
            {
                UnityEngine.SceneManagement.SceneManager.LoadScene(gameObject.scene.name);
                return;
            }
            BattleSession.Finish(Sim.BuildOutcome());
        }

        void EndBattle()
        {
            if (Phase == BattlePhase.Ended) return;
            Phase = BattlePhase.Ended;
            CancelPath();
            hud.ShowResult();
        }

        // ------------------------------------------------------------------ input

        void HandleInput()
        {
            var kb = Keyboard.current;
            var mouse = Mouse.current;

            if (kb != null)
            {
                var move = Vector2.zero;
                if (kb.wKey.isPressed || kb.upArrowKey.isPressed) move.y += 1f;
                if (kb.sKey.isPressed || kb.downArrowKey.isPressed) move.y -= 1f;
                if (kb.dKey.isPressed || kb.rightArrowKey.isPressed) move.x += 1f;
                if (kb.aKey.isPressed || kb.leftArrowKey.isPressed) move.x -= 1f;
                if (move != Vector2.zero) cameraController.Pan(move.normalized, Time.unscaledDeltaTime);
                if (kb.qKey.isPressed) cameraController.RotateBy(-90f * Time.unscaledDeltaTime);
                if (kb.eKey.isPressed) cameraController.RotateBy(90f * Time.unscaledDeltaTime);

                if (kb.escapeKey.wasPressedThisFrame) { CancelPath(); Select(null); }
                if (kb.rKey.wasPressedThisFrame && Selected != null) SetRunning(!Selected.Running);
                if (kb.gKey.wasPressedThisFrame && Sim.Player.General.IsActive) Select(Sim.Player.General);
                if (kb.digit1Key.wasPressedThisFrame) SetSpeed(1f);
                if (kb.digit2Key.wasPressedThisFrame) SetSpeed(2f);
                if (kb.digit3Key.wasPressedThisFrame) SetSpeed(4f);
                if (kb.enterKey.wasPressedThisFrame || kb.numpadEnterKey.wasPressedThisFrame)
                {
                    if (Phase == BattlePhase.Deploy) StartBattle();
                    else if (Phase == BattlePhase.Ended) ReturnToCampaign();
                }
            }

            if (mouse == null) return;
            Vector2 screen = mouse.position.ReadValue();
            bool overUI = hud.IsPointerOverUI(screen);

            if (mouse.rightButton.isPressed) cameraController.Rotate(mouse.delta.ReadValue().x);
            if (mouse.middleButton.isPressed) cameraController.DragPan(mouse.delta.ReadValue());
            if (!overUI)
            {
                float scroll = mouse.scroll.ReadValue().y;
                if (scroll != 0f) cameraController.Zoom(Mathf.Sign(scroll));
            }

            if (Phase == BattlePhase.Ended) return;
            bool onGround = TryGroundPoint(screen, out var point);

            // Deployment: drag your units around inside the zone.
            if (dragging != null)
            {
                if (mouse.leftButton.isPressed && onGround)
                    dragging.Position = dragging.MovePoint = BattleSimulation.ClampToDeployZone(Sim.Player, dragging, point + dragOffset);
                else dragging = null;
                return;
            }

            // Battle: a path is being drawn while the left button is held.
            if (drawingPath)
            {
                if (mouse.leftButton.isPressed)
                {
                    if (onGround && Vector2.Distance(PathPreview[PathPreview.Count - 1], point) >= PathPointSpacing)
                        PathPreview.Add(point);
                }
                else FinishPath();
                return;
            }

            if (overUI || !onGround || !mouse.leftButton.wasPressedThisFrame) return;

            bool doubleClick = Time.unscaledTime - lastClickTime < DoubleClickTime && Vector2.Distance(screen, lastClickScreen) < 12f;
            lastClickTime = Time.unscaledTime;
            lastClickScreen = screen;

            var clicked = Sim.UnitAt(point);
            if (Phase == BattlePhase.Deploy)
            {
                if (clicked != null && clicked.Side == Sim.Player)
                {
                    Select(clicked);
                    dragging = clicked;
                    dragOffset = clicked.Position - point;
                }
                else Select(null);
                return;
            }

            HandleBattleClick(clicked, point, doubleClick);
        }

        /// <summary>
        /// In battle: click your unit to select it. With a unit (or the general) selected: click an enemy to attack it,
        /// or press on the ground and drag to draw the path (a plain click goes straight there).
        /// Double-click = run for this order.
        /// </summary>
        void HandleBattleClick(BattleUnit clicked, Vector2 point, bool doubleClick)
        {
            if (clicked != null && clicked.Side == Sim.Player)
            {
                Select(clicked);
                return;
            }

            var u = Selected;
            if (u == null || !Sim.IsCommandable(u))
            {
                if (clicked == null) Select(null);
                return;
            }

            if (clicked != null) // enemy
            {
                var order = u.Order == BattleOrder.Flank && !u.IsGeneral ? BattleOrder.Flank : BattleOrder.Attack;
                Sim.SetOrder(u, order, clicked);
                if (doubleClick) u.Running = true;
                hud.OnSelectionChanged();
                return;
            }

            // Start drawing a path from the unit to the cursor.
            drawingPath = true;
            PreviewRunning = u.Running || doubleClick;
            PathPreview.Clear();
            PathPreview.Add(u.Position);
            PathPreview.Add(point);
        }

        void FinishPath()
        {
            drawingPath = false;
            var u = Selected;
            if (u != null && Sim.IsCommandable(u) && PathPreview.Count >= 2)
            {
                u.Running = PreviewRunning;
                var points = PathPreview.Skip(1).ToList(); // the first point is where the unit stands
                if (PathLength(PathPreview) < MinPathLength) Sim.MoveTo(u, points[points.Count - 1]);
                else Sim.MoveAlong(u, points);
                hud.OnSelectionChanged();
            }
            PathPreview.Clear();
        }

        void CancelPath()
        {
            drawingPath = false;
            PathPreview.Clear();
        }

        static float PathLength(List<Vector2> points)
        {
            float length = 0f;
            for (int i = 1; i < points.Count; i++) length += Vector2.Distance(points[i - 1], points[i]);
            return length;
        }

        bool TryGroundPoint(Vector2 screen, out Vector2 point)
        {
            var ray = worldCamera.ScreenPointToRay(screen);
            point = default;
            if (Mathf.Abs(ray.direction.y) < 1e-4f) return false;
            float t = -ray.origin.y / ray.direction.y;
            if (t < 0f) return false;
            var hit = ray.origin + ray.direction * t;
            point = new Vector2(hit.x, hit.z);
            return true;
        }

        // ------------------------------------------------------------------ setup helpers

        /// <summary>When the scene runs on its own: Rome vs Carthage with their full rosters.</summary>
        BattleRequest CreateTestRequest()
        {
            if (testDatabase == null || testDatabase.factions.Count < 2) return null;
            var a = testDatabase.factions[0];
            var b = testDatabase.factions[1];

            BattleSideRequest Side(FactionDefinition f, bool player)
            {
                var r = new BattleSideRequest
                {
                    Faction = new FactionState(f, player),
                    GeneralName = f.generalNames.FirstOrDefault() ?? "General",
                    IsPlayer = player,
                };
                foreach (var u in f.roster.Concat(f.startingArmy).Where(u => u != null))
                    r.Units.Add(new UnitState(u));
                return r;
            }

            return new BattleRequest
            {
                Location = "Câmpul de test",
                Attacker = Side(a, true),
                Defender = Side(b, false),
                DefenderHomeBonus = true,
            };
        }

        /// <summary>UI Toolkit needs an EventSystem for input; the campaign scene has one, a standalone battle doesn't.</summary>
        static void EnsureEventSystem()
        {
            if (FindAnyObjectByType<EventSystem>() != null) return;
            var go = new GameObject("EventSystem (battle)", typeof(EventSystem));
            go.AddComponent<InputSystemUIInputModule>().AssignDefaultActions();
        }
    }
}

using System.Collections.Generic;
using UnityEngine;

namespace Imperium.Campaign
{
    /// <summary>
    /// Builds the 3D campaign map from the campaign state, using placeholder primitives:
    /// sea plane, one disc per province, roads between neighbours and a block per settlement.
    /// </summary>
    [DefaultExecutionOrder(-50)]
    public class CampaignMapView : MonoBehaviour
    {
        [SerializeField] CampaignManager manager;
        [SerializeField] CampaignCameraController cameraController;
        [Tooltip("URP Lit material used as a template for every map object.")]
        [SerializeField] Material baseMaterial;

        public Material BaseMaterial => baseMaterial;

        [Header("Layout")]
        [Tooltip("World units per map unit.")]
        [SerializeField] float spacing = 1.6f;
        [SerializeField] float provinceRadius = 1.7f;
        [SerializeField] float roadWidth = 0.35f;
        [SerializeField] float mapMargin = 8f;

        [Header("Colours")]
        [SerializeField] Color seaColor = new Color(0.16f, 0.32f, 0.45f);
        [SerializeField] Color roadColor = new Color(0.78f, 0.68f, 0.48f);
        [SerializeField] Color settlementColor = new Color(0.88f, 0.85f, 0.78f);
        [SerializeField] Color moveColor = new Color(0.35f, 0.85f, 0.35f);
        [SerializeField] Color conquerColor = new Color(1f, 0.6f, 0.15f);
        [SerializeField] Color attackColor = new Color(0.95f, 0.15f, 0.1f);
        [SerializeField] Color selectionRingColor = new Color(1f, 0.85f, 0.3f);

        readonly Dictionary<ProvinceState, ProvinceView> views = new Dictionary<ProvinceState, ProvinceView>();
        readonly List<Material> sharedMaterials = new List<Material>();
        readonly Dictionary<FactionState, Material> factionMaterials = new Dictionary<FactionState, Material>();
        readonly List<ArmyView> armyViews = new List<ArmyView>();
        Material poleMaterial;
        Material ringMaterial;
        ProvinceState hovered;

        public Bounds MapBounds { get; private set; }

        Transform mapRoot;

        /// <summary>Hides or shows every map object (used while a battle is open).</summary>
        public void SetVisible(bool visible)
        {
            if (mapRoot != null) mapRoot.gameObject.SetActive(visible);
        }

        void Start()
        {
            Build();
            manager.StateChanged += OnStateChanged;
            manager.SelectionChanged += OnSelectionChanged;
            OnStateChanged();

            if (cameraController != null)
            {
                cameraController.SetBounds(MapBounds);
                var capital = manager.State.Provinces.Find(p => p.Owner == manager.State.Player && p.Definition.isCapital);
                if (capital != null) cameraController.FocusOn(ToWorld(capital.Definition.mapPosition), instant: true);
            }
        }

        void OnDestroy()
        {
            if (manager != null)
            {
                manager.StateChanged -= OnStateChanged;
                manager.SelectionChanged -= OnSelectionChanged;
            }
            foreach (var m in sharedMaterials) Destroy(m);
        }

        public Vector3 ToWorld(Vector2 mapPosition) => new Vector3(mapPosition.x * spacing, 0f, mapPosition.y * spacing);

        public ProvinceView GetView(ProvinceState province) =>
            province != null && views.TryGetValue(province, out var v) ? v : null;

        public void SetHovered(ProvinceState province)
        {
            if (province == hovered) return;
            hovered = province;
            RefreshAll();
        }

        void OnSelectionChanged(ProvinceState _) => RefreshAll();

        void OnStateChanged()
        {
            RebuildArmies();
            RefreshAll();
        }

        // ------------------------------------------------------------------ armies

        /// <summary>
        /// Simple approach for now: throw away all army figures and recreate them.
        /// Figures are children of their province, so clicking one selects the province and they lift with it.
        /// </summary>
        void RebuildArmies()
        {
            foreach (var v in armyViews) Destroy(v.gameObject);
            armyViews.Clear();

            foreach (var province in manager.State.Provinces)
            {
                var view = GetView(province);
                if (view == null) continue;
                int index = 0;
                foreach (var army in manager.State.ArmiesIn(province))
                    armyViews.Add(CreateArmyFigure(view.transform, army, index++));
            }
        }

        ArmyView CreateArmyFigure(Transform province, ArmyState army, int index)
        {
            var root = new GameObject($"Army_{army.Id}");
            root.transform.SetParent(province, false);

            // Spread several armies around the front-right edge of the disc.
            float angle = (-50f + index * 32f) * Mathf.Deg2Rad;
            float radius = provinceRadius * 0.68f;
            root.transform.localPosition = new Vector3(Mathf.Sin(angle) * radius, 0.2f, -Mathf.Cos(angle) * radius);

            var colorMat = FactionMaterial(army.Owner);

            var body = GameObject.CreatePrimitive(PrimitiveType.Capsule);
            body.name = "General";
            body.transform.SetParent(root.transform, false);
            body.transform.localPosition = new Vector3(0f, 0.35f, 0f);
            body.transform.localScale = new Vector3(0.3f, 0.35f, 0.3f);
            body.GetComponent<Renderer>().sharedMaterial = colorMat;

            var pole = GameObject.CreatePrimitive(PrimitiveType.Cube);
            pole.name = "Pole";
            pole.transform.SetParent(root.transform, false);
            pole.transform.localPosition = new Vector3(0.22f, 0.55f, 0f);
            pole.transform.localScale = new Vector3(0.04f, 1.1f, 0.04f);
            pole.GetComponent<Renderer>().sharedMaterial = poleMaterial ??= SharedMaterial(new Color(0.35f, 0.25f, 0.15f));
            Destroy(pole.GetComponent<Collider>());

            var flag = GameObject.CreatePrimitive(PrimitiveType.Cube);
            flag.name = "Banner";
            flag.transform.SetParent(root.transform, false);
            flag.transform.localPosition = new Vector3(0.4f, 0.95f, 0f);
            flag.transform.localScale = new Vector3(0.34f, 0.24f, 0.03f);
            flag.GetComponent<Renderer>().sharedMaterial = colorMat;
            Destroy(flag.GetComponent<Collider>());

            var ring = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
            ring.name = "SelectionRing";
            ring.transform.SetParent(root.transform, false);
            ring.transform.localPosition = new Vector3(0f, 0.01f, 0f);
            ring.transform.localScale = new Vector3(0.75f, 0.01f, 0.75f);
            ring.GetComponent<Renderer>().sharedMaterial = ringMaterial ??= SharedMaterial(selectionRingColor);
            Destroy(ring.GetComponent<Collider>());

            var view = root.AddComponent<ArmyView>();
            view.Init(army, ring);
            return view;
        }

        Material FactionMaterial(FactionState faction)
        {
            if (faction == null) return SharedMaterial(Color.gray);
            if (!factionMaterials.TryGetValue(faction, out var m))
                factionMaterials[faction] = m = SharedMaterial(faction.Color);
            return m;
        }

        void RefreshAll()
        {
            var selected = manager.Selected;
            var army = manager.SelectedArmy;
            bool armyCanMove = manager.IsPlayerArmy(army) && army.MovementPoints > 0;

            foreach (var pair in views)
            {
                var p = pair.Key;
                Color? moveTint = null;
                if (armyCanMove && army.Province.IsNeighborOf(p))
                {
                    moveTint = manager.State.HasEnemyArmy(p, army.Owner) ? attackColor
                             : p.Owner != army.Owner ? conquerColor
                             : moveColor;
                }

                pair.Value.SetVisualState(
                    hovered: p == hovered,
                    selected: p == selected && army == null,
                    neighborOfSelected: army == null && selected != null && selected.IsNeighborOf(p),
                    moveTint: moveTint);
            }

            foreach (var view in armyViews)
                view.SetSelected(view.Army == army);
        }

        // ------------------------------------------------------------------ building

        void Build()
        {
            var state = manager.State;
            mapRoot = new GameObject("Map").transform;
            mapRoot.SetParent(transform, false);
            var roadMat = SharedMaterial(roadColor);
            var settlementMat = SharedMaterial(settlementColor);

            // Bounds of all provinces, used for the sea and the camera limits.
            var bounds = new Bounds(ToWorld(state.Provinces[0].Definition.mapPosition), Vector3.zero);
            foreach (var p in state.Provinces) bounds.Encapsulate(ToWorld(p.Definition.mapPosition));
            bounds.Expand(new Vector3(mapMargin, 0f, mapMargin));
            MapBounds = bounds;

            // Sea
            var sea = GameObject.CreatePrimitive(PrimitiveType.Plane);
            sea.name = "Sea";
            sea.transform.SetParent(mapRoot, false);
            sea.transform.localPosition = new Vector3(bounds.center.x, 0f, bounds.center.z);
            sea.transform.localScale = new Vector3(bounds.size.x / 10f + 4f, 1f, bounds.size.z / 10f + 4f);
            sea.GetComponent<Renderer>().sharedMaterial = SharedMaterial(seaColor);

            // Roads (one per two-way link)
            var roadsRoot = new GameObject("Roads").transform;
            roadsRoot.SetParent(mapRoot, false);
            var done = new HashSet<(ProvinceState, ProvinceState)>();
            foreach (var a in state.Provinces)
            {
                foreach (var b in a.Neighbors)
                {
                    if (done.Contains((b, a))) continue;
                    done.Add((a, b));
                    CreateRoad(roadsRoot, ToWorld(a.Definition.mapPosition), ToWorld(b.Definition.mapPosition), roadMat);
                }
            }

            // Provinces
            var provincesRoot = new GameObject("Provinces").transform;
            provincesRoot.SetParent(mapRoot, false);
            foreach (var p in state.Provinces)
                views[p] = CreateProvince(provincesRoot, p, settlementMat);
        }

        ProvinceView CreateProvince(Transform parent, ProvinceState province, Material settlementMat)
        {
            var root = new GameObject($"Province_{province.Definition.id}");
            root.transform.SetParent(parent, false);
            root.transform.localPosition = ToWorld(province.Definition.mapPosition);

            // Land disc. Swap the default capsule collider for an exact mesh collider so clicks match the disc.
            var land = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
            land.name = "Land";
            land.transform.SetParent(root.transform, false);
            land.transform.localPosition = new Vector3(0f, 0.1f, 0f);
            land.transform.localScale = new Vector3(provinceRadius * 2f, 0.1f, provinceRadius * 2f);
            DestroyImmediate(land.GetComponent<Collider>());
            land.AddComponent<MeshCollider>();
            var landMat = new Material(baseMaterial);
            land.GetComponent<Renderer>().sharedMaterial = landMat;

            // Settlement: a block, plus a tower for capitals.
            float size = province.Definition.isCapital ? 0.9f : 0.6f;
            var town = GameObject.CreatePrimitive(PrimitiveType.Cube);
            town.name = "Settlement";
            town.transform.SetParent(root.transform, false);
            town.transform.localPosition = new Vector3(0f, 0.2f + size * 0.5f, 0f);
            town.transform.localScale = Vector3.one * size;
            town.GetComponent<Renderer>().sharedMaterial = settlementMat;

            float labelHeight = 0.2f + size + 0.4f;
            if (province.Definition.isCapital)
            {
                var tower = GameObject.CreatePrimitive(PrimitiveType.Cube);
                tower.name = "Tower";
                tower.transform.SetParent(root.transform, false);
                tower.transform.localPosition = new Vector3(0.3f, 0.2f + 0.8f, 0.3f);
                tower.transform.localScale = new Vector3(0.35f, 1.6f, 0.35f);
                tower.GetComponent<Renderer>().sharedMaterial = settlementMat;
                labelHeight = 0.2f + 1.6f + 0.4f;
            }

            var view = root.AddComponent<ProvinceView>();
            view.Init(province, landMat, labelHeight);
            return view;
        }

        void CreateRoad(Transform parent, Vector3 from, Vector3 to, Material mat)
        {
            var road = GameObject.CreatePrimitive(PrimitiveType.Cube);
            road.name = "Road";
            road.transform.SetParent(parent, false);
            Vector3 delta = to - from;
            road.transform.localPosition = (from + to) * 0.5f + Vector3.up * 0.03f;
            road.transform.localRotation = Quaternion.LookRotation(delta.normalized, Vector3.up);
            road.transform.localScale = new Vector3(roadWidth, 0.04f, delta.magnitude);
            road.GetComponent<Renderer>().sharedMaterial = mat;
            Destroy(road.GetComponent<Collider>()); // roads are not clickable
        }

        Material SharedMaterial(Color color)
        {
            var m = new Material(baseMaterial) { color = color };
            sharedMaterials.Add(m);
            return m;
        }
    }
}

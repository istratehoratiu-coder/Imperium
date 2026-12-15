using System.Collections.Generic;
using Imperium.Battle;
using Imperium.Data;
using UnityEngine;

namespace Imperium.Campaign
{
    /// <summary>
    /// Draws the Risk-style campaign board: a flat painted map of Europe (one texture, regions tinted by owner),
    /// with towns and armies as sprites standing on it and facing the camera.
    /// Region colours are repainted only for regions whose look changed (owner, hover, selection, move targets).
    /// </summary>
    [DefaultExecutionOrder(-50)]
    public class CampaignMapView : MonoBehaviour
    {
        [SerializeField] CampaignManager manager;
        [SerializeField] CampaignCameraController cameraController;
        [Tooltip("URP Lit material; its shader is the fallback if URP Unlit can't be found.")]
        [SerializeField] Material baseMaterial;

        public Material BaseMaterial => baseMaterial;

        [Header("Layout")]
        [Tooltip("World units per map unit (one degree of latitude).")]
        [SerializeField] float worldPerUnit = 2f;
        [SerializeField] float townHeight = 2.4f;
        [SerializeField] float capitalHeight = 3.2f;
        [SerializeField] float armyHeight = 2.2f;

        [Header("Camera")]
        [SerializeField] float cameraPitch = 52f;
        [SerializeField] float minZoom = 6f;
        [SerializeField] float maxZoom = 30f;
        [SerializeField] float startZoom = 13f;

        [Header("Colours")]
        [SerializeField] Color deepSea = new Color(0.2f, 0.36f, 0.52f);
        [SerializeField] Color shallowSea = new Color(0.42f, 0.62f, 0.72f);
        [SerializeField] Color parchment = new Color(0.86f, 0.8f, 0.64f);
        [SerializeField] Color independentFill = new Color(0.74f, 0.71f, 0.62f);
        [SerializeField] Color wildLand = new Color(0.6f, 0.58f, 0.5f);
        [SerializeField] Color coastLine = new Color(0.25f, 0.2f, 0.15f);
        [SerializeField] Color borderLine = new Color(0.3f, 0.22f, 0.14f);
        [SerializeField] Color selectedBorder = new Color(1f, 0.85f, 0.3f);
        [SerializeField] Color moveColor = new Color(0.35f, 0.85f, 0.35f);
        [SerializeField] Color conquerColor = new Color(1f, 0.6f, 0.15f);
        [SerializeField] Color attackColor = new Color(0.95f, 0.15f, 0.1f);
        [SerializeField] Color selectionRingColor = new Color(1f, 0.85f, 0.3f);
        [Range(0f, 1f)] [SerializeField] float ownerTint = 0.55f;

        readonly Dictionary<ProvinceState, ProvinceView> views = new Dictionary<ProvinceState, ProvinceView>();
        readonly List<ProvinceState> provinces = new List<ProvinceState>(); // index = region index in the raster
        readonly List<Object> created = new List<Object>();
        readonly Dictionary<FactionState, Material> bannerMaterials = new Dictionary<FactionState, Material>();
        readonly Dictionary<FactionState, Material> armyMaterials = new Dictionary<FactionState, Material>();
        readonly List<ArmyView> armyViews = new List<ArmyView>();
        readonly List<Transform> billboards = new List<Transform>();

        CampaignMapRaster raster;
        Texture2D mapTexture;
        Color32[] pixels;
        (Color32 fill, Color32 border)[] painted;
        Mesh quadMesh;
        Material townMaterial, capitalMaterial, ringMaterial, neutralBanner;
        Texture2D bannerTexture;
        Transform mapRoot, armiesRoot;
        ProvinceState hovered;

        public Bounds MapBounds { get; private set; }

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
                cameraController.ConfigureOrthographic(cameraPitch, minZoom, maxZoom, startZoom);
                cameraController.SetBounds(MapBounds);
                var cam = cameraController.GetComponent<Camera>();
                if (cam != null) cam.backgroundColor = deepSea;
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
            foreach (var o in created) if (o != null) Destroy(o);
        }

        // ------------------------------------------------------------------ coordinates & picking

        /// <summary>Longitude/latitude to a point on the map's ground.</summary>
        public Vector3 ToWorld(Vector2 lonLat)
        {
            var m = EuropeGeography.ToMap(lonLat) * worldPerUnit;
            return new Vector3(m.x, 0f, m.y);
        }

        public ProvinceView GetView(ProvinceState province) =>
            province != null && views.TryGetValue(province, out var v) ? v : null;

        /// <summary>The province under a ray (through the map's ground), or null for sea and wilderness.</summary>
        public ProvinceState ProvinceAt(Ray ray)
        {
            if (raster == null || Mathf.Abs(ray.direction.y) < 1e-5f) return null;
            float t = -ray.origin.y / ray.direction.y;
            if (t < 0f) return null;
            var p = ray.origin + ray.direction * t;
            int region = raster.RegionAt(new Vector2(p.x, p.z) / worldPerUnit);
            return region >= 0 ? provinces[region] : null;
        }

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

        void LateUpdate()
        {
            // Every sprite faces the camera (fixed angle, but this keeps them right if it ever turns).
            if (cameraController == null) return;
            var rotation = cameraController.transform.rotation;
            foreach (var b in billboards)
                if (b != null) b.rotation = rotation;
        }

        // ------------------------------------------------------------------ building

        void Build()
        {
            mapRoot = new GameObject("Map").transform;
            mapRoot.SetParent(transform, false);
            quadMesh = PrimitiveMesh(PrimitiveType.Quad);

            provinces.AddRange(manager.State.Provinces);
            raster = new CampaignMapRaster(provinces.ConvertAll(p => p.Definition.regionCenter));
            painted = new (Color32, Color32)[provinces.Count];

            BuildMapTexture();

            float w = raster.Width / CampaignMapRaster.PixelsPerUnit * worldPerUnit;
            float h = raster.Height / CampaignMapRaster.PixelsPerUnit * worldPerUnit;
            MapBounds = new Bounds(new Vector3(w * 0.5f, 0f, h * 0.5f), new Vector3(w, 0f, h));

            var ground = new GameObject("Board", typeof(MeshFilter), typeof(MeshRenderer));
            ground.transform.SetParent(mapRoot, false);
            ground.transform.SetPositionAndRotation(MapBounds.center, Quaternion.Euler(90f, 0f, 0f));
            ground.transform.localScale = new Vector3(w, h, 1f);
            ground.GetComponent<MeshFilter>().sharedMesh = quadMesh;
            var groundRenderer = ground.GetComponent<MeshRenderer>();
            groundRenderer.sharedMaterial = Track(PixelCanvas.SpriteMaterial(mapTexture, Color.white, baseMaterial.shader));
            groundRenderer.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;

            townMaterial = Track(PixelCanvas.SpriteMaterial(Track(MapSprites.Town(false)), Color.white, baseMaterial.shader));
            capitalMaterial = Track(PixelCanvas.SpriteMaterial(Track(MapSprites.Town(true)), Color.white, baseMaterial.shader));
            bannerTexture = Track(MapSprites.Banner());
            neutralBanner = Track(PixelCanvas.SpriteMaterial(bannerTexture, new Color(0.6f, 0.6f, 0.6f), baseMaterial.shader));
            ringMaterial = Track(PixelCanvas.SpriteMaterial(null, selectionRingColor, baseMaterial.shader));

            var provincesRoot = new GameObject("Towns").transform;
            provincesRoot.SetParent(mapRoot, false);
            foreach (var p in provinces) views[p] = CreateTown(provincesRoot, p);

            armiesRoot = new GameObject("Armies").transform;
            armiesRoot.SetParent(mapRoot, false);
        }

        /// <summary>Sea and wilderness are painted once; regions are painted by RefreshAll.</summary>
        void BuildMapTexture()
        {
            int n = raster.Width * raster.Height;
            pixels = new Color32[n];
            for (int i = 0; i < n; i++)
            {
                byte r = raster.Region[i];
                if (r == CampaignMapRaster.Sea)
                {
                    float depth = raster.SeaDepth[i] / 14f;
                    var c = Color.Lerp(shallowSea, deepSea, Mathf.Sqrt(depth));
                    if (raster.SeaDepth[i] == 1) c = Color.Lerp(c, coastLine, 0.35f); // surf line
                    pixels[i] = c;
                }
                else if (r == CampaignMapRaster.Wild)
                {
                    pixels[i] = raster.Coast[i] ? coastLine : raster.Border[i] ? Color.Lerp(wildLand, borderLine, 0.5f) : wildLand * raster.Shade[i];
                }
            }

            mapTexture = new Texture2D(raster.Width, raster.Height, TextureFormat.RGBA32, false)
            {
                name = "CampaignMap",
                filterMode = FilterMode.Bilinear,
                wrapMode = TextureWrapMode.Clamp,
                anisoLevel = 4,
            };
            Track(mapTexture);
        }

        ProvinceView CreateTown(Transform parent, ProvinceState province)
        {
            var root = new GameObject($"Province_{province.Definition.id}");
            root.transform.SetParent(parent, false);
            root.transform.localPosition = ToWorld(province.Definition.mapPosition);

            var billboard = new GameObject("Billboard").transform;
            billboard.SetParent(root.transform, false);
            billboards.Add(billboard);

            bool capital = province.Definition.isCapital;
            float height = capital ? capitalHeight : townHeight;
            float aspect = capital ? 64f / 52f : 48f / 40f;
            var town = CreateSprite(billboard, "Town", capital ? capitalMaterial : townMaterial, height * aspect, height, Vector2.zero, collider: true);

            var banner = CreateSprite(billboard, "Banner", neutralBanner, height * 0.4f, height * 0.7f,
                new Vector2(height * aspect * 0.42f, height * 0.55f), collider: false);

            var view = root.AddComponent<ProvinceView>();
            view.Init(province, billboard, banner.GetComponent<Renderer>(), height * 1.25f);
            return view;
        }

        // ------------------------------------------------------------------ armies

        /// <summary>Simple approach: throw away all army figures and recreate them when the state changes.</summary>
        void RebuildArmies()
        {
            foreach (var v in armyViews)
            {
                billboards.Remove(v.transform.Find("Billboard"));
                Destroy(v.gameObject);
            }
            armyViews.Clear();

            foreach (var province in provinces)
            {
                int index = 0;
                foreach (var army in manager.State.ArmiesIn(province))
                    armyViews.Add(CreateArmy(province, army, index++));
            }
        }

        ArmyView CreateArmy(ProvinceState province, ArmyState army, int index)
        {
            var root = new GameObject($"Army_{army.Id}");
            root.transform.SetParent(armiesRoot, false);
            // A row of armies to the right of the town, slightly in front of it.
            float townHalf = (province.Definition.isCapital ? capitalHeight * 64f / 52f : townHeight * 48f / 40f) * 0.5f;
            root.transform.localPosition = ToWorld(province.Definition.mapPosition) + new Vector3(townHalf + 0.7f + index * 1.4f, 0f, -0.9f);

            var billboard = new GameObject("Billboard").transform;
            billboard.SetParent(root.transform, false);
            billboards.Add(billboard);

            CreateSprite(billboard, "Soldier", ArmyMaterial(army.Owner), armyHeight * 32f / 48f, armyHeight, Vector2.zero, collider: true);
            CreateSprite(billboard, "Banner", BannerMaterial(army.Owner), armyHeight * 0.35f, armyHeight * 0.62f,
                new Vector2(-armyHeight * 0.35f, armyHeight * 0.55f), collider: false);

            var ring = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
            ring.name = "SelectionRing";
            ring.transform.SetParent(root.transform, false);
            ring.transform.localPosition = new Vector3(0f, 0.02f, 0f);
            ring.transform.localScale = new Vector3(1.4f, 0.01f, 1.4f);
            ring.GetComponent<Renderer>().sharedMaterial = ringMaterial;
            Destroy(ring.GetComponent<Collider>());

            var view = root.AddComponent<ArmyView>();
            view.Init(army, ring);
            return view;
        }

        Material ArmyMaterial(FactionState owner)
        {
            if (owner == null) return neutralBanner;
            if (!armyMaterials.TryGetValue(owner, out var m))
            {
                var tex = Track(SoldierSprites.Create(UnitClass.HeavyInfantry, owner.Color, false));
                armyMaterials[owner] = m = Track(PixelCanvas.SpriteMaterial(tex, Color.white, baseMaterial.shader));
            }
            return m;
        }

        Material BannerMaterial(FactionState owner)
        {
            if (owner == null) return neutralBanner;
            if (!bannerMaterials.TryGetValue(owner, out var m))
                bannerMaterials[owner] = m = Track(PixelCanvas.SpriteMaterial(bannerTexture, owner.Color, baseMaterial.shader));
            return m;
        }

        /// <summary>A quad standing on its bottom edge inside a camera-facing billboard.</summary>
        GameObject CreateSprite(Transform billboard, string name, Material material, float width, float height, Vector2 offset, bool collider)
        {
            var go = new GameObject(name, typeof(MeshFilter), typeof(MeshRenderer));
            go.transform.SetParent(billboard, false);
            go.transform.localPosition = new Vector3(offset.x, offset.y + height * 0.5f, 0f);
            go.transform.localScale = new Vector3(width, height, 1f);
            go.GetComponent<MeshFilter>().sharedMesh = quadMesh;
            var r = go.GetComponent<MeshRenderer>();
            r.sharedMaterial = material;
            r.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
            if (collider) go.AddComponent<MeshCollider>().sharedMesh = quadMesh;
            return go;
        }

        // ------------------------------------------------------------------ colours

        void RefreshAll()
        {
            if (raster == null) return;
            var selected = manager.Selected;
            var army = manager.SelectedArmy;
            bool armyCanMove = manager.IsPlayerArmy(army) && army.MovementPoints > 0;
            bool dirty = false;

            for (int i = 0; i < provinces.Count; i++)
            {
                var p = provinces[i];
                Color fill = p.Owner == null ? independentFill : Color.Lerp(parchment, p.Owner.Color, ownerTint);
                if (armyCanMove && army.Province.IsNeighborOf(p))
                {
                    var tint = manager.State.HasEnemyArmy(p, army.Owner) ? attackColor
                             : p.Owner != army.Owner ? conquerColor
                             : moveColor;
                    fill = Color.Lerp(fill, tint, 0.5f);
                }

                bool isSelected = p == selected && army == null;
                bool isHovered = p == hovered;
                bool isNeighbour = army == null && selected != null && selected.IsNeighborOf(p);
                fill = Color.Lerp(fill, Color.white, isSelected ? 0.35f : isHovered ? 0.22f : isNeighbour ? 0.1f : 0f);
                Color border = isSelected || (army != null && army.Province == p) ? selectedBorder : borderLine;

                Color32 f = fill, b = border;
                if (!painted[i].fill.Equals(f) || !painted[i].border.Equals(b) || painted[i].fill.a == 0)
                {
                    PaintRegion(i, fill, b);
                    painted[i] = (f, b);
                    dirty = true;
                }

                var view = views[p];
                view.SetHighlight(isHovered, isSelected);
                view.SetBanner(BannerMaterial(p.Owner));
            }

            if (dirty)
            {
                mapTexture.SetPixels32(pixels);
                mapTexture.Apply(false);
            }

            foreach (var view in armyViews)
                view.SetSelected(view.Army == army);
        }

        void PaintRegion(int region, Color fill, Color32 border)
        {
            Color32 coast = coastLine;
            foreach (int i in raster.RegionPixels[region])
            {
                if (raster.Coast[i]) pixels[i] = coast;
                else if (raster.Border[i]) pixels[i] = border;
                else
                {
                    float s = raster.Shade[i];
                    pixels[i] = new Color(fill.r * s, fill.g * s, fill.b * s, 1f);
                }
            }
        }

        // ------------------------------------------------------------------ helpers

        T Track<T>(T o) where T : Object
        {
            created.Add(o);
            return o;
        }

        Mesh PrimitiveMesh(PrimitiveType type)
        {
            var go = GameObject.CreatePrimitive(type);
            var mesh = Instantiate(go.GetComponent<MeshFilter>().sharedMesh);
            Destroy(go);
            return Track(mesh);
        }
    }
}

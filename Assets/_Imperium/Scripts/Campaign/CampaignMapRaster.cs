using System.Collections.Generic;
using UnityEngine;

namespace Imperium.Campaign
{
    /// <summary>
    /// The Risk-style board as a pixel grid: which region every pixel belongs to, coasts, borders,
    /// and which regions touch. Regions grow from their centres over the land of their own landmass
    /// (Sicily doesn't eat Calabria), with noisy borders so they don't look like straight Voronoi cuts.
    ///
    /// Deterministic: the editor uses it to compute neighbours, the game uses it to draw and pick.
    /// </summary>
    public class CampaignMapRaster
    {
        public const byte Sea = 255;
        public const byte Wild = 254;
        public const float PixelsPerUnit = 30f;
        /// <summary>Land farther than this (map units) from every region centre stays unclaimed wilderness.</summary>
        const float MaxRegionRadius = 6.5f;
        const int MinSharedBorder = 6;

        public readonly int Width, Height;
        /// <summary>Region index per pixel (row-major, row 0 = south), or Sea / Wild.</summary>
        public readonly byte[] Region;
        /// <summary>Land pixel touching another region or wilderness.</summary>
        public readonly bool[] Border;
        /// <summary>Land pixel touching the sea.</summary>
        public readonly bool[] Coast;
        /// <summary>Sea pixels: distance to the nearest land in pixels (capped), for shallow water.</summary>
        public readonly byte[] SeaDepth;
        /// <summary>Gentle per-pixel brightness variation of the land, 0.85–1.08.</summary>
        public readonly float[] Shade;
        public readonly List<int>[] RegionPixels;
        /// <summary>Pairs of region indices whose land touches (a smaller index first).</summary>
        public readonly HashSet<(int, int)> Adjacent = new HashSet<(int, int)>();

        public int Index(int x, int y) => y * Width + x;

        /// <param name="centres">Region centres in longitude/latitude, one per region (max 250).</param>
        public CampaignMapRaster(IList<Vector2> centres)
        {
            Width = Mathf.CeilToInt(EuropeGeography.Width * PixelsPerUnit);
            Height = Mathf.CeilToInt(EuropeGeography.Height * PixelsPerUnit);
            int n = Width * Height;
            Region = new byte[n];
            Border = new bool[n];
            Coast = new bool[n];
            SeaDepth = new byte[n];
            Shade = new float[n];
            RegionPixels = new List<int>[centres.Count];
            for (int i = 0; i < centres.Count; i++) RegionPixels[i] = new List<int>();

            var land = new bool[n];
            Fill(land, EuropeGeography.Mainland, true);
            Fill(land, EuropeGeography.BlackSea, false);
            foreach (var island in EuropeGeography.Islands) Fill(land, island, true);

            var component = LabelComponents(land);
            AssignRegions(land, component, centres);
            FindEdges();
            ComputeSeaDepth();
            ComputeShade();
        }

        // ------------------------------------------------------------------ lookups

        /// <summary>Map units (x east, y north) to pixel; false outside the map.</summary>
        public bool TryPixel(Vector2 mapUnits, out int x, out int y)
        {
            x = Mathf.FloorToInt(mapUnits.x * PixelsPerUnit);
            y = Mathf.FloorToInt(mapUnits.y * PixelsPerUnit);
            return x >= 0 && y >= 0 && x < Width && y < Height;
        }

        /// <summary>Region of the land at or near a map position (coastal cities sit on the shoreline); -1 if none.</summary>
        public int RegionNear(Vector2 mapUnits, int searchPixels = 12)
        {
            if (!TryPixel(mapUnits, out int cx, out int cy))
                return -1;
            for (int radius = 0; radius <= searchPixels; radius++)
                for (int dy = -radius; dy <= radius; dy++)
                    for (int dx = -radius; dx <= radius; dx++)
                    {
                        if (Mathf.Max(Mathf.Abs(dx), Mathf.Abs(dy)) != radius) continue;
                        int x = cx + dx, y = cy + dy;
                        if (x < 0 || y < 0 || x >= Width || y >= Height) continue;
                        byte r = Region[Index(x, y)];
                        if (r < Wild) return r;
                    }
            return -1;
        }

        /// <summary>Region index at a map position, or -1 for sea, wilderness or outside the map.</summary>
        public int RegionAt(Vector2 mapUnits)
        {
            if (!TryPixel(mapUnits, out int x, out int y)) return -1;
            byte r = Region[Index(x, y)];
            return r >= Wild ? -1 : r;
        }

        // ------------------------------------------------------------------ building

        /// <summary>Scanline fill of a (lon, lat) polygon.</summary>
        void Fill(bool[] grid, float[] lonLat, bool value)
        {
            int count = lonLat.Length / 2;
            var xs = new Vector2[count];
            for (int i = 0; i < count; i++)
                xs[i] = EuropeGeography.ToMap(new Vector2(lonLat[i * 2], lonLat[i * 2 + 1])) * PixelsPerUnit;

            var hits = new List<float>();
            for (int y = 0; y < Height; y++)
            {
                float py = y + 0.5f;
                hits.Clear();
                for (int i = 0; i < count; i++)
                {
                    var a = xs[i];
                    var b = xs[(i + 1) % count];
                    if ((a.y <= py && b.y > py) || (b.y <= py && a.y > py))
                        hits.Add(a.x + (py - a.y) / (b.y - a.y) * (b.x - a.x));
                }
                hits.Sort();
                for (int h = 0; h + 1 < hits.Count; h += 2)
                {
                    int x0 = Mathf.Max(0, Mathf.CeilToInt(hits[h] - 0.5f));
                    int x1 = Mathf.Min(Width - 1, Mathf.FloorToInt(hits[h + 1] - 0.5f));
                    for (int x = x0; x <= x1; x++) grid[Index(x, y)] = value;
                }
            }
        }

        /// <summary>Connected landmasses (4-neighbour flood fill). Sea = -1.</summary>
        int[] LabelComponents(bool[] land)
        {
            var comp = new int[land.Length];
            for (int i = 0; i < comp.Length; i++) comp[i] = -1;
            var stack = new Stack<int>();
            int next = 0;
            for (int start = 0; start < land.Length; start++)
            {
                if (!land[start] || comp[start] >= 0) continue;
                comp[start] = next;
                stack.Push(start);
                while (stack.Count > 0)
                {
                    int p = stack.Pop();
                    int x = p % Width, y = p / Width;
                    TryPush(x + 1, y); TryPush(x - 1, y); TryPush(x, y + 1); TryPush(x, y - 1);
                }
                next++;
            }
            return comp;

            void TryPush(int x, int y)
            {
                if (x < 0 || y < 0 || x >= Width || y >= Height) return;
                int i = Index(x, y);
                if (!land[i] || comp[i] >= 0) return;
                comp[i] = next;
                stack.Push(i);
            }
        }

        /// <summary>
        /// Regions grow outwards from their centres over land only (cheapest-path flood with noisy step costs,
        /// so borders wander naturally). Islands with no centre of their own join the nearest region.
        /// </summary>
        void AssignRegions(bool[] land, int[] component, IList<Vector2> centres)
        {
            const byte Unassigned = 253;
            int count = centres.Count;
            int n = Region.Length;
            var cost = new float[n];
            for (int i = 0; i < n; i++)
            {
                Region[i] = land[i] ? Unassigned : Sea;
                cost[i] = float.MaxValue;
            }

            var heap = new MinHeap(n / 4);
            var seed = new Vector2[count];
            var seededComponents = new HashSet<int>();
            for (int r = 0; r < count; r++)
            {
                seed[r] = EuropeGeography.ToMap(centres[r]);
                int start = LandNear(land, seed[r]);
                if (start < 0) continue;
                seededComponents.Add(component[start]);
                cost[start] = 0f;
                Region[start] = (byte)r;
                heap.Push(0f, start);
            }

            float maxCost = MaxRegionRadius * PixelsPerUnit;
            while (heap.Count > 0)
            {
                heap.Pop(out float c, out int p);
                if (c > cost[p]) continue;
                int px = p % Width, py = p / Width;
                for (int dy = -1; dy <= 1; dy++)
                    for (int dx = -1; dx <= 1; dx++)
                    {
                        if (dx == 0 && dy == 0) continue;
                        int qx = px + dx, qy = py + dy;
                        if (qx < 0 || qy < 0 || qx >= Width || qy >= Height) continue;
                        int q = Index(qx, qy);
                        if (!land[q]) continue;
                        float step = (dx != 0 && dy != 0 ? 1.414f : 1f) * StepCost(qx, qy);
                        float nc = c + step;
                        if (nc >= cost[q] || nc > maxCost) continue;
                        cost[q] = nc;
                        Region[q] = Region[p];
                        heap.Push(nc, q);
                    }
            }

            // Unreached land on a seeded landmass is wilderness. A seedless island joins, whole, the region
            // whose centre is nearest to the island's middle (Corsica goes with Sardinia, Crete with Greece).
            var islandSum = new Dictionary<int, Vector2>();
            var islandCount = new Dictionary<int, int>();
            for (int i = 0; i < n; i++)
            {
                if (Region[i] != Unassigned || seededComponents.Contains(component[i])) continue;
                int c = component[i];
                islandSum.TryGetValue(c, out var sum);
                islandCount.TryGetValue(c, out int k);
                islandSum[c] = sum + new Vector2((i % Width + 0.5f) / PixelsPerUnit, (i / Width + 0.5f) / PixelsPerUnit);
                islandCount[c] = k + 1;
            }
            var islandRegion = new Dictionary<int, byte>();
            foreach (var pair in islandSum)
            {
                var middle = pair.Value / islandCount[pair.Key];
                byte best = Wild;
                float bestDist = MaxRegionRadius * MaxRegionRadius;
                for (int r = 0; r < count; r++)
                {
                    float d = (seed[r] - middle).sqrMagnitude;
                    if (d < bestDist) { bestDist = d; best = (byte)r; }
                }
                islandRegion[pair.Key] = best;
            }
            for (int i = 0; i < n; i++)
            {
                if (Region[i] != Unassigned) continue;
                Region[i] = islandRegion.TryGetValue(component[i], out byte r) ? r : Wild;
            }

            for (int i = 0; i < n; i++)
                if (Region[i] < Wild) RegionPixels[Region[i]].Add(i);
        }

        /// <summary>Cost of stepping onto a pixel: 0.5–1.5, varying smoothly, so borders meander.</summary>
        static float StepCost(int x, int y)
        {
            float u = x / PixelsPerUnit, v = y / PixelsPerUnit;
            float n = Noise(u * 0.8f + 3f, v * 0.8f) * 0.7f + Noise(u * 3f, v * 3f + 9f) * 0.3f;
            return 0.5f + n;
        }

        /// <summary>The land pixel at a map position, or the nearest one within 30 pixels; -1 if none.</summary>
        int LandNear(bool[] land, Vector2 mapUnits)
        {
            int cx = Mathf.FloorToInt(mapUnits.x * PixelsPerUnit), cy = Mathf.FloorToInt(mapUnits.y * PixelsPerUnit);
            for (int radius = 0; radius <= 30; radius++)
                for (int dy = -radius; dy <= radius; dy++)
                    for (int dx = -radius; dx <= radius; dx++)
                    {
                        if (Mathf.Max(Mathf.Abs(dx), Mathf.Abs(dy)) != radius) continue;
                        int x = cx + dx, y = cy + dy;
                        if (x < 0 || y < 0 || x >= Width || y >= Height) continue;
                        if (land[Index(x, y)]) return Index(x, y);
                    }
            return -1;
        }

        /// <summary>Binary min-heap of (cost, pixel); Unity's .NET profile has no PriorityQueue.</summary>
        class MinHeap
        {
            float[] keys;
            int[] values;
            public int Count { get; private set; }

            public MinHeap(int capacity)
            {
                keys = new float[capacity];
                values = new int[capacity];
            }

            public void Push(float key, int value)
            {
                if (Count == keys.Length)
                {
                    System.Array.Resize(ref keys, Count * 2);
                    System.Array.Resize(ref values, Count * 2);
                }
                int i = Count++;
                while (i > 0)
                {
                    int parent = (i - 1) / 2;
                    if (keys[parent] <= key) break;
                    keys[i] = keys[parent];
                    values[i] = values[parent];
                    i = parent;
                }
                keys[i] = key;
                values[i] = value;
            }

            public void Pop(out float key, out int value)
            {
                key = keys[0];
                value = values[0];
                float lastKey = keys[--Count];
                int lastValue = values[Count];
                int i = 0;
                while (true)
                {
                    int child = i * 2 + 1;
                    if (child >= Count) break;
                    if (child + 1 < Count && keys[child + 1] < keys[child]) child++;
                    if (keys[child] >= lastKey) break;
                    keys[i] = keys[child];
                    values[i] = values[child];
                    i = child;
                }
                keys[i] = lastKey;
                values[i] = lastValue;
            }
        }

        void FindEdges()
        {
            var shared = new Dictionary<(int, int), int>();
            for (int y = 0; y < Height; y++)
                for (int x = 0; x < Width; x++)
                {
                    int i = Index(x, y);
                    byte a = Region[i];
                    if (x + 1 < Width) Compare(i, Index(x + 1, y));
                    if (y + 1 < Height) Compare(i, Index(x, y + 1));

                    void Compare(int p, int q)
                    {
                        byte b = Region[q];
                        if (a == b) return;
                        if (a == Sea || b == Sea)
                        {
                            if (a != Sea) Coast[p] = true;
                            if (b != Sea) Coast[q] = true;
                            return;
                        }
                        Border[p] = true;
                        Border[q] = true;
                        if (a == Wild || b == Wild) return;
                        var key = a < b ? (a, b) : (b, a);
                        shared.TryGetValue(key, out int count);
                        shared[key] = count + 1;
                    }
                }

            foreach (var pair in shared)
                if (pair.Value >= MinSharedBorder) Adjacent.Add(pair.Key);
        }

        void ComputeSeaDepth()
        {
            const int Max = 14;
            var queue = new Queue<int>();
            for (int i = 0; i < Region.Length; i++)
            {
                SeaDepth[i] = Max;
                if (Region[i] != Sea) { SeaDepth[i] = 0; queue.Enqueue(i); }
            }
            while (queue.Count > 0)
            {
                int p = queue.Dequeue();
                int d = SeaDepth[p] + 1;
                if (d >= Max) continue;
                int x = p % Width, y = p / Width;
                Visit(x + 1, y); Visit(x - 1, y); Visit(x, y + 1); Visit(x, y - 1);

                void Visit(int vx, int vy)
                {
                    if (vx < 0 || vy < 0 || vx >= Width || vy >= Height) return;
                    int q = Index(vx, vy);
                    if (SeaDepth[q] <= d) return;
                    SeaDepth[q] = (byte)d;
                    queue.Enqueue(q);
                }
            }
        }

        void ComputeShade()
        {
            for (int y = 0; y < Height; y++)
                for (int x = 0; x < Width; x++)
                {
                    float u = x / PixelsPerUnit, v = y / PixelsPerUnit;
                    float n = Noise(u * 1.3f + 100f, v * 1.3f) * 0.6f + Noise(u * 5f, v * 5f + 50f) * 0.3f + Noise(u * 14f, v * 14f) * 0.1f;
                    Shade[Index(x, y)] = Mathf.Lerp(0.85f, 1.08f, n);
                }
        }

        // ------------------------------------------------------------------ noise

        /// <summary>Smooth value noise in [0, 1].</summary>
        public static float Noise(float x, float y)
        {
            int xi = Mathf.FloorToInt(x), yi = Mathf.FloorToInt(y);
            float xf = x - xi, yf = y - yi;
            float u = xf * xf * (3f - 2f * xf), v = yf * yf * (3f - 2f * yf);
            float a = Hash(xi, yi), b = Hash(xi + 1, yi), c = Hash(xi, yi + 1), d = Hash(xi + 1, yi + 1);
            return Mathf.Lerp(Mathf.Lerp(a, b, u), Mathf.Lerp(c, d, u), v);
        }

        static float Hash(int x, int y)
        {
            unchecked
            {
                uint h = (uint)(x * 374761393 + y * 668265263);
                h = (h ^ (h >> 13)) * 1274126177u;
                h ^= h >> 16;
                return (h & 0xFFFFFF) / (float)0x1000000;
            }
        }
    }
}
